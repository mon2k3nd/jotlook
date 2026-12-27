package com.phd.jotlook

import android.content.Context
import android.graphics.Matrix
import android.graphics.SurfaceTexture
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.Surface
import android.view.TextureView
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.File

class JotlookNativeVideoFactory(
    private val activity: MainActivity,
    private val messenger: BinaryMessenger
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val params = args as? Map<*, *>
        return JotlookNativeVideoView(activity, context, messenger, viewId, params)
    }
}

/**
 * Hardware-decoded center-crop 1:1 / aspect-preserving local MP4 player
 * backed by TextureView + MediaPlayer.
 * - Zero third-party plugin bloat.
 * - Never requests AudioFocus while muted (so ambient loops don't pause Spotify).
 * - Requests transient ducking AudioFocus when unmuted and abandons cleanly.
 */
class JotlookNativeVideoView(
    private val activity: MainActivity,
    private val context: Context,
    messenger: BinaryMessenger,
    viewId: Int,
    params: Map<*, *>?
) : PlatformView, MethodChannel.MethodCallHandler, TextureView.SurfaceTextureListener {

    private val mainHandler = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, "com.phd.jotlook/native_video_view_$viewId")

    private val textureView = TextureView(context).apply {
        isOpaque = false
        layoutParams = FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT
        )
    }

    private val container = FrameLayout(context).apply {
        layoutParams = FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT
        )
        addView(textureView)
    }

    private var filePath: String = (params?.get("filePath") as? String) ?: ""
    private var isMuted: Boolean = (params?.get("muted") as? Boolean) ?: true
    private var isLooping: Boolean = (params?.get("looping") as? Boolean) ?: true
    private var shouldAutoPlay: Boolean = (params?.get("autoPlay") as? Boolean) ?: true

    private var mediaPlayer: MediaPlayer? = null
    private var surface: Surface? = null
    private var isSurfaceReady = false
    private var isPrepared = false
    private var isDisposed = false
    private var videoWidth = 0
    private var videoHeight = 0

    private var focusRequest: AudioFocusRequest? = null
    private var hasAudioFocus = false
    private val focusListener = AudioManager.OnAudioFocusChangeListener { change ->
        if (change == AudioManager.AUDIOFOCUS_LOSS ||
            change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT
        ) {
            mainHandler.post {
                if (!isDisposed && !isMuted) {
                    isMuted = true
                    applyVolume()
                    abandonFocus()
                }
            }
        }
    }

    init {
        channel.setMethodCallHandler(this)
        textureView.surfaceTextureListener = this
    }

    override fun getView(): View = container

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (isDisposed) {
            result.success(null)
            return
        }
        when (call.method) {
            "setMuted" -> {
                val muted = call.argument<Boolean>("muted") ?: true
                isMuted = muted
                applyVolume()
                if (!muted && mediaPlayer?.isPlaying == true) {
                    requestFocus()
                } else if (muted) {
                    abandonFocus()
                }
                result.success(null)
            }
            "play" -> {
                shouldAutoPlay = true
                startPlaybackIfReady()
                result.success(null)
            }
            "pause" -> {
                shouldAutoPlay = false
                try {
                    if (mediaPlayer?.isPlaying == true) {
                        mediaPlayer?.pause()
                    }
                } catch (_: Exception) {}
                abandonFocus()
                result.success(null)
            }
            "seekTo" -> {
                val ms = call.argument<Int>("ms") ?: 0
                try {
                    if (isPrepared) {
                        mediaPlayer?.seekTo(ms.coerceAtLeast(0))
                    }
                } catch (_: Exception) {}
                result.success(null)
            }
            "loadFile" -> {
                filePath = call.argument<String>("filePath") ?: ""
                isMuted = call.argument<Boolean>("muted") ?: isMuted
                isLooping = call.argument<Boolean>("looping") ?: isLooping
                shouldAutoPlay = call.argument<Boolean>("autoPlay") ?: true
                if (isSurfaceReady) {
                    preparePlayer()
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    override fun onSurfaceTextureAvailable(st: SurfaceTexture, width: Int, height: Int) {
        if (isDisposed) return
        isSurfaceReady = true
        surface?.release()
        surface = Surface(st)
        preparePlayer()
    }

    override fun onSurfaceTextureSizeChanged(st: SurfaceTexture, width: Int, height: Int) {
        updateCenterCropTransform(width, height)
    }

    override fun onSurfaceTextureDestroyed(st: SurfaceTexture): Boolean {
        isSurfaceReady = false
        releasePlayer()
        return true
    }

    override fun onSurfaceTextureUpdated(st: SurfaceTexture) {}

    private fun preparePlayer() {
        releasePlayer()
        if (isDisposed || !isSurfaceReady) return
        val path = filePath.trim()
        if (path.isEmpty() || !File(path).exists()) {
            emitEvent("onError", "File not found")
            return
        }
        val surf = surface ?: return
        try {
            val mp = MediaPlayer()
            mediaPlayer = mp
            mp.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MOVIE)
                    .build()
            )
            mp.setSurface(surf)
            mp.setDataSource(path)
            mp.isLooping = isLooping
            mp.setOnVideoSizeChangedListener { _, w, h ->
                if (isDisposed) return@setOnVideoSizeChangedListener
                if (w > 0 && h > 0) {
                    videoWidth = w
                    videoHeight = h
                    mainHandler.post {
                        updateCenterCropTransform(textureView.width, textureView.height)
                    }
                }
            }
            mp.setOnPreparedListener { preparedMp ->
                if (isDisposed || preparedMp !== mediaPlayer) return@setOnPreparedListener
                isPrepared = true
                if (preparedMp.videoWidth > 0 && preparedMp.videoHeight > 0) {
                    videoWidth = preparedMp.videoWidth
                    videoHeight = preparedMp.videoHeight
                    updateCenterCropTransform(textureView.width, textureView.height)
                }
                applyVolume()
                if (shouldAutoPlay) {
                    startPlaybackIfReady()
                }
                emitEvent("onReady", null)
            }
            mp.setOnCompletionListener { completedMp ->
                if (isDisposed || completedMp !== mediaPlayer) return@setOnCompletionListener
                if (!isLooping) {
                    abandonFocus()
                    emitEvent("onCompleted", null)
                }
            }
            mp.setOnErrorListener { _, what, extra ->
                if (!isDisposed) {
                    abandonFocus()
                    emitEvent("onError", "MediaPlayer error $what/$extra")
                }
                true
            }
            mp.prepareAsync()
        } catch (e: Exception) {
            releasePlayer()
            emitEvent("onError", e.message ?: "Prepare failed")
        }
    }

    private fun startPlaybackIfReady() {
        val mp = mediaPlayer ?: return
        if (!isPrepared || isDisposed) return
        try {
            applyVolume()
            if (!isMuted) {
                requestFocus()
            }
            if (!mp.isPlaying) {
                mp.start()
            }
        } catch (_: Exception) {}
    }

    private fun applyVolume() {
        val v = if (isMuted) 0f else 1f
        try {
            mediaPlayer?.setVolume(v, v)
        } catch (_: Exception) {}
    }

    private fun updateCenterCropTransform(viewWidth: Int, viewHeight: Int) {
        if (viewWidth <= 0 || viewHeight <= 0 || videoWidth <= 0 || videoHeight <= 0) return
        val viewRatio = viewWidth.toFloat() / viewHeight.toFloat()
        val videoRatio = videoWidth.toFloat() / videoHeight.toFloat()
        val scaleX: Float
        val scaleY: Float
        if (videoRatio > viewRatio) {
            scaleX = videoRatio / viewRatio
            scaleY = 1f
        } else {
            scaleX = 1f
            scaleY = viewRatio / videoRatio
        }
        val matrix = Matrix()
        matrix.setScale(scaleX, scaleY, viewWidth / 2f, viewHeight / 2f)
        textureView.setTransform(matrix)
    }

    private fun requestFocus() {
        if (hasAudioFocus) return
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        try {
            val granted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                    .setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_MEDIA)
                            .setContentType(AudioAttributes.CONTENT_TYPE_MOVIE)
                            .build()
                    )
                    .setOnAudioFocusChangeListener(focusListener)
                    .build()
                focusRequest = req
                am.requestAudioFocus(req) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
            } else {
                @Suppress("DEPRECATION")
                am.requestAudioFocus(
                    focusListener,
                    AudioManager.STREAM_MUSIC,
                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK
                ) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
            }
            hasAudioFocus = granted
        } catch (_: Exception) {}
    }

    private fun abandonFocus() {
        if (!hasAudioFocus) return
        hasAudioFocus = false
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                focusRequest?.let { am.abandonAudioFocusRequest(it) }
                focusRequest = null
            } else {
                @Suppress("DEPRECATION")
                am.abandonAudioFocus(focusListener)
            }
        } catch (_: Exception) {}
    }

    private fun emitEvent(method: String, arg: Any?) {
        mainHandler.post {
            if (!isDisposed) {
                try {
                    channel.invokeMethod(method, arg)
                } catch (_: Exception) {}
            }
        }
    }

    private fun releasePlayer() {
        isPrepared = false
        abandonFocus()
        val mp = mediaPlayer
        mediaPlayer = null
        if (mp != null) {
            try {
                if (mp.isPlaying) mp.stop()
            } catch (_: Exception) {}
            try {
                mp.setSurface(null)
            } catch (_: Exception) {}
            try {
                mp.release()
            } catch (_: Exception) {}
        }
    }

    override fun dispose() {
        isDisposed = true
        channel.setMethodCallHandler(null)
        textureView.surfaceTextureListener = null
        releasePlayer()
        try {
            surface?.release()
        } catch (_: Exception) {}
        surface = null
    }
}
