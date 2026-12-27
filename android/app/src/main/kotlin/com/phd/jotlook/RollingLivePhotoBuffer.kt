package com.phd.jotlook

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Matrix
import android.graphics.Paint
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.media.MediaRecorder
import android.view.Surface
import androidx.camera.core.ImageProxy
import androidx.core.content.ContextCompat
import java.io.File
import java.nio.ByteBuffer
import java.util.ArrayDeque
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.max
import kotlin.math.min

/**
 * True iPhone-style 1-Tap Rolling Live Photo engine for Android.
 *
 * Keeps a lightweight compressed H.264 (+ optional AAC audio) circular buffer
 * strictly in RAM (~1.5s pre-capture, < 500 KB RAM, zero continuous disk I/O)
 * while the Camera viewfinder is active. On a single shutter tap, the user gets
 * an instant crisp still photo while this engine silently appends ~1.0s of
 * post-capture motion & real sound and atomically muxes a ~2.5s square MP4.
 *
 * Automatically stops and releases all codecs/sensors whenever the user leaves
 * the Camera screen so background battery consumption is 0%.
 */
class RollingLivePhotoBuffer(
    private val context: Context,
    private val onLivePhotoFinalized: (momentId: String, outputPath: String, durationMs: Int, success: Boolean) -> Unit
) {
    companion object {
        private const val VIDEO_SIZE = 360
        private const val VIDEO_FPS = 18
        private const val VIDEO_BITRATE = 1_100_000
        private const val FRAME_INTERVAL_NS = 54_000_000L // ~18 fps RAM-bounded cap
        private const val MAX_RING_DURATION_US = 2_600_000L // covers 1.1s pre + 0.9s post + keyframe slack
        private const val SAMPLE_RATE = 44_100
        private const val AUDIO_BITRATE = 64_000
    }

    private data class EncodedSample(
        val data: ByteArray,
        val wallUs: Long,
        val flags: Int
    )

    private data class PendingCommit(
        val momentId: String,
        val outputPath: String,
        val triggerWallUs: Long,
        val preUs: Long,
        val postUs: Long
    )

    private val lock = Any()
    private val running = AtomicBoolean(false)
    private val muxExecutor = Executors.newSingleThreadExecutor()

    private var videoCodec: MediaCodec? = null
    private var videoInputSurface: Surface? = null
    private var videoFormat: MediaFormat? = null
    private var videoDrainThread: Thread? = null

    private var audioRecord: AudioRecord? = null
    private var audioCodec: MediaCodec? = null
    private var audioFormat: MediaFormat? = null
    private var audioThread: Thread? = null

    private val videoRing = ArrayDeque<EncodedSample>(120)
    private val audioRing = ArrayDeque<EncodedSample>(180)
    private val pendingCommits = mutableListOf<PendingCommit>()

    @Volatile private var lastFrameSubmitNs = 0L
    @Volatile private var mirrorFront = false
    @Volatile private var isFrontLens = false
    @Volatile private var filmLookKey = "original"

    private var scratchBitmap: Bitmap? = null
    private val drawMatrix = Matrix()
    private val drawPaint = Paint(Paint.FILTER_BITMAP_FLAG)

    val isRunning: Boolean
        get() = running.get()

    fun updateCaptureConfig(
        isFront: Boolean,
        mirrorFrontCamera: Boolean,
        lookKey: String
    ) {
        isFrontLens = isFront
        mirrorFront = mirrorFrontCamera
        filmLookKey = lookKey
    }

    fun start(withAudio: Boolean = false): Boolean {
        if (running.get()) return true
        synchronized(lock) {
            videoRing.clear()
            audioRing.clear()
            pendingCommits.clear()
            videoFormat = null
            audioFormat = null
        }

        val okVideo = startVideoEncoder()
        if (!okVideo) {
            stop(flushPending = false)
            return false
        }
        running.set(true)
        startVideoDrainLoop()
        // V5 privacy & performance rule: Live ring buffer is silent by default
        // and never opens microphone in the Camera flow unless explicitly enabled.
        if (withAudio) {
            startAudioLoopIfPermitted()
        }
        return true
    }

    fun stop(flushPending: Boolean = true) {
        val wasRunning = running.getAndSet(false)
        if (flushPending && wasRunning) {
            flushAllPendingCommitsNow()
        } else {
            synchronized(lock) { pendingCommits.clear() }
        }

        try { audioThread?.interrupt() } catch (_: Exception) {}
        try { audioThread?.join(250) } catch (_: Exception) {}
        audioThread = null

        try { audioRecord?.stop() } catch (_: Exception) {}
        try { audioRecord?.release() } catch (_: Exception) {}
        audioRecord = null

        try { audioCodec?.stop() } catch (_: Exception) {}
        try { audioCodec?.release() } catch (_: Exception) {}
        audioCodec = null

        try { videoCodec?.signalEndOfInputStream() } catch (_: Exception) {}
        try { videoDrainThread?.join(250) } catch (_: Exception) {}
        videoDrainThread = null

        try { videoCodec?.stop() } catch (_: Exception) {}
        try { videoCodec?.release() } catch (_: Exception) {}
        videoCodec = null

        try { videoInputSurface?.release() } catch (_: Exception) {}
        videoInputSurface = null

        synchronized(lock) {
            videoRing.clear()
            audioRing.clear()
            videoFormat = null
            audioFormat = null
        }
        try {
            scratchBitmap?.recycle()
        } catch (_: Exception) {}
        scratchBitmap = null
    }

    fun release() {
        stop(flushPending = false)
        muxExecutor.shutdown()
    }

    /**
     * Feeds an RGBA_8888 ImageProxy from CameraX ImageAnalysis into the rolling
     * hardware H.264 ring buffer at ~20fps. Always closes [imageProxy].
     */
    fun offerCameraFrame(imageProxy: ImageProxy) {
        try {
            if (!running.get()) return
            val surface = videoInputSurface ?: return
            val nowNs = System.nanoTime()
            if (nowNs - lastFrameSubmitNs < FRAME_INTERVAL_NS) return
            lastFrameSubmitNs = nowNs

            val plane = imageProxy.planes.firstOrNull() ?: return
            val width = imageProxy.width
            val height = imageProxy.height
            if (width <= 0 || height <= 0) return

            val pixelStride = plane.pixelStride
            val rowStride = plane.rowStride
            val rowPadding = rowStride - pixelStride * width
            val bufWidth = width + if (pixelStride > 0) rowPadding / pixelStride else 0

            val bmp = ensureScratchBitmap(bufWidth, height)
            val buffer = plane.buffer
            buffer.rewind()
            bmp.copyPixelsFromBuffer(buffer)

            val canvas: Canvas = try {
                surface.lockCanvas(null)
            } catch (_: Exception) {
                return
            }
            try {
                canvas.drawColor(Color.BLACK)
                val rotDeg = imageProxy.imageInfo.rotationDegrees.toFloat()
                val rotated = (rotDeg == 90f || rotDeg == 270f)
                val srcW = if (rotated) height.toFloat() else width.toFloat()
                val srcH = if (rotated) width.toFloat() else height.toFloat()
                val scale = max(VIDEO_SIZE / srcW, VIDEO_SIZE / srcH)

                drawMatrix.reset()
                drawMatrix.postTranslate(-width * 0.5f, -height * 0.5f)
                if (rotDeg != 0f) {
                    drawMatrix.postRotate(rotDeg)
                }
                if (isFrontLens && mirrorFront) {
                    drawMatrix.postScale(-scale, scale)
                } else {
                    drawMatrix.postScale(scale, scale)
                }
                drawMatrix.postTranslate(VIDEO_SIZE * 0.5f, VIDEO_SIZE * 0.5f)

                drawPaint.colorFilter = colorFilterForLook(filmLookKey)
                canvas.drawBitmap(bmp, drawMatrix, drawPaint)
            } finally {
                try {
                    surface.unlockCanvasAndPost(canvas)
                } catch (_: Exception) {}
            }
        } catch (_: Exception) {
            // Never disrupt camera preview on any single frame error
        } finally {
            try {
                imageProxy.close()
            } catch (_: Exception) {}
        }
    }

    /**
     * Marks a 1-tap shutter trigger: freezes the ~1.1s pre-capture window and
     * keeps collecting ~0.9s of post-capture frames before muxing to [outputPath].
     * Overlapping rapid-fire taps safely share immutable ring segments keyed by ID.
     */
    fun commitCapture(
        momentId: String,
        outputPath: String,
        preDurationMs: Long = 1100L,
        postDurationMs: Long = 900L,
        triggerMonotonicUs: Long? = null
    ): Boolean {
        if (!running.get() || outputPath.isBlank()) {
            return false
        }
        val triggerUs = triggerMonotonicUs ?: (System.nanoTime() / 1000L)
        synchronized(lock) {
            pendingCommits.add(
                PendingCommit(
                    momentId = momentId,
                    outputPath = outputPath,
                    triggerWallUs = triggerUs,
                    preUs = preDurationMs.coerceIn(300L, 1800L) * 1000L,
                    postUs = postDurationMs.coerceIn(250L, 1400L) * 1000L
                )
            )
        }
        return true
    }

    private fun ensureScratchBitmap(w: Int, h: Int): Bitmap {
        val existing = scratchBitmap
        if (existing != null && !existing.isRecycled && existing.width == w && existing.height == h) {
            return existing
        }
        try {
            existing?.recycle()
        } catch (_: Exception) {}
        return Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888).also {
            scratchBitmap = it
        }
    }

    private fun startVideoEncoder(): Boolean {
        return try {
            val fmt = MediaFormat.createVideoFormat(
                MediaFormat.MIMETYPE_VIDEO_AVC,
                VIDEO_SIZE,
                VIDEO_SIZE
            ).apply {
                setInteger(
                    MediaFormat.KEY_COLOR_FORMAT,
                    MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface
                )
                setInteger(MediaFormat.KEY_BIT_RATE, VIDEO_BITRATE)
                setInteger(MediaFormat.KEY_FRAME_RATE, VIDEO_FPS)
                setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
            }
            val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
            codec.configure(fmt, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            val surface = codec.createInputSurface()
            codec.start()
            videoCodec = codec
            videoInputSurface = surface
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun startVideoDrainLoop() {
        val codec = videoCodec ?: return
        val thread = Thread({
            val info = MediaCodec.BufferInfo()
            while (running.get()) {
                try {
                    val outIdx = codec.dequeueOutputBuffer(info, 25_000L)
                    if (outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        synchronized(lock) {
                            videoFormat = codec.outputFormat
                        }
                    } else if (outIdx >= 0) {
                        val buf = codec.getOutputBuffer(outIdx)
                        if (buf != null && info.size > 0 &&
                            (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0
                        ) {
                            val bytes = ByteArray(info.size)
                            buf.position(info.offset)
                            buf.limit(info.offset + info.size)
                            buf.get(bytes)
                            val wallUs = System.nanoTime() / 1000L
                            synchronized(lock) {
                                videoRing.addLast(EncodedSample(bytes, wallUs, info.flags))
                                trimRingLocked(videoRing, wallUs, requireLeadingKeyframe = true)
                            }
                            checkReadyCommits(wallUs)
                        }
                        codec.releaseOutputBuffer(outIdx, false)
                    } else if (outIdx == MediaCodec.INFO_TRY_AGAIN_LATER) {
                        checkReadyCommits(System.nanoTime() / 1000L)
                    }
                } catch (_: Exception) {
                    if (!running.get()) break
                }
            }
        }, "JotlookLiveVideoDrain")
        thread.isDaemon = true
        videoDrainThread = thread
        thread.start()
    }

    @SuppressLint("MissingPermission")
    private fun startAudioLoopIfPermitted() {
        val granted = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
        if (!granted) return

        val minBuf = AudioRecord.getMinBufferSize(
            SAMPLE_RATE,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        )
        if (minBuf <= 0) return

        val recorder = try {
            AudioRecord(
                MediaRecorder.AudioSource.CAMCORDER,
                SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
                max(minBuf * 2, 4096)
            )
        } catch (_: Exception) {
            return
        }
        if (recorder.state != AudioRecord.STATE_INITIALIZED) {
            try { recorder.release() } catch (_: Exception) {}
            return
        }

        val codec = try {
            val fmt = MediaFormat.createAudioFormat(
                MediaFormat.MIMETYPE_AUDIO_AAC,
                SAMPLE_RATE,
                1
            ).apply {
                setInteger(
                    MediaFormat.KEY_AAC_PROFILE,
                    MediaCodecInfo.CodecProfileLevel.AACObjectLC
                )
                setInteger(MediaFormat.KEY_BIT_RATE, AUDIO_BITRATE)
                setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16384)
            }
            MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC).apply {
                configure(fmt, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
                start()
            }
        } catch (_: Exception) {
            try { recorder.release() } catch (_: Exception) {}
            return
        }

        audioRecord = recorder
        audioCodec = codec

        val thread = Thread({
            val pcmBuf = ByteArray(2048)
            val info = MediaCodec.BufferInfo()
            try {
                recorder.startRecording()
            } catch (_: Exception) {
                return@Thread
            }
            while (running.get() && !Thread.currentThread().isInterrupted) {
                try {
                    val read = recorder.read(pcmBuf, 0, pcmBuf.size)
                    if (read > 0) {
                        val inIdx = codec.dequeueInputBuffer(10_000L)
                        if (inIdx >= 0) {
                            val inBuf = codec.getInputBuffer(inIdx)
                            if (inBuf != null) {
                                inBuf.clear()
                                val toPut = min(read, inBuf.remaining())
                                inBuf.put(pcmBuf, 0, toPut)
                                codec.queueInputBuffer(
                                    inIdx,
                                    0,
                                    toPut,
                                    System.nanoTime() / 1000L,
                                    0
                                )
                            }
                        }
                    }
                    while (true) {
                        val outIdx = codec.dequeueOutputBuffer(info, 0L)
                        if (outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                            synchronized(lock) {
                                audioFormat = codec.outputFormat
                            }
                        } else if (outIdx >= 0) {
                            val outBuf = codec.getOutputBuffer(outIdx)
                            if (outBuf != null && info.size > 0 &&
                                (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0
                            ) {
                                val bytes = ByteArray(info.size)
                                outBuf.position(info.offset)
                                outBuf.limit(info.offset + info.size)
                                outBuf.get(bytes)
                                val wallUs = System.nanoTime() / 1000L
                                synchronized(lock) {
                                    audioRing.addLast(EncodedSample(bytes, wallUs, info.flags))
                                    trimRingLocked(audioRing, wallUs, requireLeadingKeyframe = false)
                                }
                            }
                            codec.releaseOutputBuffer(outIdx, false)
                        } else {
                            break
                        }
                    }
                } catch (_: Exception) {
                    if (!running.get()) break
                }
            }
        }, "JotlookLiveAudioRing")
        thread.isDaemon = true
        audioThread = thread
        thread.start()
    }

    private fun trimRingLocked(
        ring: ArrayDeque<EncodedSample>,
        nowUs: Long,
        requireLeadingKeyframe: Boolean
    ) {
        val cutoff = nowUs - MAX_RING_DURATION_US
        while (ring.size > 8 && ring.first().wallUs < cutoff) {
            if (requireLeadingKeyframe) {
                // Only pop if there is another keyframe later in the ring
                val iter = ring.iterator()
                iter.next() // skip head
                var hasNextKey = false
                while (iter.hasNext()) {
                    if ((iter.next().flags and MediaCodec.BUFFER_FLAG_KEY_FRAME) != 0) {
                        hasNextKey = true
                        break
                    }
                }
                if (!hasNextKey) break
            }
            ring.removeFirst()
        }
    }

    private fun checkReadyCommits(nowUs: Long) {
        val ready = mutableListOf<PendingCommit>()
        synchronized(lock) {
            val iter = pendingCommits.iterator()
            while (iter.hasNext()) {
                val c = iter.next()
                if (nowUs >= c.triggerWallUs + c.postUs) {
                    ready.add(c)
                    iter.remove()
                }
            }
        }
        for (commit in ready) {
            dispatchMux(commit)
        }
    }

    private fun flushAllPendingCommitsNow() {
        val pending: List<PendingCommit>
        synchronized(lock) {
            pending = pendingCommits.toList()
            pendingCommits.clear()
        }
        for (commit in pending) {
            dispatchMux(commit)
        }
    }

    private fun dispatchMux(commit: PendingCommit) {
        val vFmt: MediaFormat?
        val aFmt: MediaFormat?
        val vSamples: List<EncodedSample>
        val aSamples: List<EncodedSample>

        synchronized(lock) {
            vFmt = videoFormat
            aFmt = audioFormat
            val desiredStart = commit.triggerWallUs - commit.preUs
            val desiredEnd = commit.triggerWallUs + commit.postUs
            val allV = videoRing.toList()
            // Start strictly on a keyframe at or before desiredStart (or first available keyframe)
            var startIdx = -1
            for (i in allV.indices) {
                val s = allV[i]
                if ((s.flags and MediaCodec.BUFFER_FLAG_KEY_FRAME) != 0) {
                    if (s.wallUs <= desiredStart || startIdx < 0) {
                        startIdx = i
                    }
                    if (s.wallUs >= desiredStart) break
                }
            }
            vSamples = if (startIdx >= 0) {
                allV.subList(startIdx, allV.size).filter { it.wallUs <= desiredEnd }
            } else {
                emptyList()
            }
            val actualStart = vSamples.firstOrNull()?.wallUs ?: desiredStart
            val actualEnd = vSamples.lastOrNull()?.wallUs ?: desiredEnd
            aSamples = if (aFmt != null && vSamples.isNotEmpty()) {
                audioRing.filter { it.wallUs in actualStart..actualEnd }
            } else {
                emptyList()
            }
        }

        if (vFmt == null || vSamples.size < 6) {
            onLivePhotoFinalized(commit.momentId, commit.outputPath, 0, false)
            return
        }

        muxExecutor.execute {
            val outFile = File(commit.outputPath)
            val tmpFile = File("${commit.outputPath}.tmp")
            var muxer: MediaMuxer? = null
            try {
                outFile.parentFile?.mkdirs()
                if (tmpFile.exists()) tmpFile.delete()

                muxer = MediaMuxer(tmpFile.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
                val vTrack = muxer.addTrack(vFmt)
                val aTrack = if (aFmt != null && aSamples.size >= 4) {
                    muxer.addTrack(aFmt)
                } else {
                    -1
                }
                muxer.start()

                val baseUs = vSamples.first().wallUs
                val info = MediaCodec.BufferInfo()
                var lastVPts = -1L
                for (s in vSamples) {
                    var pts = (s.wallUs - baseUs).coerceAtLeast(0L)
                    if (pts <= lastVPts) pts = lastVPts + 33_333L
                    lastVPts = pts
                    info.set(0, s.data.size, pts, s.flags)
                    muxer.writeSampleData(vTrack, ByteBuffer.wrap(s.data), info)
                }

                if (aTrack >= 0) {
                    var lastAPts = -1L
                    for (s in aSamples) {
                        var pts = (s.wallUs - baseUs).coerceAtLeast(0L)
                        if (pts <= lastAPts) pts = lastAPts + 23_220L
                        lastAPts = pts
                        info.set(0, s.data.size, pts, s.flags)
                        muxer.writeSampleData(aTrack, ByteBuffer.wrap(s.data), info)
                    }
                }

                muxer.stop()
                muxer.release()
                muxer = null

                val valid = tmpFile.exists() && tmpFile.length() > 2048L
                if (!valid) {
                    try { tmpFile.delete() } catch (_: Exception) {}
                    onLivePhotoFinalized(commit.momentId, commit.outputPath, 0, false)
                    return@execute
                }
                if (outFile.exists()) outFile.delete()
                if (!tmpFile.renameTo(outFile)) {
                    tmpFile.copyTo(outFile, overwrite = true)
                    try { tmpFile.delete() } catch (_: Exception) {}
                }
                val durationMs = ((lastVPts.coerceAtLeast(0L)) / 1000L).toInt()
                onLivePhotoFinalized(commit.momentId, outFile.absolutePath, durationMs, true)
            } catch (_: Exception) {
                try { muxer?.release() } catch (_: Exception) {}
                try { if (tmpFile.exists()) tmpFile.delete() } catch (_: Exception) {}
                onLivePhotoFinalized(commit.momentId, commit.outputPath, 0, false)
            }
        }
    }

    /**
     * Matches Dart `JotlookFilmLook` 4x5 color matrices pixel-for-pixel so the
     * 1-tap Rolling Live Photo clip matches the captured still look identically.
     */
    private fun colorFilterForLook(key: String): ColorMatrixColorFilter? {
        val m: FloatArray = when (key) {
            // Sáng Trong (Airy Japanese/Korean morning clarity)
            "clear", "skyClear" -> floatArrayOf(
                1.03f, 0.01f, 0.00f, 0f, 8f,
                0.00f, 1.05f, 0.01f, 0f, 9f,
                0.00f, 0.02f, 1.09f, 0f, 11f,
                0f,    0f,    0f,    1f, 0f
            )
            // Nắng Chiều (Golden afternoon sunlight)
            "warm" -> floatArrayOf(
                1.09f, 0.04f, 0.00f, 0f, 8f,
                0.01f, 1.03f, 0.00f, 0f, 3f,
                0.00f, 0.02f, 0.90f, 0f, -5f,
                0f,    0f,    0f,    1f, 0f
            )
            // Phim Mờ (Soft lifted-shadow vintage film)
            "fade", "mono" -> floatArrayOf(
                0.86f, 0.10f, 0.04f, 0f, 18f,
                0.05f, 0.87f, 0.06f, 0f, 16f,
                0.04f, 0.09f, 0.83f, 0f, 20f,
                0f,    0f,    0f,    1f, 0f
            )
            else -> return null
        }
        return ColorMatrixColorFilter(ColorMatrix(m))
    }
}
