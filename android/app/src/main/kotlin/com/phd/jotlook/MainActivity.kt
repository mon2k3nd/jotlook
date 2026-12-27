package com.phd.jotlook

import android.content.Context
import android.content.Intent
import android.content.pm.ActivityInfo
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.view.KeyEvent
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterFragmentActivity() {
    private val videoExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var launchChannel: MethodChannel? = null
    private var pendingLaunchUri: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Only lock portrait on compact phones (< 600dp); tablets & foldables
        // stay free to rotate for Play Large Screen compliance.
        if (resources.configuration.smallestScreenWidthDp < 600) {
            requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
        }
        captureLaunchUri(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureLaunchUri(intent)
        val uri = pendingLaunchUri
        if (uri != null && launchChannel != null) {
            pendingLaunchUri = null
            mainHandler.post {
                launchChannel?.invokeMethod("onDeepLink", uri)
            }
        }
    }

    private fun captureLaunchUri(intent: Intent?) {
        val uri = intent?.data ?: return
        val data = uri.toString()
        if (data.startsWith("jotlook://open/")) {
            pendingLaunchUri = data
            return
        }
        // Handle incoming .jotlook Capsule files from File Manager / Quick Share / Chat!
        if (uri.scheme == "file" && (uri.path?.lowercase()?.endsWith(".jotlook") == true)) {
            pendingLaunchUri = uri.path
            return
        }
        if (uri.scheme == "content") {
            val displayName = resolveContentDisplayName(uri)
            if (displayName?.lowercase()?.endsWith(".jotlook") == true ||
                data.lowercase().endsWith(".jotlook")
            ) {
                val staged = copyContentUriToCache(uri, displayName ?: "incoming.jotlook")
                if (staged != null) {
                    pendingLaunchUri = staged.absolutePath
                }
            }
        }
    }

    private fun resolveContentDisplayName(uri: Uri): String? {
        return try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor ->
                    if (cursor.moveToFirst()) cursor.getString(0) else null
                }
        } catch (_: Exception) {
            null
        }
    }

    private fun copyContentUriToCache(uri: Uri, name: String): File? {
        return try {
            val safeName = name.replace(Regex("[^A-Za-z0-9._-]"), "_")
            val finalName = if (safeName.lowercase().endsWith(".jotlook")) safeName else "$safeName.jotlook"
            val outFile = File(cacheDir, "jotlook_capsule_${System.currentTimeMillis()}_$finalName")
            contentResolver.openInputStream(uri)?.use { input ->
                outFile.outputStream().use { output ->
                    input.copyTo(output)
                }
            } ?: return null
            if (outFile.length() > 0L) outFile else null
        } catch (_: Exception) {
            null
        }
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if (keyCode == KeyEvent.KEYCODE_VOLUME_UP || keyCode == KeyEvent.KEYCODE_VOLUME_DOWN) {
            if (event?.repeatCount == 0 && JotlookNativeCameraView.tryDispatchVolumeShutter()) {
                return true
            }
            // Also swallow key repeats while camera volume shutter is active so volume HUD stays hidden
            if (JotlookNativeCameraView.isVolumeShutterActive()) {
                return true
            }
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Register native CameraX PlatformView for zero-bug, VSync-smooth Android camera
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "com.phd.jotlook/native_camera_view",
            JotlookNativeCameraFactory(this, flutterEngine.dartExecutor.binaryMessenger)
        )

        // Register native hardware-decoded center-crop local video player
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "com.phd.jotlook/native_video_view",
            JotlookNativeVideoFactory(this, flutterEngine.dartExecutor.binaryMessenger)
        )

        // Pure synthesized tactile mechanical SFX (respects silent/vibrate ringer)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.phd.jotlook/sfx"
        ).setMethodCallHandler { call, result ->
            if (call.method == "play") {
                val kind = call.argument<String>("kind") ?: ""
                JotlookSoundEffects.play(this, kind)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.phd.jotlook/media_store"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveOrUpdateGalleryPhoto" -> {
                    val sourcePath = call.argument<String>("sourcePath") ?: ""
                    val fileName = call.argument<String>("fileName") ?: "JOTLOOK.jpg"
                    val existingUri = call.argument<String>("existingUri")
                    val dateTakenMs = call.argument<Number>("dateTakenMs")?.toLong()
                        ?: System.currentTimeMillis()
                    videoExecutor.execute {
                        try {
                            val savedUri = JotlookMediaStoreBridge.saveOrUpdateGalleryPhoto(
                                context = this,
                                sourcePath = sourcePath,
                                fileName = fileName,
                                existingUri = existingUri,
                                dateTakenMs = dateTakenMs
                            )
                            mainHandler.post { result.success(savedUri) }
                        } catch (e: Exception) {
                            mainHandler.post { result.success(null) }
                        }
                    }
                }
                "deleteGalleryPhoto" -> {
                    val uri = call.argument<String>("uri")
                    videoExecutor.execute {
                        try {
                            val deleted = JotlookMediaStoreBridge.deleteGalleryPhoto(
                                context = this,
                                uriString = uri
                            )
                            mainHandler.post { result.success(deleted) }
                        } catch (_: Exception) {
                            mainHandler.post { result.success(false) }
                        }
                    }
                }
                "scanDeviceJotlookPhotos" -> {
                    val destCacheDir = call.argument<String>("destCacheDir") ?: cacheDir.absolutePath
                    val skipList = call.argument<List<String>>("skipFileNames") ?: emptyList()
                    videoExecutor.execute {
                        try {
                            val items = JotlookMediaStoreBridge.scanDeviceJotlookPhotos(
                                context = this,
                                destCacheDir = destCacheDir,
                                skipFileNames = skipList.toSet()
                            )
                            mainHandler.post { result.success(items) }
                        } catch (e: Exception) {
                            mainHandler.post { result.success(emptyList<Map<String, Any?>>()) }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        launchChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.phd.jotlook/launch"
        ).also { ch ->
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialDeepLink" -> {
                        val uri = pendingLaunchUri
                        pendingLaunchUri = null
                        result.success(uri)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.phd.jotlook/security"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "setSecureScreen" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    mainHandler.post {
                        if (enabled) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        val audioChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.phd.jotlook/audio"
        )
        audioChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "startRecording" -> {
                    val outPath = call.argument<String>("outputPath") ?: ""
                    result.success(JotlookAudioBridge.startRecording(this, outPath))
                }
                "stopRecording" -> {
                    result.success(JotlookAudioBridge.stopRecording())
                }
                "getAmplitude" -> {
                    result.success(JotlookAudioBridge.getAmplitudeNormalized())
                }
                "playFile" -> {
                    val filePath = call.argument<String>("filePath") ?: ""
                    val ok = JotlookAudioBridge.playFile(this, filePath) {
                        mainHandler.post {
                            audioChannel.invokeMethod("onPlaybackCompleted", null)
                        }
                    }
                    result.success(ok)
                }
                "stopPlayback" -> {
                    JotlookAudioBridge.stopPlayback()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        // Low-power gravity tilt EventChannel strictly for Memory Jar physics
        // (registers sensor ONLY while the Jar screen is actively listening).
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.phd.jotlook/gravity_tilt"
        ).setStreamHandler(object : EventChannel.StreamHandler {
            private var listener: SensorEventListener? = null
            private val sensorMgr by lazy {
                getSystemService(Context.SENSOR_SERVICE) as? SensorManager
            }

            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                val mgr = sensorMgr ?: return
                val sensor = mgr.getDefaultSensor(Sensor.TYPE_GRAVITY)
                    ?: mgr.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
                    ?: return
                var lastEmit = 0L
                val l = object : SensorEventListener {
                    override fun onSensorChanged(event: SensorEvent) {
                        val now = System.nanoTime()
                        if (now - lastEmit < 32_000_000L) return
                        lastEmit = now
                        // Normalized gravity vector in screen coordinates (x right, y down)
                        val gx = (-event.values[0] / 9.81f).coerceIn(-1.2f, 1.2f).toDouble()
                        val gy = (event.values[1] / 9.81f).coerceIn(-1.2f, 1.2f).toDouble()
                        mainHandler.post {
                            try {
                                events?.success(listOf(gx, gy))
                            } catch (_: Exception) {}
                        }
                    }

                    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
                }
                listener = l
                try {
                    mgr.registerListener(l, sensor, SensorManager.SENSOR_DELAY_GAME)
                } catch (_: Exception) {}
            }

            override fun onCancel(arguments: Any?) {
                val l = listener ?: return
                listener = null
                try {
                    sensorMgr?.unregisterListener(l)
                } catch (_: Exception) {}
            }
        })

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.phd.jotlook/video_export"
        ).setMethodCallHandler { call, result ->
            if (call.method == "exportSlideshowMp4") {
                val imagePaths = call.argument<List<String>>("imagePaths") ?: emptyList()
                val dates = call.argument<List<String>>("dates") ?: emptyList()
                val captions = call.argument<List<String>>("captions") ?: emptyList()
                val blobSpecsJson = call.argument<List<String>>("blobSpecsJson") ?: emptyList()
                val audioPaths = call.argument<List<String>>("audioPaths") ?: emptyList()
                val dominantColors = (call.argument<List<Number>>("dominantColors") ?: emptyList())
                    .map { it.toInt() }
                val frameDurationMs = call.argument<Int>("frameDurationMs") ?: 350
                val watermarkText = call.argument<String>("watermarkText")
                val outputPath = call.argument<String>("outputPath") ?: ""

                videoExecutor.execute {
                    try {
                        val out = SlideshowVideoExporter.export(
                            imagePaths = imagePaths,
                            dates = dates,
                            captions = captions,
                            blobSpecsJson = blobSpecsJson,
                            audioPaths = audioPaths,
                            dominantColors = dominantColors,
                            frameDurationMs = frameDurationMs,
                            watermarkText = watermarkText,
                            outputPath = outputPath
                        )
                        mainHandler.post { result.success(out) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("EXPORT_FAILED", e.message ?: "Video export failed", null)
                        }
                    }
                }
            } else if (call.method == "cancelSlideshowExport") {
                SlideshowVideoExporter.cancel()
                result.success(null)
            } else if (call.method == "exportLiveStoryMp4") {
                val videoPath = call.argument<String>("videoPath") ?: ""
                val coverImagePath = call.argument<String>("coverImagePath") ?: ""
                val blobSpecJson = call.argument<String>("blobSpecJson") ?: ""
                val dateLabel = call.argument<String>("dateLabel") ?: ""
                val caption = call.argument<String>("caption") ?: ""
                val dominantColor = (call.argument<Number>("dominantColor") ?: 0xFFA8D8FA).toInt()
                val isDark = call.argument<Boolean>("isDark") ?: false
                val outputPath = call.argument<String>("outputPath") ?: ""

                videoExecutor.execute {
                    try {
                        val out = LiveStoryExporter.export(
                            videoPath = videoPath,
                            coverImagePath = coverImagePath,
                            blobSpecJson = blobSpecJson,
                            dateLabel = dateLabel,
                            caption = caption,
                            dominantColor = dominantColor,
                            isDark = isDark,
                            outputPath = outputPath
                        )
                        mainHandler.post { result.success(out) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("STORY_EXPORT_FAILED", e.message ?: "Live story export failed", null)
                        }
                    }
                }
            } else {
                result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        videoExecutor.shutdown()
        super.onDestroy()
    }
}
