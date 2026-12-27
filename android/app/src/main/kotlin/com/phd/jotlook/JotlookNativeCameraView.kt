package com.phd.jotlook

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CaptureRequest
import android.hardware.camera2.TotalCaptureResult
import android.media.MediaMetadataRetriever
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Range
import android.util.Size
import android.util.SizeF
import android.view.Choreographer
import android.view.Surface
import android.view.View
import android.view.ViewGroup
import android.view.animation.PathInterpolator
import android.widget.FrameLayout
import android.widget.ImageView
import androidx.annotation.OptIn
import androidx.camera.camera2.interop.Camera2CameraInfo
import androidx.camera.camera2.interop.Camera2Interop
import androidx.camera.camera2.interop.ExperimentalCamera2Interop
import androidx.camera.core.Camera
import androidx.camera.core.CameraInfo
import androidx.camera.core.CameraSelector
import androidx.camera.core.FocusMeteringAction
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.Preview
import androidx.camera.core.ZoomState
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.video.FallbackStrategy
import androidx.camera.video.FileOutputOptions
import androidx.camera.video.Quality
import androidx.camera.video.QualitySelector
import androidx.camera.video.Recorder
import androidx.camera.video.Recording
import androidx.camera.video.VideoCapture
import androidx.camera.video.VideoRecordEvent
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LiveData
import androidx.lifecycle.Observer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlin.math.abs
import kotlin.math.atan
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.tan

class JotlookNativeCameraFactory(
    private val activity: MainActivity,
    private val messenger: BinaryMessenger
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        return JotlookNativeCameraView(activity, context, messenger)
    }
}

/**
 * Direct Kotlin CameraX PreviewView (COMPATIBLE TextureView + FILL_CENTER)
 * delivering instant first-permission preview, zero-blink lens switching,
 * Choreographer VSync zoom, and minimize-latency rapid-fire photo capture.
 */
