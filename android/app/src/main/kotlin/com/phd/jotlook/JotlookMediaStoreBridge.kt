package com.phd.jotlook

import android.content.ContentValues
import android.content.Context
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream

/**
 * Zero-server Android MediaStore bridge for Jotlook:
 * 1. Saves/updates captured JPEG files byte-for-byte into `Pictures/Jotlook/`
 *    preserving embedded `JOTLOOK_META_V1` JSON + EXIF data intact.
 * 2. Scans `Pictures/Jotlook/` after app reinstall to recover 100% of photos
 *    and their embedded metadata automatically back into SQLite.
 */
object JotlookMediaStoreBridge {

    private fun findExistingGalleryUriByName(
        context: Context,
        fileName: String
    ): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return null
        val resolver = context.contentResolver
        val projection = arrayOf(MediaStore.Images.Media._ID)
        val selection =
            "${MediaStore.Images.Media.DISPLAY_NAME} = ? AND ${MediaStore.Images.Media.RELATIVE_PATH} LIKE ?"
        val args = arrayOf(fileName, "%Jotlook%")
        return try {
            resolver.query(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                projection,
                selection,
                args,
                null
            )?.use { c ->
                if (c.moveToFirst()) {
                    val id = c.getLong(c.getColumnIndexOrThrow(MediaStore.Images.Media._ID))
                    Uri.withAppendedPath(
                        MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                        id.toString()
                    ).toString()
                } else {
                    null
                }
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun tryOverwriteExistingUri(
        context: Context,
        uriString: String,
        srcFile: File,
        dateTakenMs: Long
    ): OverwriteOutcome {
        val resolver = context.contentResolver
        return try {
            val uri = Uri.parse(uriString)
            resolver.openOutputStream(uri, "wt")?.use { out ->
                FileInputStream(srcFile).use { input ->
                    input.copyTo(out)
                }
                out.flush()
            } ?: return OverwriteOutcome.MISSING
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && dateTakenMs > 0L) {
                try {
                    val metaValues = ContentValues().apply {
                        put(MediaStore.Images.Media.DATE_TAKEN, dateTakenMs)
                    }
                    resolver.update(uri, metaValues, null, null)
                } catch (_: Exception) {
                }
            }
            OverwriteOutcome.UPDATED
        } catch (_: SecurityException) {
            // Owned by a previous app install on Android 11+ Scoped Storage:
            // keep the existing gallery file intact instead of spawning duplicates!
            OverwriteOutcome.NOT_OWNED
        } catch (_: Exception) {
            OverwriteOutcome.MISSING
        }
    }

    private enum class OverwriteOutcome { UPDATED, NOT_OWNED, MISSING }

    fun saveOrUpdateGalleryPhoto(
        context: Context,
        sourcePath: String,
        fileName: String,
        existingUri: String?,
        dateTakenMs: Long
    ): String? {
        val srcFile = File(sourcePath)
        if (!srcFile.exists()) return null

        val resolver = context.contentResolver

        // 1. Try updating the known MediaStore URI in-place (zero duplicates!)
        if (!existingUri.isNullOrBlank()) {
            when (tryOverwriteExistingUri(context, existingUri, srcFile, dateTakenMs)) {
                OverwriteOutcome.UPDATED,
                OverwriteOutcome.NOT_OWNED -> return existingUri
                OverwriteOutcome.MISSING -> {
                    // User deleted the old copy externally; fall through to check by name
                }
            }
        }

        // 2. Before inserting a brand-new item, check if an identical fileName
        //    already exists in Pictures/Jotlook/ so we NEVER spawn " (1).jpg"!
        val matchedByName = findExistingGalleryUriByName(context, fileName)
        if (matchedByName != null) {
            when (tryOverwriteExistingUri(context, matchedByName, srcFile, dateTakenMs)) {
                OverwriteOutcome.UPDATED,
                OverwriteOutcome.NOT_OWNED -> return matchedByName
                OverwriteOutcome.MISSING -> {}
            }
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
                put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
                put(
                    MediaStore.Images.Media.RELATIVE_PATH,
                    "${Environment.DIRECTORY_PICTURES}/Jotlook"
                )
                put(MediaStore.Images.Media.DATE_TAKEN, dateTakenMs)
                put(MediaStore.Images.Media.ORIENTATION, 0)
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }

            val uri = resolver.insert(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                values
            ) ?: return null

            try {
                resolver.openOutputStream(uri)?.use { out ->
                    FileInputStream(srcFile).use { input ->
                        input.copyTo(out)
                    }
                    out.flush()
                }
                val doneValues = ContentValues().apply {
                    put(MediaStore.Images.Media.IS_PENDING, 0)
                }
                resolver.update(uri, doneValues, null, null)
                return uri.toString()
            } catch (e: Exception) {
                try {
                    resolver.delete(uri, null, null)
                } catch (_: Exception) {
                }
                return null
            }
        } else {
            @Suppress("DEPRECATION")
            val dir = File(
                Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES),
                "Jotlook"
            )
            if (!dir.exists()) dir.mkdirs()
            val outFile = File(dir, fileName)
            FileInputStream(srcFile).use { input ->
                FileOutputStream(outFile).use { out ->
                    input.copyTo(out)
                    out.flush()
                }
            }
            MediaScannerConnection.scanFile(
                context,
                arrayOf(outFile.absolutePath),
                arrayOf("image/jpeg"),
                null
            )
            return Uri.fromFile(outFile).toString()
        }
    }

    /**
     * Silently deletes an app-owned MediaStore gallery copy when a moment is
     * permanently deleted in Jotlook so deleted shots never linger or resurrect
     * during future device-gallery scans.
     */
    fun deleteGalleryPhoto(
        context: Context,
        uriString: String?
    ): Boolean {
        if (uriString.isNullOrBlank()) return false
        return try {
            val uri = Uri.parse(uriString)
            if (uri.scheme == "file") {
                val path = uri.path ?: return false
                val file = File(path)
                file.exists() && file.delete()
            } else {
                context.contentResolver.delete(uri, null, null) > 0
            }
        } catch (_: SecurityException) {
            // Owned by a prior install — fail silently without intrusive system prompt
            false
        } catch (_: Exception) {
            false
        }
    }

    /**
     * Scans `Pictures/Jotlook/` and `JOTLOOK_*` JPEGs in MediaStore, copying any
     * candidate files not in [skipFileNames] into [destCacheDir] so Dart can
     * inspect `JOTLOOK_META_V1` headers and restore moments cleanly.
     */
    fun scanDeviceJotlookPhotos(
        context: Context,
        destCacheDir: String,
        skipFileNames: Set<String>
    ): List<Map<String, Any?>> {
        val resolver = context.contentResolver
        val outDir = File(destCacheDir)
        if (!outDir.exists()) outDir.mkdirs()

        val projection = mutableListOf(
            MediaStore.Images.Media._ID,
            MediaStore.Images.Media.DISPLAY_NAME,
            MediaStore.Images.Media.DATE_TAKEN,
            MediaStore.Images.Media.DATE_ADDED
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            projection.add(MediaStore.Images.Media.RELATIVE_PATH)
        }

        val selection: String
        val selectionArgs: Array<String>
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            selection =
                "${MediaStore.Images.Media.DISPLAY_NAME} LIKE ? OR ${MediaStore.Images.Media.RELATIVE_PATH} LIKE ?"
            selectionArgs = arrayOf("JOTLOOK_%", "%Pictures/Jotlook/%")
        } else {
            selection = "${MediaStore.Images.Media.DISPLAY_NAME} LIKE ?"
            selectionArgs = arrayOf("JOTLOOK_%")
        }

        val results = mutableListOf<Map<String, Any?>>()
        val cursor = resolver.query(
            MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
            projection.toTypedArray(),
            selection,
            selectionArgs,
            "${MediaStore.Images.Media.DATE_ADDED} ASC"
        ) ?: return results

        cursor.use { c ->
            val idCol = c.getColumnIndexOrThrow(MediaStore.Images.Media._ID)
            val nameCol = c.getColumnIndexOrThrow(MediaStore.Images.Media.DISPLAY_NAME)
            val takenCol = c.getColumnIndex(MediaStore.Images.Media.DATE_TAKEN)
            val addedCol = c.getColumnIndex(MediaStore.Images.Media.DATE_ADDED)

            while (c.moveToNext()) {
                val id = c.getLong(idCol)
                val name = c.getString(nameCol) ?: continue
                val lower = name.lowercase()
                if (!lower.endsWith(".jpg") && !lower.endsWith(".jpeg")) {
                    continue
                }
                // Never accidentally ingest exported Recaps/Polaroids or already-synced files
                if (lower.startsWith("jotlook_recap_") ||
                    lower.startsWith("jotlook_polaroid_") ||
                    skipFileNames.contains(name)
                ) {
                    continue
                }

                val uri = Uri.withAppendedPath(
                    MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                    id.toString()
                )
                val dateTaken = if (takenCol >= 0) c.getLong(takenCol) else 0L
                val dateAddedSec = if (addedCol >= 0) c.getLong(addedCol) else 0L
                val fallbackMs = if (dateTaken > 0L) dateTaken else (dateAddedSec * 1000L)

                try {
                    val tempFile = File(outDir, "scan_${id}_$name")
                    resolver.openInputStream(uri)?.use { input ->
                        FileOutputStream(tempFile).use { out ->
                            input.copyTo(out)
                            out.flush()
                        }
                    }
                    if (tempFile.exists() && tempFile.length() > 100) {
                        results.add(
                            mapOf(
                                "uri" to uri.toString(),
                                "displayName" to name,
                                "dateTakenMs" to fallbackMs,
                                "tempPath" to tempFile.absolutePath
                            )
                        )
                    }
                } catch (_: Exception) {
                }
            }
        }

        return results
    }
}
