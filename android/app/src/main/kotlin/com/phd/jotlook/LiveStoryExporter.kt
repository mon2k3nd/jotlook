package com.phd.jotlook

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import android.os.Build
import org.json.JSONObject
import java.io.File
import java.nio.ByteBuffer
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * Pure native Android 9:16 Live Story MP4 exporter (720x1280, 20 FPS) using
 * MediaCodec Surface + MediaExtractor + MediaMuxer (100% offline, zero FFmpeg).
 *
 * Wraps a captured Jotlook Live Photo clip inside its exact organic droplet
 * contour with Soft Sky Morning / Moonlight Fresnel rim, ambient tinted canvas,
 * subtle LIVE emblem, date, caption, and quiet Jotlook signature while copying
 * the original AAC audio track losslessly.
 */
object LiveStoryExporter {
    private const val WIDTH = 720
    private const val HEIGHT = 1280
    private const val FPS = 20
    private const val BITRATE = 3_600_000

    fun export(
        videoPath: String,
        coverImagePath: String,
        blobSpecJson: String,
        dateLabel: String,
        caption: String,
        dominantColor: Int,
        isDark: Boolean,
        outputPath: String
    ): String {
        val srcVideo = File(videoPath)
        if (!srcVideo.exists() || srcVideo.length() < 1024L) {
            throw IllegalArgumentException("Live video file missing")
        }

        val outFile = File(outputPath)
        outFile.parentFile?.mkdirs()
        val tmpFile = File("${outFile.absolutePath}.tmp")
        if (tmpFile.exists()) tmpFile.delete()

        val retriever = MediaMetadataRetriever()
        var codec: MediaCodec? = null
        var muxer: MediaMuxer? = null
        var inputSurface: android.view.Surface? = null
        var coverBmp: Bitmap? = null

        try {
            retriever.setDataSource(srcVideo.absolutePath)
            val durationMs = (retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_DURATION
            )?.toLongOrNull() ?: 2400L).coerceIn(800L, 4500L)

            if (File(coverImagePath).exists()) {
                coverBmp = BitmapFactory.decodeFile(coverImagePath)
            }

            // Probe original AAC audio track from the Live Photo clip if present
            val audioSamples = extractAudioTrack(srcVideo.absolutePath, durationMs * 1000L)

            val fmt = MediaFormat.createVideoFormat(
                MediaFormat.MIMETYPE_VIDEO_AVC,
                WIDTH,
                HEIGHT
            ).apply {
                setInteger(
                    MediaFormat.KEY_COLOR_FORMAT,
                    MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface
                )
                setInteger(MediaFormat.KEY_BIT_RATE, BITRATE)
                setInteger(MediaFormat.KEY_FRAME_RATE, FPS)
                setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
            }

            codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
            codec.configure(fmt, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            inputSurface = codec.createInputSurface()
            codec.start()

            muxer = MediaMuxer(tmpFile.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            var vTrack = -1
            var aTrack = -1
            var muxerStarted = false

            val blobSize = 576f
            val blobLeft = (WIDTH - blobSize) / 2f
            val blobTop = (HEIGHT - blobSize) / 2f - 54f
            val blobRect = RectF(blobLeft, blobTop, blobLeft + blobSize, blobTop + blobSize)
            val blobPath = buildOrganicBlobPath(blobRect, blobSpecJson)

            val bgPaint = buildBackdropPaint(dominantColor, isDark)
            val textPrimary = if (isDark) 0xFFEDF5FC.toInt() else 0xFF253849.toInt()
            val textSecondary = if (isDark) 0xFFA4B7C9.toInt() else 0xFF617587.toInt()
            val skyAccent = if (isDark) 0xFFA4D8FF.toInt() else 0xFF398BC8.toInt()
            val rimSky = if (isDark) 0xFFA4D8FF.toInt() else 0xFFA8D8FA.toInt()
            val rimLav = if (isDark) 0xFFBDBFEF.toInt() else 0xFFDEDFF8.toInt()
            val rimMint = if (isDark) 0xFF9EDCD1.toInt() else 0xFFC8EEE5.toInt()

            val bmpPaint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
            val datePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = textSecondary
                textSize = 24f
                textAlign = Paint.Align.CENTER
                typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.NORMAL)
            }
            val captionPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = textPrimary
                textSize = 30f
                textAlign = Paint.Align.CENTER
                typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.NORMAL)
            }
            val brandPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = textSecondary
                alpha = 180
                textSize = 22f
                letterSpacing = 0.08f
                textAlign = Paint.Align.CENTER
                typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)
            }
            val liveTextPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = skyAccent
                textSize = 18f
                letterSpacing = 0.12f
                textAlign = Paint.Align.LEFT
                typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)
            }

            val totalFrames = max(12, ((durationMs * FPS) / 1000L).toInt())
            val frameStepUs = (1_000_000L / FPS)
            val info = MediaCodec.BufferInfo()

            val activeCodec = codec
            val activeMuxer = muxer

            fun drainEncoder(endOfStream: Boolean) {
                if (endOfStream) {
                    activeCodec.signalEndOfInputStream()
                }
                while (true) {
                    val outIdx = activeCodec.dequeueOutputBuffer(info, if (endOfStream) 20_000L else 0L)
                    if (outIdx == MediaCodec.INFO_TRY_AGAIN_LATER) {
                        if (!endOfStream) break
                    } else if (outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        if (!muxerStarted) {
                            vTrack = activeMuxer.addTrack(activeCodec.outputFormat)
                            if (audioSamples != null && audioSamples.samples.isNotEmpty()) {
                                aTrack = activeMuxer.addTrack(audioSamples.format)
                            }
                            activeMuxer.start()
                            muxerStarted = true
                        }
                    } else if (outIdx >= 0) {
                        val outBuf = activeCodec.getOutputBuffer(outIdx)
                        if (outBuf != null && info.size > 0 &&
                            (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0 &&
                            muxerStarted
                        ) {
                            outBuf.position(info.offset)
                            outBuf.limit(info.offset + info.size)
                            activeMuxer.writeSampleData(vTrack, outBuf, info)
                        }
                        activeCodec.releaseOutputBuffer(outIdx, false)
                        if ((info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) break
                    }
                }
            }

            var lastGoodFrame: Bitmap? = null
            for (i in 0 until totalFrames) {
                val sampleTimeUs = min(
                    (i.toLong() * durationMs * 1000L) / max(1, totalFrames - 1),
                    max(0L, durationMs * 1000L - 20_000L)
                )
                val frame: Bitmap? = try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                        retriever.getScaledFrameAtTime(
                            sampleTimeUs,
                            MediaMetadataRetriever.OPTION_CLOSEST,
                            600,
                            600
                        )
                    } else {
                        retriever.getFrameAtTime(
                            sampleTimeUs,
                            MediaMetadataRetriever.OPTION_CLOSEST
                        )
                    }
                } catch (_: Exception) {
                    null
                }
                val drawBmp = frame ?: lastGoodFrame ?: coverBmp
                if (frame != null) {
                    if (lastGoodFrame != null && lastGoodFrame !== coverBmp) {
                        try { lastGoodFrame.recycle() } catch (_: Exception) {}
                    }
                    lastGoodFrame = frame
                }

                val canvas = inputSurface.lockCanvas(null)
                try {
                    // 1. Calm Soft Sky / Moonlight tinted canvas
                    canvas.drawRect(0f, 0f, WIDTH.toFloat(), HEIGHT.toFloat(), bgPaint)

                    // 2. Top subtle LIVE indicator
                    drawLiveBadge(canvas, skyAccent, liveTextPaint)

                    // 3. Soft ambient drop shadow behind organic droplet
                    val shadowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                        color = if (isDark) 0x38000000 else 0x14253849
                    }
                    canvas.save()
                    canvas.translate(0f, 10f)
                    canvas.drawPath(blobPath, shadowPaint)
                    canvas.restore()

                    // 4. Live frame clipped cleanly to organic droplet
                    canvas.save()
                    canvas.clipPath(blobPath)
                    if (drawBmp != null && !drawBmp.isRecycled) {
                        val side = min(drawBmp.width, drawBmp.height)
                        val sx = (drawBmp.width - side) / 2
                        val sy = (drawBmp.height - side) / 2
                        canvas.drawBitmap(
                            drawBmp,
                            Rect(sx, sy, sx + side, sy + side),
                            blobRect,
                            bmpPaint
                        )
                    } else {
                        canvas.drawColor(if (isDark) 0xFF192A3C.toInt() else 0xFFEDF5FA.toInt())
                    }
                    canvas.restore()

                    // 5. Layered Fresnel iridescent bubble rim
                    drawFresnelRim(canvas, blobPath, blobRect, rimSky, rimLav, rimMint, isDark)

                    // 6. Clean editorial caption & date below droplet
                    var textY = blobRect.bottom + 66f
                    val trimmedCaption = caption.trim()
                    if (trimmedCaption.isNotEmpty()) {
                        val shown = if (trimmedCaption.length > 44) {
                            trimmedCaption.take(43) + "…"
                        } else {
                            trimmedCaption
                        }
                        canvas.drawText(shown, WIDTH / 2f, textY, captionPaint)
                        textY += 44f
                    }
                    if (dateLabel.isNotBlank()) {
                        canvas.drawText(dateLabel, WIDTH / 2f, textY, datePaint)
                    }

                    // 7. Quiet Jotlook signature at bottom
                    canvas.drawText("Jotlook", WIDTH / 2f, HEIGHT - 76f, brandPaint)
                } finally {
                    inputSurface.unlockCanvasAndPost(canvas)
                }
                drainEncoder(endOfStream = false)
                // Pace frame timestamps cleanly via subtle wait when encoder finishes early
                if (frameStepUs > 0L) {
                    try { Thread.sleep(12L) } catch (_: Exception) {}
                }
            }

            if (lastGoodFrame != null && lastGoodFrame !== coverBmp) {
                try { lastGoodFrame.recycle() } catch (_: Exception) {}
            }

            drainEncoder(endOfStream = true)

            if (muxerStarted && aTrack >= 0 && audioSamples != null) {
                val aInfo = MediaCodec.BufferInfo()
                for (s in audioSamples.samples) {
                    aInfo.set(0, s.data.size, s.ptsUs, s.flags)
                    muxer.writeSampleData(aTrack, ByteBuffer.wrap(s.data), aInfo)
                }
            }

            if (muxerStarted) {
                muxer.stop()
            }
            muxer.release()
            muxer = null

            codec.stop()
            codec.release()
            codec = null

            inputSurface.release()
            inputSurface = null

            if (!tmpFile.exists() || tmpFile.length() < 2048L) {
                throw IllegalStateException("Exported story video is empty")
            }
            if (outFile.exists()) outFile.delete()
            if (!tmpFile.renameTo(outFile)) {
                tmpFile.copyTo(outFile, overwrite = true)
                try { tmpFile.delete() } catch (_: Exception) {}
            }
            return outFile.absolutePath
        } finally {
            try { coverBmp?.recycle() } catch (_: Exception) {}
            try { retriever.release() } catch (_: Exception) {}
            try { codec?.stop() } catch (_: Exception) {}
            try { codec?.release() } catch (_: Exception) {}
            try { inputSurface?.release() } catch (_: Exception) {}
            try { muxer?.release() } catch (_: Exception) {}
            try { if (tmpFile.exists()) tmpFile.delete() } catch (_: Exception) {}
        }
    }

    private data class AudioSample(val data: ByteArray, val ptsUs: Long, val flags: Int)
    private data class ExtractedAudio(val format: MediaFormat, val samples: List<AudioSample>)

    private fun extractAudioTrack(videoPath: String, maxDurationUs: Long): ExtractedAudio? {
        val extractor = MediaExtractor()
        return try {
            extractor.setDataSource(videoPath)
            var audioIdx = -1
            var audioFmt: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val f = extractor.getTrackFormat(i)
                val mime = f.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("audio/")) {
                    audioIdx = i
                    audioFmt = f
                    break
                }
            }
            if (audioIdx < 0 || audioFmt == null) return null
            extractor.selectTrack(audioIdx)
            val list = mutableListOf<AudioSample>()
            val buf = ByteBuffer.allocate(65536)
            var basePts = -1L
            while (true) {
                val size = extractor.readSampleData(buf, 0)
                if (size < 0) break
                val rawPts = extractor.sampleTime
                if (basePts < 0L) basePts = rawPts
                val relPts = (rawPts - basePts).coerceAtLeast(0L)
                if (relPts > maxDurationUs) break
                val bytes = ByteArray(size)
                buf.position(0)
                buf.get(bytes)
                val flags = if ((extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC) != 0) {
                    MediaCodec.BUFFER_FLAG_KEY_FRAME
                } else {
                    0
                }
                list.add(AudioSample(bytes, relPts, flags))
                extractor.advance()
            }
            if (list.isEmpty()) null else ExtractedAudio(audioFmt, list)
        } catch (_: Exception) {
            null
        } finally {
            try { extractor.release() } catch (_: Exception) {}
        }
    }

    private fun buildBackdropPaint(dominantColor: Int, isDark: Boolean): Paint {
        val baseTop = if (isDark) 0xFF111D2B.toInt() else 0xFFF5F9FC.toInt()
        val baseBot = if (isDark) 0xFF192A3C.toInt() else 0xFFEAF4FB.toInt()
        val topTint = blendColors(baseTop, dominantColor, if (isDark) 0.14f else 0.08f)
        val botTint = blendColors(baseBot, dominantColor, if (isDark) 0.18f else 0.12f)
        return Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = LinearGradient(
                0f,
                0f,
                0f,
                HEIGHT.toFloat(),
                topTint,
                botTint,
                Shader.TileMode.CLAMP
            )
        }
    }

    private fun blendColors(base: Int, tint: Int, ratio: Float): Int {
        val r = (Color.red(base) * (1f - ratio) + Color.red(tint) * ratio).toInt().coerceIn(0, 255)
        val g = (Color.green(base) * (1f - ratio) + Color.green(tint) * ratio).toInt().coerceIn(0, 255)
        val b = (Color.blue(base) * (1f - ratio) + Color.blue(tint) * ratio).toInt().coerceIn(0, 255)
        return Color.argb(255, r, g, b)
    }

    private fun drawLiveBadge(canvas: Canvas, accent: Int, textPaint: Paint) {
        val cy = 112f
        val cx = WIDTH / 2f - 28f
        val ringPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = accent
            style = Paint.Style.STROKE
            strokeWidth = 2.2f
        }
        canvas.drawCircle(cx, cy, 10f, ringPaint)
        canvas.drawCircle(cx, cy, 5.5f, Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = accent
            style = Paint.Style.FILL
        })
        canvas.drawText("LIVE", cx + 18f, cy + 6.5f, textPaint)
    }

    private fun drawFresnelRim(
        canvas: Canvas,
        blobPath: Path,
        rect: RectF,
        sky: Int,
        lav: Int,
        mint: Int,
        isDark: Boolean
    ) {
        val baseStroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 3.2f
            color = sky
            alpha = if (isDark) 130 else 165
        }
        canvas.drawPath(blobPath, baseStroke)

        val lavPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 2.4f
            color = lav
            alpha = if (isDark) 105 else 145
        }
        canvas.save()
        canvas.clipRect(rect.centerX(), rect.top - 10f, rect.right + 10f, rect.bottom + 10f)
        canvas.drawPath(blobPath, lavPaint)
        canvas.restore()

        val mintPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 2.2f
            color = mint
            alpha = if (isDark) 105 else 145
        }
        canvas.save()
        canvas.clipRect(rect.left - 10f, rect.centerY(), rect.centerX() + 40f, rect.bottom + 10f)
        canvas.drawPath(blobPath, mintPaint)
        canvas.restore()

        val pearlPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 2.6f
            color = Color.WHITE
            alpha = if (isDark) 125 else 205
        }
        canvas.save()
        canvas.clipRect(rect.left - 10f, rect.top - 10f, rect.centerX() + 30f, rect.centerY() - 10f)
        canvas.drawPath(blobPath, pearlPaint)
        canvas.restore()
    }

    private fun buildOrganicBlobPath(rect: RectF, specJson: String?): Path {
        val radii = DoubleArray(9) { 1.0 }
        var rotation = 0.0
        if (!specJson.isNullOrBlank()) {
            try {
                val obj = JSONObject(specJson)
                val arr = obj.optJSONArray("radii")
                if (arr != null && arr.length() == 9) {
                    for (i in 0 until 9) {
                        radii[i] = arr.optDouble(i, 1.0).coerceIn(0.84, 1.14)
                    }
                }
                rotation = obj.optDouble("rotation", 0.0)
            } catch (_: Exception) {}
        }
        val cx = rect.centerX().toDouble()
        val cy = rect.centerY().toDouble()
        val baseR = min(rect.width(), rect.height()) * 0.455
        val pts = Array(9) { i ->
            val a = rotation + (2.0 * PI * i / 9.0)
            val r = baseR * radii[i]
            Pair((cx + r * cos(a)).toFloat(), (cy + r * sin(a)).toFloat())
        }
        val path = Path()
        val firstMidX = (pts[8].first + pts[0].first) / 2f
        val firstMidY = (pts[8].second + pts[0].second) / 2f
        path.moveTo(firstMidX, firstMidY)
        for (i in 0 until 9) {
            val cur = pts[i]
            val next = pts[(i + 1) % 9]
            path.quadTo(cur.first, cur.second, (cur.first + next.first) / 2f, (cur.second + next.second) / 2f)
        }
        path.close()
        return path
    }
}