class JotlookNativeCameraView(
    private val activity: MainActivity,
    private val context: Context,
    messenger: BinaryMessenger
) : PlatformView, MethodChannel.MethodCallHandler {

    companion object {
        private const val MIN_ZOOM_DISPATCH_INTERVAL_NS = 12_000_000L
        private const val ZOOM_DEDUPE_EPSILON = 0.0005f
        private const val NATIVE_ZOOM_EMIT_EPSILON = 0.005f
        @Volatile
        private var activeOwner: JotlookNativeCameraView? = null
        @Volatile
        private var volumeShutterArmed: Boolean = false

        fun isVolumeShutterActive(): Boolean {
            val owner = activeOwner ?: return false
            return volumeShutterArmed && !owner.isDisposed && owner.camera != null
        }

        fun tryDispatchVolumeShutter(): Boolean {
            val owner = activeOwner ?: return false
            if (!volumeShutterArmed || owner.isDisposed || owner.camera == null) {
                return false
            }
            owner.dispatchVolumeShutterToFlutter()
            return true
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val choreographer: Choreographer by lazy { Choreographer.getInstance() }
    private val ioExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private val channel = MethodChannel(messenger, "com.phd.jotlook/native_camera")

    private val previewView: PreviewView = PreviewView(context).apply {
        implementationMode = PreviewView.ImplementationMode.COMPATIBLE
        scaleType = PreviewView.ScaleType.FILL_CENTER
        layoutParams = FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT
        )
    }

    private val freezeOverlayView: ImageView = ImageView(context).apply {
        scaleType = ImageView.ScaleType.CENTER_CROP
        visibility = View.GONE
        layoutParams = FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT
        )
    }

    private val rootContainer: FrameLayout = FrameLayout(context).apply {
        layoutParams = ViewGroup.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT
        )
        addView(previewView)
        addView(freezeOverlayView)
    }

    private var cameraProvider: ProcessCameraProvider? = null
    private var camera: Camera? = null
    private var previewUseCase: Preview? = null
    private var imageCapture: ImageCapture? = null
    private var imageAnalysis: ImageAnalysis? = null
    private var videoCapture: VideoCapture<Recorder>? = null
    private var activeRecording: Recording? = null
    private var currentVideoMode: Boolean = false
    private var currentRollingLiveEnabled: Boolean = false
    private var currentMirrorFront: Boolean = true
    private var currentFilmLookKey: String = "original"
    private var torchEnabledForRecording: Boolean = false

    private val analysisExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private val rollingLiveBuffer = RollingLivePhotoBuffer(context) { momentId, outputPath, durationMs, success ->
        mainHandler.post {
            if (!isDisposed) {
                try {
                    channel.invokeMethod(
                        "onRollingLivePhotoReady",
                        mapOf(
                            "momentId" to momentId,
                            "outputPath" to outputPath,
                            "durationMs" to durationMs,
                            "success" to success
                        )
                    )
                } catch (_: Exception) {}
            }
        }
    }

    private var observedZoomLiveData: LiveData<ZoomState>? = null
    private var zoomStateObserver: Observer<ZoomState>? = null

    private var bindGeneration = 0
    private var isDisposed = false
    private var currentIsFront = false
    private var currentZoomRatio = 1.0f
    private var minZoomRatio = 1.0f
    private var maxZoomRatio = 4.0f
    private var flashModeStr = "off"

    // Dedicated ultrawide rear camera support for OEMs (Samsung/Xiaomi/Oppo)
    // that expose the 0.5x lens as a separate Camera2 back camera ID rather
    // than fusing minZoomRatio < 1.0 into DEFAULT_BACK_CAMERA.
    private var mainBackCameraId: String? = null
    private var ultrawideBackCameraId: String? = null
    private var ultrawideEquivalentZoom: Float = 0.5f
    private var mainBackMinZoom: Float = 1.0f
    private var mainBackMaxZoom: Float = 4.0f
    private var usingSeparateUltrawide: Boolean = false
    private var switchingLensForZoom: Boolean = false

    private var waitingForStreamAfterFreeze = false
    @Volatile private var sawFirstFrameAfterBind = false
    private val freezeFallbackRunnable = Runnable { clearFreezeOverlay(immediate = true) }

    private val zoomEaseInterpolator = PathInterpolator(0.22f, 1.0f, 0.36f, 1.0f)
    private var pendingZoomRatio: Float? = null
    private var lastDispatchedZoomRatio = Float.NaN
    private var lastZoomDispatchNanos = 0L
    private var vsyncScheduled = false
    private var isZoomAnimating = false
    private var animStartZoom = 1.0f
    private var animTargetZoom = 1.0f
    private var animStartNanos = 0L
    private var animDurationNanos = 0L
    private var lastEmittedNativeZoom = Float.NaN

    // Low-power gravity tilt stream (~20Hz) for subtle liquid-droplet parallax
    private val sensorManager: SensorManager? by lazy {
        context.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
    }
    private var tiltRegistered = false
    private var smoothTiltX = 0f
    private var smoothTiltY = 0f
    private var lastEmittedTiltX = 0f
    private var lastEmittedTiltY = 0f
    private var lastTiltEmitNanos = 0L

    private val tiltListener = object : SensorEventListener {
        override fun onSensorChanged(event: SensorEvent) {
            if (isDisposed) return
            // Map gravity X/Y into normalized [-1, 1] gentle hand-tilt range
            val gx = (-event.values[0] / 6.5f).coerceIn(-1f, 1f)
            val gy = ((event.values[1] - 5.2f) / 6.5f).coerceIn(-1f, 1f)
            smoothTiltX += (gx - smoothTiltX) * 0.16f
            smoothTiltY += (gy - smoothTiltY) * 0.16f

            val now = System.nanoTime()
            if (now - lastTiltEmitNanos < 48_000_000L) return
            if (abs(smoothTiltX - lastEmittedTiltX) < 0.015f &&
                abs(smoothTiltY - lastEmittedTiltY) < 0.015f
            ) {
                return
            }
            lastTiltEmitNanos = now
            lastEmittedTiltX = smoothTiltX
            lastEmittedTiltY = smoothTiltY
            val tx = smoothTiltX.toDouble()
            val ty = smoothTiltY.toDouble()
            mainHandler.post {
                if (!isDisposed) {
                    try {
                        channel.invokeMethod("onTiltChanged", mapOf("tx" to tx, "ty" to ty))
                    } catch (_: Exception) {}
                }
            }
        }

        override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
    }

    private fun startTiltSensor() {
        if (isDisposed || tiltRegistered) return
        val mgr = sensorManager ?: return
        val sensor = mgr.getDefaultSensor(Sensor.TYPE_GRAVITY)
            ?: mgr.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
            ?: return
        try {
            tiltRegistered = mgr.registerListener(tiltListener, sensor, SensorManager.SENSOR_DELAY_UI)
        } catch (_: Exception) {
            tiltRegistered = false
        }
    }

    private fun stopTiltSensor() {
        if (!tiltRegistered) return
        tiltRegistered = false
        try {
            sensorManager?.unregisterListener(tiltListener)
        } catch (_: Exception) {}
    }

    private val captureTelemetryCallback = object : CameraCaptureSession.CaptureCallback() {
        override fun onCaptureCompleted(
            session: CameraCaptureSession,
            request: CaptureRequest,
            result: TotalCaptureResult
        ) {
            if (waitingForStreamAfterFreeze && !sawFirstFrameAfterBind) {
                sawFirstFrameAfterBind = true
                mainHandler.post {
                    if (!isDisposed && waitingForStreamAfterFreeze) {
                        clearFreezeOverlay(immediate = false)
                    }
                }
            }
        }
    }

    private val zoomFrameCallback = Choreographer.FrameCallback { _ ->
        vsyncScheduled = false
        if (isDisposed) {
            isZoomAnimating = false
            pendingZoomRatio = null
            return@FrameCallback
        }
        val now = System.nanoTime()
        if (isZoomAnimating) {
            val elapsed = (now - animStartNanos).coerceAtLeast(0L)
            val rawT = if (animDurationNanos > 0L) {
                (elapsed.toDouble() / animDurationNanos.toDouble()).coerceIn(0.0, 1.0)
            } else 1.0
            val done = rawT >= 1.0
            val eased = if (done) 1.0 else zoomEaseInterpolator.getInterpolation(rawT.toFloat()).toDouble()
            val next = if (done) {
                animTargetZoom
            } else {
                (animStartZoom.toDouble() * (animTargetZoom.toDouble() / animStartZoom.toDouble()).pow(eased))
                    .toFloat()
                    .coerceIn(minZoomRatio, maxZoomRatio)
            }
            currentZoomRatio = next
            if (done) {
                isZoomAnimating = false
                dispatchZoomToCamera(next, now, force = true)
                emitNativeZoomToFlutter(next, force = true)
            } else {
                if (lastZoomDispatchNanos == 0L || now - lastZoomDispatchNanos >= MIN_ZOOM_DISPATCH_INTERVAL_NS) {
                    dispatchZoomToCamera(next, now, force = false)
                }
                emitNativeZoomToFlutter(next, force = false)
                scheduleZoomFrame()
            }
            return@FrameCallback
        }
        val pending = pendingZoomRatio ?: return@FrameCallback
        if (lastZoomDispatchNanos == 0L || now - lastZoomDispatchNanos >= MIN_ZOOM_DISPATCH_INTERVAL_NS) {
            pendingZoomRatio = null
            dispatchZoomToCamera(pending, now, force = false)
        } else {
            scheduleZoomFrame()
        }
    }

    init {
        activeOwner = this
        channel.setMethodCallHandler(this)
    }

    override fun getView(): View = rootContainer

    override fun dispose() {
        isDisposed = true
        bindGeneration++
        stopActiveRecordingQuietly()
        rollingLiveBuffer.release()
        stopAllZoomScheduling()
        stopTiltSensor()
        detachZoomStateObserver()
        mainHandler.removeCallbacks(freezeFallbackRunnable)
        if (activeOwner === this) {
            volumeShutterArmed = false
            channel.setMethodCallHandler(null)
            activeOwner = null
        }
        try {
            cameraProvider?.unbindAll()
        } catch (_: Exception) {}
        camera = null
        previewUseCase = null
        imageCapture = null
        imageAnalysis = null
        videoCapture = null
        ioExecutor.shutdown()
        analysisExecutor.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "bindCamera" -> {
                val isFront = call.argument<Boolean>("isFront") ?: false
                val initialZoom = (call.argument<Number>("initialZoom") ?: 1.0).toFloat()
                val flashMode = call.argument<String>("flashMode") ?: "off"
                val freezeFrame = call.argument<Boolean>("freezeFrame") ?: false
                val enableVideoMode = call.argument<Boolean>("enableVideoMode") ?: false
                val enableRollingLive = call.argument<Boolean>("enableRollingLive") ?: false
                val mirrorFront = call.argument<Boolean>("mirrorFront") ?: true
                val filmLookKey = call.argument<String>("filmLookKey") ?: "original"
                bindCamera(
                    isFront = isFront,
                    initialZoom = initialZoom,
                    flashMode = flashMode,
                    freezeFrame = freezeFrame,
                    enableVideoMode = enableVideoMode,
                    enableRollingLive = enableRollingLive,
                    mirrorFront = mirrorFront,
                    filmLookKey = filmLookKey,
                    result = result
                )
            }
            "setLiveCaptureConfig" -> {
                currentMirrorFront = call.argument<Boolean>("mirrorFront") ?: currentMirrorFront
                currentFilmLookKey = call.argument<String>("filmLookKey") ?: currentFilmLookKey
                rollingLiveBuffer.updateCaptureConfig(
                    isFront = currentIsFront,
                    mirrorFrontCamera = currentMirrorFront,
                    lookKey = currentFilmLookKey
                )
                result.success(null)
            }
            "commitRollingLivePhoto" -> {
                val momentId = call.argument<String>("momentId") ?: ""
                val outputPath = call.argument<String>("outputPath") ?: ""
                val preMs = (call.argument<Number>("preMs") ?: 1100).toLong()
                val postMs = (call.argument<Number>("postMs") ?: 900).toLong()
                val triggerUs = System.nanoTime() / 1000L
                val accepted = if (momentId.isNotBlank() && outputPath.isNotBlank()) {
                    rollingLiveBuffer.commitCapture(
                        momentId = momentId,
                        outputPath = outputPath,
                        preDurationMs = preMs,
                        postDurationMs = postMs,
                        triggerMonotonicUs = triggerUs
                    )
                } else {
                    false
                }
                result.success(accepted)
            }
            "setZoomRatio" -> {
                val z = (call.argument<Number>("zoom") ?: 1.0).toFloat()
                handleSetZoomRatio(z)
                result.success(null)
            }
            "animateZoomTo" -> {
                val z = (call.argument<Number>("zoom") ?: 1.0).toFloat()
                val durationMs = (call.argument<Number>("durationMs") ?: 200).toLong()
                handleAnimateZoomTo(z, durationMs)
                result.success(null)
            }
            "setFlashMode" -> {
                val mode = call.argument<String>("mode") ?: "off"
                applyFlashMode(mode)
                result.success(null)
            }
            "setFocusPoint" -> {
                val nx = (call.argument<Number>("nx") ?: 0.5).toFloat().coerceIn(0f, 1f)
                val ny = (call.argument<Number>("ny") ?: 0.5).toFloat().coerceIn(0f, 1f)
                applyFocusPoint(nx, ny)
                result.success(null)
            }
            "setExposureNormalized" -> {
                val evNorm = (call.argument<Number>("ev") ?: 0.0).toFloat().coerceIn(-1f, 1f)
                applyNormalizedExposure(evNorm)
                result.success(null)
            }
            "setVolumeShutterEnabled" -> {
                volumeShutterArmed = call.argument<Boolean>("enabled") ?: false
                result.success(null)
            }
            "capturePreviewSnapshot" -> capturePreviewSnapshot(result)
            "takePicture" -> takePicture(result)
            "startVideoClip" -> {
                val outputPath = call.argument<String>("outputPath") ?: ""
                val withAudio = call.argument<Boolean>("withAudio") ?: true
                startVideoClip(outputPath, withAudio, result)
            }
            "stopVideoClip" -> {
                stopVideoClip(result)
            }
            "unbindAll" -> {
                bindGeneration++
                volumeShutterArmed = false
                stopActiveRecordingQuietly()
                rollingLiveBuffer.stop(flushPending = true)
                stopAllZoomScheduling()
                stopTiltSensor()
                detachZoomStateObserver()
                try {
                    cameraProvider?.unbindAll()
                    camera = null
                    previewUseCase = null
                    imageCapture = null
                    imageAnalysis = null
                    videoCapture = null
                } catch (_: Exception) {}
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun captureFreezeFrame() {
        try {
            val bmp = previewView.bitmap
            if (bmp != null) {
                freezeOverlayView.setImageBitmap(bmp)
                freezeOverlayView.alpha = 1f
                freezeOverlayView.visibility = View.VISIBLE
                waitingForStreamAfterFreeze = true
                sawFirstFrameAfterBind = false
                mainHandler.removeCallbacks(freezeFallbackRunnable)
                mainHandler.postDelayed(freezeFallbackRunnable, 650L)
            }
        } catch (_: Exception) {}
    }

    private fun clearFreezeOverlay(immediate: Boolean) {
        waitingForStreamAfterFreeze = false
        mainHandler.removeCallbacks(freezeFallbackRunnable)
        if (freezeOverlayView.visibility != View.VISIBLE) return
        if (immediate) {
            freezeOverlayView.visibility = View.GONE
            freezeOverlayView.setImageBitmap(null)
        } else {
            freezeOverlayView.animate()
                .alpha(0f)
                .setDuration(140L)
                .withEndAction {
                    freezeOverlayView.visibility = View.GONE
                    freezeOverlayView.alpha = 1f
                    freezeOverlayView.setImageBitmap(null)
                }
                .start()
        }
    }

    @OptIn(ExperimentalCamera2Interop::class)
    private fun computeHorizontalFovRad(cameraId: String, mgr: CameraManager): Double? {
        return try {
            val chars = mgr.getCameraCharacteristics(cameraId)
            val caps = chars.get(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES)
            if (caps != null &&
                !caps.contains(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES_BACKWARD_COMPATIBLE)
            ) {
                return null
            }
            val focal = chars.get(CameraCharacteristics.LENS_INFO_AVAILABLE_FOCAL_LENGTHS)
                ?.filter { it.isFinite() && it > 0.1f }
                ?.minOrNull() ?: return null
            val sensorSize: SizeF? = chars.get(CameraCharacteristics.SENSOR_INFO_PHYSICAL_SIZE)
            if (sensorSize != null && sensorSize.width > 0.5f) {
                2.0 * atan(sensorSize.width.toDouble() / (2.0 * focal.toDouble()))
            } else {
                // Fallback proxy proportional to inverse focal length
                2.0 * atan(3.2 / focal.toDouble())
            }
        } catch (_: Exception) {
            null
        }
    }

    @OptIn(ExperimentalCamera2Interop::class)
    private fun discoverSeparateUltrawideLens(
        provider: ProcessCameraProvider,
        defaultBackInfo: CameraInfo
    ) {
        mainBackCameraId = null
        ultrawideBackCameraId = null
        ultrawideEquivalentZoom = 0.5f
        try {
            val mgr = context.getSystemService(Context.CAMERA_SERVICE) as? CameraManager ?: return
            val defaultId = Camera2CameraInfo.from(defaultBackInfo).cameraId
            mainBackCameraId = defaultId
            val mainFov = computeHorizontalFovRad(defaultId, mgr) ?: return

            var bestWideId: String? = null
            var bestWideFov = mainFov
            for (info in provider.availableCameraInfos) {
                val c2 = Camera2CameraInfo.from(info)
                val facing = c2.getCameraCharacteristic(CameraCharacteristics.LENS_FACING)
                if (facing != CameraCharacteristics.LENS_FACING_BACK) continue
                val id = c2.cameraId
                if (id == defaultId) continue
                val fov = computeHorizontalFovRad(id, mgr) ?: continue
                // True ultrawide is at least ~15 deg (0.26 rad) wider than main 1x lens
                if (fov > bestWideFov + 0.26) {
                    bestWideFov = fov
                    bestWideId = id
                }
            }
            if (bestWideId != null) {
                val mainTan = tan(mainFov / 2.0)
                val wideTan = tan(bestWideFov / 2.0)
                val rawRatio = if (wideTan > 1e-4) (mainTan / wideTan).toFloat() else 0.5f
                ultrawideBackCameraId = bestWideId
                ultrawideEquivalentZoom = if (rawRatio <= 0.56f) 0.5f else 0.6f
            }
        } catch (_: Exception) {
            ultrawideBackCameraId = null
        }
    }

    @OptIn(ExperimentalCamera2Interop::class)
    private fun selectorForCameraId(cameraId: String): CameraSelector {
        return CameraSelector.Builder()
            .requireLensFacing(CameraSelector.LENS_FACING_BACK)
            .addCameraFilter { infos ->
                infos.filter {
                    try {
                        Camera2CameraInfo.from(it).cameraId == cameraId
                    } catch (_: Exception) {
                        false
                    }
                }
            }
            .build()
    }

    private fun buildVideoCaptureUseCase(): VideoCapture<Recorder> {
        val recorder = Recorder.Builder()
            .setQualitySelector(
                QualitySelector.from(
                    Quality.HD,
                    FallbackStrategy.lowerQualityOrHigherThan(Quality.SD)
                )
            )
            .build()
        return VideoCapture.Builder(recorder)
            .setTargetRotation(Surface.ROTATION_0)
            .build()
    }

    private fun stopActiveRecordingQuietly() {
        val rec = activeRecording
        activeRecording = null
        if (rec != null) {
            try {
                rec.stop()
            } catch (_: Exception) {}
        }
        if (torchEnabledForRecording) {
            torchEnabledForRecording = false
            try {
                camera?.cameraControl?.enableTorch(false)
            } catch (_: Exception) {}
        }
    }

    @Suppress("DEPRECATION")
    private fun buildLiveAnalysisUseCase(): ImageAnalysis {
        return ImageAnalysis.Builder()
            .setTargetResolution(Size(480, 480))
            .setTargetRotation(Surface.ROTATION_0)
            .setOutputImageFormat(ImageAnalysis.OUTPUT_IMAGE_FORMAT_RGBA_8888)
            .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
            .build()
            .also { analysis ->
                analysis.setAnalyzer(analysisExecutor) { proxy ->
                    rollingLiveBuffer.offerCameraFrame(proxy)
                }
            }
    }

    @OptIn(ExperimentalCamera2Interop::class)
    @SuppressLint("RestrictedApi")
    private fun bindCamera(
        isFront: Boolean,
        initialZoom: Float,
        flashMode: String,
        freezeFrame: Boolean,
        enableVideoMode: Boolean,
        enableRollingLive: Boolean,
        mirrorFront: Boolean,
        filmLookKey: String,
        result: MethodChannel.Result
    ) {
        if (isDisposed) {
            result.error("DISPOSED", "Camera view disposed", null)
            return
        }
        val gen = ++bindGeneration
        stopActiveRecordingQuietly()
        rollingLiveBuffer.stop(flushPending = true)
        currentIsFront = isFront
        currentVideoMode = enableVideoMode
        currentRollingLiveEnabled = enableRollingLive && !enableVideoMode
        currentMirrorFront = mirrorFront
        currentFilmLookKey = filmLookKey
        rollingLiveBuffer.updateCaptureConfig(
            isFront = isFront,
            mirrorFrontCamera = mirrorFront,
            lookKey = filmLookKey
        )
        usingSeparateUltrawide = false
        switchingLensForZoom = false
        stopAllZoomScheduling()
        detachZoomStateObserver()
        lastDispatchedZoomRatio = Float.NaN
        lastZoomDispatchNanos = 0L
        flashModeStr = flashMode

        if (freezeFrame) {
            captureFreezeFrame()
        }

        val providerFuture = ProcessCameraProvider.getInstance(context)
        providerFuture.addListener({
            if (isDisposed || gen != bindGeneration) {
                try {
                    result.success(null)
                } catch (_: Exception) {}
                return@addListener
            }
            try {
                val provider = providerFuture.get()
                cameraProvider = provider

                val desiredSelector = if (isFront) {
                    CameraSelector.DEFAULT_FRONT_CAMERA
                } else {
                    CameraSelector.DEFAULT_BACK_CAMERA
                }
                val selector = if (provider.hasCamera(desiredSelector)) {
                    desiredSelector
                } else if (provider.hasCamera(CameraSelector.DEFAULT_BACK_CAMERA)) {
                    CameraSelector.DEFAULT_BACK_CAMERA
                } else {
                    CameraSelector.DEFAULT_FRONT_CAMERA
                }

                val previewBuilder = Preview.Builder()
                    .setTargetRotation(Surface.ROTATION_0)
                val previewExt = Camera2Interop.Extender(previewBuilder)
                previewExt.setSessionCaptureCallback(captureTelemetryCallback)
                selectSmoothFpsRange(isFront)?.let { fps ->
                    previewExt.setCaptureRequestOption(
                        CaptureRequest.CONTROL_AE_TARGET_FPS_RANGE,
                        fps
                    )
                }
                val preview = previewBuilder.build().also {
                    it.surfaceProvider = previewView.surfaceProvider
                }

                provider.unbindAll()
                val bound: Camera
                var rollingLiveActive = false
                if (enableVideoMode) {
                    val vidCap = buildVideoCaptureUseCase()
                    bound = provider.bindToLifecycle(
                        activity as LifecycleOwner,
                        selector,
                        preview,
                        vidCap
                    )
                    videoCapture = vidCap
                    imageCapture = null
                    imageAnalysis = null
                } else {
                    val imgCap = ImageCapture.Builder()
                        .setCaptureMode(ImageCapture.CAPTURE_MODE_MINIMIZE_LATENCY)
                        .setTargetRotation(Surface.ROTATION_0)
                        .setFlashMode(mapFlashMode(flashMode))
                        .build()
                    if (currentRollingLiveEnabled) {
                        val analysis = buildLiveAnalysisUseCase()
                        bound = try {
                            val camWithLive = provider.bindToLifecycle(
                                activity as LifecycleOwner,
                                selector,
                                preview,
                                imgCap,
                                analysis
                            )
                            rollingLiveActive = rollingLiveBuffer.start()
                            if (rollingLiveActive) {
                                imageAnalysis = analysis
                            } else {
                                imageAnalysis = null
                            }
                            camWithLive
                        } catch (_: Exception) {
                            // Graceful automatic fallback on LEGACY/LIMITED devices
                            // that cannot run 3 CameraX use cases concurrently
                            rollingLiveBuffer.stop(flushPending = false)
                            imageAnalysis = null
                            provider.unbindAll()
                            provider.bindToLifecycle(
                                activity as LifecycleOwner,
                                selector,
                                preview,
                                imgCap
                            )
                        }
                    } else {
                        imageAnalysis = null
                        bound = provider.bindToLifecycle(
                            activity as LifecycleOwner,
                            selector,
                            preview,
                            imgCap
                        )
                    }
                    imageCapture = imgCap
                    videoCapture = null
                }
                camera = bound
                previewUseCase = preview

                val zoomState = bound.cameraInfo.zoomState.value
                var hwMin = zoomState?.minZoomRatio?.takeIf { it.isFinite() && it > 0f } ?: 1.0f
                var hwMax = (zoomState?.maxZoomRatio?.takeIf { it.isFinite() && it >= hwMin } ?: 4.0f)
                    .coerceAtMost(8.0f)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    try {
                        val c2Range = Camera2CameraInfo.from(bound.cameraInfo)
                            .getCameraCharacteristic(CameraCharacteristics.CONTROL_ZOOM_RATIO_RANGE)
                        if (c2Range != null) {
                            if (c2Range.lower.isFinite() && c2Range.lower > 0f && c2Range.lower < hwMin) {
                                hwMin = c2Range.lower
                            }
                            if (c2Range.upper.isFinite() && c2Range.upper > hwMax) {
                                hwMax = c2Range.upper.coerceAtMost(8.0f)
                            }
                        }
                    } catch (_: Exception) {}
                }

                if (!isFront && hwMin >= 0.88f) {
                    // Check whether OEM exposes 0.5x ultrawide as a separate back camera ID
                    discoverSeparateUltrawideLens(provider, bound.cameraInfo)
                } else {
                    ultrawideBackCameraId = null
                    mainBackCameraId = null
                }

                mainBackMinZoom = hwMin
                mainBackMaxZoom = hwMax
                minZoomRatio = if (!isFront && ultrawideBackCameraId != null) {
                    min(hwMin, ultrawideEquivalentZoom)
                } else {
                    hwMin
                }
                maxZoomRatio = hwMax

                val targetZoom = initialZoom.coerceIn(minZoomRatio, maxZoomRatio)
                currentZoomRatio = targetZoom
                val hwTarget = targetZoom.coerceIn(hwMin, hwMax)
                bound.cameraControl.setZoomRatio(hwTarget)
                attachZoomStateObserver(bound)

                val hasFront = provider.hasCamera(CameraSelector.DEFAULT_FRONT_CAMERA)
                val hasBack = provider.hasCamera(CameraSelector.DEFAULT_BACK_CAMERA)
                val fixedSensorRotation = bound.cameraInfo.getSensorRotationDegrees(Surface.ROTATION_0)
                val evState = bound.cameraInfo.exposureState
                val evRange = if (evState.isExposureCompensationSupported) {
                    evState.exposureCompensationRange
                } else {
                    Range(0, 0)
                }
                startTiltSensor()

                result.success(
                    mapOf(
                        "minZoom" to minZoomRatio.toDouble(),
                        "maxZoom" to maxZoomRatio.toDouble(),
                        "appliedZoom" to targetZoom.toDouble(),
                        "hasFlash" to bound.cameraInfo.hasFlashUnit(),
                        "canSwitchCamera" to (hasFront && hasBack),
                        "sensorRotationDegrees" to fixedSensorRotation,
                        "minEv" to evRange.lower,
                        "maxEv" to evRange.upper,
                        "rollingLiveActive" to rollingLiveActive
                    )
                )
            } catch (e: Exception) {
                clearFreezeOverlay(immediate = true)
                result.error("BIND_FAILED", e.message ?: "Failed to bind camera", null)
            }
        }, ContextCompat.getMainExecutor(context))
    }

    @OptIn(ExperimentalCamera2Interop::class)
    @SuppressLint("RestrictedApi")
    private fun switchBackLensForZoom(useUltrawide: Boolean, unifiedZoom: Float) {
        val provider = cameraProvider ?: return
        if (isDisposed || currentIsFront || switchingLensForZoom || activeRecording != null) return
        val targetId = if (useUltrawide) ultrawideBackCameraId else mainBackCameraId
        if (targetId == null) return

        switchingLensForZoom = true
        val gen = ++bindGeneration
        stopAllZoomScheduling()
        detachZoomStateObserver()
        captureFreezeFrame()

        try {
            val selector = selectorForCameraId(targetId)
            val previewBuilder = Preview.Builder()
                .setTargetRotation(Surface.ROTATION_0)
            val previewExt = Camera2Interop.Extender(previewBuilder)
            previewExt.setSessionCaptureCallback(captureTelemetryCallback)
            selectSmoothFpsRange(false)?.let { fps ->
                previewExt.setCaptureRequestOption(
                    CaptureRequest.CONTROL_AE_TARGET_FPS_RANGE,
                    fps
                )
            }
            val preview = previewBuilder.build().also {
                it.surfaceProvider = previewView.surfaceProvider
            }

            provider.unbindAll()
            rollingLiveBuffer.stop(flushPending = true)
            val bound: Camera
            if (currentVideoMode) {
                val vidCap = buildVideoCaptureUseCase()
                bound = provider.bindToLifecycle(
                    activity as LifecycleOwner,
                    selector,
                    preview,
                    vidCap
                )
                videoCapture = vidCap
                imageCapture = null
                imageAnalysis = null
            } else {
                val imgCap = ImageCapture.Builder()
                    .setCaptureMode(ImageCapture.CAPTURE_MODE_MINIMIZE_LATENCY)
                    .setTargetRotation(Surface.ROTATION_0)
                    .setFlashMode(mapFlashMode(flashModeStr))
                    .build()
                if (currentRollingLiveEnabled) {
                    val analysis = buildLiveAnalysisUseCase()
                    bound = try {
                        val camWithLive = provider.bindToLifecycle(
                            activity as LifecycleOwner,
                            selector,
                            preview,
                            imgCap,
                            analysis
                        )
                        if (rollingLiveBuffer.start()) {
                            imageAnalysis = analysis
                        } else {
                            imageAnalysis = null
                        }
                        camWithLive
                    } catch (_: Exception) {
                        rollingLiveBuffer.stop(flushPending = false)
                        imageAnalysis = null
                        provider.unbindAll()
                        provider.bindToLifecycle(
                            activity as LifecycleOwner,
                            selector,
                            preview,
                            imgCap
                        )
                    }
                } else {
                    imageAnalysis = null
                    bound = provider.bindToLifecycle(
                        activity as LifecycleOwner,
                        selector,
                        preview,
                        imgCap
                    )
                }
                imageCapture = imgCap
                videoCapture = null
            }
            if (isDisposed || gen != bindGeneration) {
                switchingLensForZoom = false
                return
            }
            camera = bound
            previewUseCase = preview
            usingSeparateUltrawide = useUltrawide

            val clampedUnified = unifiedZoom.coerceIn(minZoomRatio, maxZoomRatio)
            currentZoomRatio = clampedUnified
            val hwZoom = mapUnifiedToHardwareZoom(bound, clampedUnified, useUltrawide)
            lastDispatchedZoomRatio = clampedUnified
            lastZoomDispatchNanos = System.nanoTime()
            bound.cameraControl.setZoomRatio(hwZoom)
            attachZoomStateObserver(bound)
            emitNativeZoomToFlutter(clampedUnified, force = true)
        } catch (_: Exception) {
            clearFreezeOverlay(immediate = true)
        } finally {
            switchingLensForZoom = false
        }
    }

    private fun mapUnifiedToHardwareZoom(
        cam: Camera,
        unifiedZoom: Float,
        isUltrawide: Boolean
    ): Float {
        val zs = cam.cameraInfo.zoomState.value
        val hwMin = zs?.minZoomRatio?.takeIf { it.isFinite() && it > 0f } ?: 1.0f
        val hwMax = zs?.maxZoomRatio?.takeIf { it.isFinite() && it >= hwMin } ?: 4.0f
        return if (isUltrawide) {
            (unifiedZoom / ultrawideEquivalentZoom).coerceIn(hwMin, hwMax)
        } else {
            unifiedZoom.coerceIn(hwMin, hwMax)
        }
    }

    private fun selectSmoothFpsRange(isFront: Boolean): Range<Int>? {
        return try {
            val mgr = context.getSystemService(Context.CAMERA_SERVICE) as? CameraManager ?: return null
            val targetFacing = if (isFront) {
                CameraCharacteristics.LENS_FACING_FRONT
            } else {
                CameraCharacteristics.LENS_FACING_BACK
            }
            for (id in mgr.cameraIdList) {
                val chars = mgr.getCameraCharacteristics(id)
                if (chars.get(CameraCharacteristics.LENS_FACING) == targetFacing) {
                    val ranges = chars.get(CameraCharacteristics.CONTROL_AE_AVAILABLE_TARGET_FPS_RANGES)
                    if (!ranges.isNullOrEmpty()) {
                        return ranges.firstOrNull { it.lower == 24 && it.upper == 30 }
                            ?: ranges.firstOrNull { it.lower == 30 && it.upper == 30 }
                            ?: ranges.filter { it.upper == 30 }.maxByOrNull { it.lower }
                    }
                }
            }
            null
        } catch (_: Exception) {
            null
        }
    }

    private fun mapFlashMode(mode: String): Int = when (mode) {
        "always", "on" -> ImageCapture.FLASH_MODE_ON
        "auto" -> ImageCapture.FLASH_MODE_AUTO
        else -> ImageCapture.FLASH_MODE_OFF
    }

    private fun applyFlashMode(mode: String) {
        flashModeStr = mode
        try {
            imageCapture?.flashMode = mapFlashMode(mode)
        } catch (_: Exception) {}
    }

    private fun applyFocusPoint(nx: Float, ny: Float) {
        val cam = camera ?: return
        try {
            val w = previewView.width.toFloat().coerceAtLeast(1f)
            val h = previewView.height.toFloat().coerceAtLeast(1f)
            val pt = previewView.meteringPointFactory.createPoint(nx * w, ny * h)
            val action = FocusMeteringAction.Builder(pt)
                .setAutoCancelDuration(3, TimeUnit.SECONDS)
                .build()
            cam.cameraControl.startFocusAndMetering(action)
            // Reset exposure to neutral on each new tap-to-focus so vertical drag starts fresh
            if (cam.cameraInfo.exposureState.isExposureCompensationSupported) {
                cam.cameraControl.setExposureCompensationIndex(0)
            }
        } catch (_: Exception) {}
    }

    private fun applyNormalizedExposure(evNorm: Float) {
        val cam = camera ?: return
        try {
            val state = cam.cameraInfo.exposureState
            if (!state.isExposureCompensationSupported) return
            val range = state.exposureCompensationRange
            val idx = if (evNorm >= 0f) {
                (evNorm * range.upper).roundToInt()
            } else {
                (-evNorm * range.lower).roundToInt()
            }.coerceIn(range.lower, range.upper)
            cam.cameraControl.setExposureCompensationIndex(idx)
        } catch (_: Exception) {}
    }

    private fun dispatchVolumeShutterToFlutter() {
        mainHandler.post {
            if (!isDisposed) {
                try {
                    channel.invokeMethod("onVolumeShutterPressed", null)
                } catch (_: Exception) {}
            }
        }
    }

    private fun capturePreviewSnapshot(result: MethodChannel.Result) {
        if (isDisposed) {
            result.success(null)
            return
        }
        val rawBmp = try {
            previewView.bitmap
        } catch (_: Exception) {
            null
        }
        if (rawBmp == null || rawBmp.width <= 0 || rawBmp.height <= 0) {
            result.success(null)
            return
        }
        ioExecutor.execute {
            var cropped: Bitmap? = null
            var scaled: Bitmap? = null
            try {
                val side = min(rawBmp.width, rawBmp.height)
                val x = (rawBmp.width - side) / 2
                val y = (rawBmp.height - side) / 2
                cropped = Bitmap.createBitmap(rawBmp, x, y, side, side)
                val targetSide = min(side, 240)
                scaled = if (side > targetSide) {
                    Bitmap.createScaledBitmap(cropped, targetSide, targetSide, true)
                } else {
                    cropped
                }
                val baos = ByteArrayOutputStream(16384)
                scaled.compress(Bitmap.CompressFormat.JPEG, 82, baos)
                val bytes = baos.toByteArray()
                mainHandler.post {
                    try {
                        result.success(bytes)
                    } catch (_: Exception) {}
                }
            } catch (_: Exception) {
                mainHandler.post {
                    try {
                        result.success(null)
                    } catch (_: Exception) {}
                }
            } finally {
                if (scaled != null && scaled !== cropped && scaled !== rawBmp) {
                    try { scaled.recycle() } catch (_: Exception) {}
                }
                if (cropped != null && cropped !== rawBmp) {
                    try { cropped.recycle() } catch (_: Exception) {}
                }
                try { rawBmp.recycle() } catch (_: Exception) {}
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun startVideoClip(
        outputPath: String,
        withAudio: Boolean,
        result: MethodChannel.Result
    ) {
        val vc = videoCapture
        if (isDisposed || vc == null || outputPath.isBlank()) {
            result.error("NOT_READY", "Video capture not bound", null)
            return
        }
        if (activeRecording != null) {
            result.error("BUSY", "Recording already active", null)
            return
        }
        try {
            val outFile = File(outputPath)
            outFile.parentFile?.mkdirs()
            if (outFile.exists()) {
                outFile.delete()
            }

            if (!currentIsFront &&
                (flashModeStr == "always" || flashModeStr == "on") &&
                camera?.cameraInfo?.hasFlashUnit() == true
            ) {
                try {
                    camera?.cameraControl?.enableTorch(true)
                    torchEnabledForRecording = true
                } catch (_: Exception) {}
            }

            val fileOpts = FileOutputOptions.Builder(outFile).build()
            var pending = vc.output.prepareRecording(context, fileOpts)
            val hasAudioPerm = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.RECORD_AUDIO
            ) == PackageManager.PERMISSION_GRANTED
            if (withAudio && hasAudioPerm) {
                pending = pending.withAudioEnabled()
            }

            val recording = pending.start(ContextCompat.getMainExecutor(context)) { event ->
                when (event) {
                    is VideoRecordEvent.Start -> {
                        if (!isDisposed) {
                            try {
                                channel.invokeMethod("onVideoClipStarted", null)
                            } catch (_: Exception) {}
                        }
                    }
                    is VideoRecordEvent.Finalize -> {
                        activeRecording = null
                        if (torchEnabledForRecording) {
                            torchEnabledForRecording = false
                            try {
                                camera?.cameraControl?.enableTorch(false)
                            } catch (_: Exception) {}
                        }
                        val validFile = outFile.exists() && outFile.length() > 1024L
                        val hasError = event.hasError() && !validFile
                        val durationMs = TimeUnit.NANOSECONDS.toMillis(
                            event.recordingStats.recordedDurationNanos
                        )
                        if (hasError || !validFile) {
                            try {
                                if (outFile.exists()) outFile.delete()
                            } catch (_: Exception) {}
                            mainHandler.post {
                                if (!isDisposed) {
                                    try {
                                        channel.invokeMethod(
                                            "onVideoClipFinalized",
                                            mapOf(
                                                "outputPath" to outFile.absolutePath,
                                                "coverPath" to null,
                                                "hasError" to true,
                                                "durationMs" to durationMs
                                            )
                                        )
                                    } catch (_: Exception) {}
                                }
                            }
                        } else {
                            ioExecutor.execute {
                                val coverPath = extractVideoCoverFrame(outFile)
                                mainHandler.post {
                                    if (!isDisposed) {
                                        try {
                                            channel.invokeMethod(
                                                "onVideoClipFinalized",
                                                mapOf(
                                                    "outputPath" to outFile.absolutePath,
                                                    "coverPath" to coverPath,
                                                    "hasError" to false,
                                                    "durationMs" to durationMs
                                                )
                                            )
                                        } catch (_: Exception) {}
                                    }
                                }
                            }
                        }
                    }
                }
            }
            activeRecording = recording
            result.success(true)
        } catch (e: Exception) {
            stopActiveRecordingQuietly()
            result.error("RECORD_ERR", e.message ?: "Failed to start clip", null)
        }
    }

    private fun stopVideoClip(result: MethodChannel.Result) {
        val rec = activeRecording
        if (rec != null) {
            try {
                rec.stop()
            } catch (_: Exception) {}
        }
        result.success(rec != null)
    }

    private fun extractVideoCoverFrame(videoFile: File): String? {
        val retriever = MediaMetadataRetriever()
        var frame: Bitmap? = null
        return try {
            retriever.setDataSource(videoFile.absolutePath)
            frame = retriever.getFrameAtTime(150_000L, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                ?: retriever.getFrameAtTime(0L, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
            if (frame == null) return null
            val outCover = File(context.cacheDir, "jotlook_vcover_${System.currentTimeMillis()}.jpg")
            FileOutputStream(outCover).use { fos ->
                frame.compress(Bitmap.CompressFormat.JPEG, 92, fos)
            }
            outCover.absolutePath
        } catch (_: Exception) {
            null
        } finally {
            try { frame?.recycle() } catch (_: Exception) {}
            try { retriever.release() } catch (_: Exception) {}
        }
    }

    private fun takePicture(result: MethodChannel.Result) {
        val cap = imageCapture
        if (isDisposed || cap == null) {
            result.error("NOT_READY", "Camera is not initialized", null)
            return
        }
        // Strictly lock capture & preview targetRotation to Surface.ROTATION_0
        // (portrait-up relative to chassis) so sideways/upside-down creative shots
        // NEVER auto-rotate away from what the user framed in the 1:1 viewfinder!
        previewUseCase?.targetRotation = Surface.ROTATION_0
        cap.targetRotation = Surface.ROTATION_0
        val outFile = File(context.cacheDir, "jotlook_cap_${System.currentTimeMillis()}.jpg")
        val opts = ImageCapture.OutputFileOptions.Builder(outFile).build()
        cap.takePicture(
            opts,
            ioExecutor,
            object : ImageCapture.OnImageSavedCallback {
                override fun onImageSaved(outputFileResults: ImageCapture.OutputFileResults) {
                    mainHandler.post {
                        try {
                            result.success(outFile.absolutePath)
                        } catch (_: Exception) {}
                    }
                }

                override fun onError(exception: ImageCaptureException) {
                    mainHandler.post {
                        try {
                            result.error("CAPTURE_ERR", exception.message ?: "Capture failed", null)
                        } catch (_: Exception) {}
                    }
                }
            }
        )
    }

    private fun scheduleZoomFrame() {
        if (isDisposed || vsyncScheduled) return
        vsyncScheduled = true
        try {
            choreographer.postFrameCallback(zoomFrameCallback)
        } catch (_: Exception) {
            vsyncScheduled = false
        }
    }

    private fun stopAllZoomScheduling() {
        isZoomAnimating = false
        pendingZoomRatio = null
        lastEmittedNativeZoom = Float.NaN
        if (vsyncScheduled) {
            vsyncScheduled = false
            try {
                choreographer.removeFrameCallback(zoomFrameCallback)
            } catch (_: Exception) {}
        }
    }

    private fun handleSetZoomRatio(rawZoom: Float) {
        if (isDisposed || !rawZoom.isFinite()) return
        isZoomAnimating = false
        val clamped = rawZoom.coerceIn(minZoomRatio, maxZoomRatio)
        currentZoomRatio = clamped
        val now = System.nanoTime()
        if (!vsyncScheduled && (lastZoomDispatchNanos == 0L || now - lastZoomDispatchNanos >= MIN_ZOOM_DISPATCH_INTERVAL_NS)) {
            pendingZoomRatio = null
            dispatchZoomToCamera(clamped, now, force = false)
        } else {
            pendingZoomRatio = clamped
            scheduleZoomFrame()
        }
    }

    private fun handleAnimateZoomTo(rawTarget: Float, durationMs: Long) {
        if (isDisposed || !rawTarget.isFinite()) return
        val target = rawTarget.coerceIn(minZoomRatio, maxZoomRatio)

        // If crossing the 1.0x boundary with a separate physical ultrawide lens,
        // swap directly with zero-blink freeze frame instead of animating through a dead zone.
        if (!currentIsFront && ultrawideBackCameraId != null) {
            val needUw = target < 0.96f
            if (needUw != usingSeparateUltrawide) {
                switchBackLensForZoom(useUltrawide = needUw, unifiedZoom = target)
                return
            }
        }

        val start = currentZoomRatio.coerceIn(minZoomRatio, maxZoomRatio)
        if (abs(target - start) < 0.002f) {
            isZoomAnimating = false
            currentZoomRatio = target
            dispatchZoomToCamera(target, System.nanoTime(), force = true)
            emitNativeZoomToFlutter(target, force = true)
            return
        }
        pendingZoomRatio = null
        isZoomAnimating = true
        animStartZoom = start.coerceAtLeast(0.1f)
        animTargetZoom = target.coerceAtLeast(0.1f)
        animStartNanos = System.nanoTime()
        animDurationNanos = durationMs.coerceIn(80L, 450L) * 1_000_000L
        lastEmittedNativeZoom = Float.NaN
        scheduleZoomFrame()
    }

    private fun dispatchZoomToCamera(target: Float, nowNanos: Long, force: Boolean) {
        val cam = camera ?: return
        val clamped = target.coerceIn(minZoomRatio, maxZoomRatio)

        // Seamless lens switch during continuous pinch-zoom across 1.0x
        if (!currentIsFront && ultrawideBackCameraId != null) {
            val needUw = clamped < 0.96f
            if (needUw != usingSeparateUltrawide) {
                switchBackLensForZoom(useUltrawide = needUw, unifiedZoom = clamped)
                return
            }
        }

        if (!force && lastDispatchedZoomRatio.isFinite() && abs(clamped - lastDispatchedZoomRatio) < ZOOM_DEDUPE_EPSILON) {
            return
        }
        lastDispatchedZoomRatio = clamped
        lastZoomDispatchNanos = nowNanos
        try {
            val hwZoom = mapUnifiedToHardwareZoom(cam, clamped, usingSeparateUltrawide)
            cam.cameraControl.setZoomRatio(hwZoom)
        } catch (_: Exception) {}
    }

    private fun emitNativeZoomToFlutter(zoom: Float, force: Boolean) {
        if (isDisposed) return
        if (!force && lastEmittedNativeZoom.isFinite() && abs(zoom - lastEmittedNativeZoom) < NATIVE_ZOOM_EMIT_EPSILON) {
            return
        }
        lastEmittedNativeZoom = zoom
        try {
            channel.invokeMethod("onNativeZoomChanged", zoom.toDouble())
        } catch (_: Exception) {}
    }

    private fun detachZoomStateObserver() {
        val ld = observedZoomLiveData
        val obs = zoomStateObserver
        observedZoomLiveData = null
        zoomStateObserver = null
        if (ld != null && obs != null) {
            try {
                ld.removeObserver(obs)
            } catch (_: Exception) {}
        }
    }

    private fun attachZoomStateObserver(boundCamera: Camera) {
        detachZoomStateObserver()
        val ld = boundCamera.cameraInfo.zoomState
        val obs = Observer<ZoomState> { state ->
            if (isDisposed || camera !== boundCamera) return@Observer
            // When separate physical ultrawide lens is active/available, keep the
            // unified zoom range (e.g. 0.5x..8.0x) stable across lens swaps.
            if (!currentIsFront && ultrawideBackCameraId != null) {
                return@Observer
            }
            val prevMin = minZoomRatio
            val prevMax = maxZoomRatio
            if (state.minZoomRatio.isFinite() && state.minZoomRatio > 0f) {
                minZoomRatio = state.minZoomRatio
            }
            if (state.maxZoomRatio.isFinite() && state.maxZoomRatio >= minZoomRatio) {
                maxZoomRatio = state.maxZoomRatio.coerceAtMost(8.0f)
            }
            if (abs(minZoomRatio - prevMin) > 0.01f || abs(maxZoomRatio - prevMax) > 0.05f) {
                mainHandler.post {
                    if (!isDisposed) {
                        try {
                            channel.invokeMethod(
                                "onZoomRangeChanged",
                                mapOf("minZoom" to minZoomRatio.toDouble(), "maxZoom" to maxZoomRatio.toDouble())
                            )
                        } catch (_: Exception) {}
                    }
                }
            }
        }
        observedZoomLiveData = ld
        zoomStateObserver = obs
        try {
            ld.observe(activity as LifecycleOwner, obs)
        } catch (_: Exception) {}
    }
}
