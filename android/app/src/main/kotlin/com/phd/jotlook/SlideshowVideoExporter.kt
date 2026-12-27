package com.phd.jotlook

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.media.Image
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import org.json.JSONObject
import java.io.File
import java.nio.ByteBuffer
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * Pure native Android H.264 MP4 slideshow exporter (24 FPS) using MediaCodec +
 * MediaMuxer. Renders each moment clipped to its exact captured Jotlook organic
 * blob silhouette with smooth cross-dissolve transitions, subtle Ken Burns
 * breathe, monochrome editorial dates, and captions — 100% offline, zero FFmpeg.
 */
object SlideshowVideoExporter {
    private const val WIDTH = 720
    private const val HEIGHT = 1280
    private const val FPS = 24
    private const val BITRATE = 4_800_000
    private const val MIME = MediaFormat.MIMETYPE_VIDEO_AVC
    private val cancelled = AtomicBoolean(false)

    fun cancel() {
        cancelled.set(true)
    }

    private data class SlideMedia(
        val bitmap: Bitmap?,
        val blobPath: Path,
        val dateLabel: String,
        val caption: String,
        val dominantColor: Int
    )

    fun export(
        imagePaths: List<String>,
        dates: List<String>,
        captions: List<String>,
        blobSpecsJson: List<String>,
        audioPaths: List<String> = emptyList(),
        dominantColors: List<Int> = emptyList(),
        frameDurationMs: Int,
        watermarkText: String?,
        outputPath: String
    ): String {
        if (imagePaths.isEmpty()) {
            throw IllegalArgumentException("No images provided")
        }
        cancelled.set(false)

        val outFile = File(outputPath)
        outFile.parentFile?.mkdirs()
        if (outFile.exists()) outFile.delete()

        // Probe valid matching AAC audio clips so the slideshow carries real
        // ambient sound bites losslessly (zero re-encoding, graceful silent fallback).
        val (audioFormat, validAudioFiles) = probeCompatibleAudioClips(audioPaths)

        val format = MediaFormat.createVideoFormat(MIME, WIDTH, HEIGHT).apply {
            setInteger(
                MediaFormat.KEY_COLOR_FORMAT,
                MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible
            )
            setInteger(MediaFormat.KEY_BIT_RATE, BITRATE)
            setInteger(MediaFormat.KEY_FRAME_RATE, FPS)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
        }

        val codec = MediaCodec.createEncoderByType(MIME)
        val muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        val bufferInfo = MediaCodec.BufferInfo()

        var trackIndex = -1
        var audioTrackIndex = -1
        var muxerStarted = false

        val photoSize = WIDTH - 80f
        val photoLeft = (WIDTH - photoSize) / 2f
        val photoTop = (HEIGHT - photoSize) / 2f - 48f
        val destRect = RectF(photoLeft, photoTop, photoLeft + photoSize, photoTop + photoSize)

        val frameBitmap = Bitmap.createBitmap(WIDTH, HEIGHT, Bitmap.Config.ARGB_8888)
        val frameCanvas = Canvas(frameBitmap)
        val pixels = IntArray(WIDTH * HEIGHT)

        var currentSlide: SlideMedia? = null
        var nextSlide: SlideMedia? = null

        fun loadSlide(index: Int): SlideMedia {
            val raw = BitmapFactory.decodeFile(imagePaths[index])
            val scaled = if (raw != null) {
                val target = photoSize.roundToInt()
                if (raw.width > target * 1.3f || raw.height > target * 1.3f) {
                    val s = Bitmap.createScaledBitmap(raw, target, target, true)
                    raw.recycle()
                    s
                } else {
                    raw
                }
            } else {
                null
            }
            val blobPath = buildOrganicBlobPath(
                rect = destRect,
                specJson = blobSpecsJson.getOrNull(index)
            )
            return SlideMedia(
                bitmap = scaled,
                blobPath = blobPath,
                dateLabel = dates.getOrNull(index) ?: "",
                caption = captions.getOrNull(index)?.trim() ?: "",
                dominantColor = dominantColors.getOrNull(index) ?: 0xFF3A3A44.toInt()
            )
        }

        try {
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()

            // For a single-photo "Living Memory" export with ambient audio, match
            // the video duration tightly to the real audio clip duration (1.8s..6.0s)!
            var effectiveFrameDurationMs = frameDurationMs
            if (imagePaths.size == 1 && audioFormat != null &&
                audioFormat.containsKey(MediaFormat.KEY_DURATION)
            ) {
                try {
                    val audioMs = (audioFormat.getLong(MediaFormat.KEY_DURATION) / 1000L).toInt()
                    if (audioMs in 1_800..6_000) {
                        effectiveFrameDurationMs = audioMs
                    }
                } catch (_: Exception) {}
            }

            val framesPerPhoto = max(4, (effectiveFrameDurationMs * FPS / 1000.0).roundToInt())
            val crossFadeFrames = if (imagePaths.size > 1) {
                min(6, max(2, framesPerPhoto / 3))
            } else {
                0
            }
            val frameDurationUs = 1_000_000L / FPS
            var frameIndex = 0L

            fun drainEncoder(endOfStream: Boolean) {
                while (true) {
                    val outIdx = codec.dequeueOutputBuffer(bufferInfo, 10_000)
                    when {
                        outIdx == MediaCodec.INFO_TRY_AGAIN_LATER -> {
                            if (!endOfStream) break
                        }
                        outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                            trackIndex = muxer.addTrack(codec.outputFormat)
                            if (audioFormat != null) {
                                try {
                                    audioTrackIndex = muxer.addTrack(audioFormat)
                                } catch (_: Exception) {
                                    audioTrackIndex = -1
                                }
                            }
                            muxer.start()
                            muxerStarted = true
                        }
                        outIdx >= 0 -> {
                            val encoded = codec.getOutputBuffer(outIdx)
                            if (encoded != null && bufferInfo.size > 0 &&
                                (bufferInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0 &&
                                muxerStarted
                            ) {
                                encoded.position(bufferInfo.offset)
                                encoded.limit(bufferInfo.offset + bufferInfo.size)
                                muxer.writeSampleData(trackIndex, encoded, bufferInfo)
                            }
                            codec.releaseOutputBuffer(outIdx, false)
                            if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                                break
                            }
                        }
                    }
                }
            }

            currentSlide = loadSlide(0)

            for (i in imagePaths.indices) {
                val cur = currentSlide!!
                val hasNext = i + 1 < imagePaths.size
                if (hasNext) {
                    nextSlide = loadSlide(i + 1)
                }

                for (rep in 0 until framesPerPhoto) {
                    if (cancelled.get()) {
                        throw InterruptedException("Slideshow export cancelled")
                    }
                    val progress = rep.toFloat() / framesPerPhoto.toFloat()
                    val fadeStart = framesPerPhoto - crossFadeFrames
                    val blendT = if (hasNext && crossFadeFrames > 0 && rep >= fadeStart) {
                        val rawT = (rep - fadeStart + 1).toFloat() / (crossFadeFrames + 1).toFloat()
                        // Smooth cubic S-curve dissolve
                        rawT * rawT * (3f - 2f * rawT)
                    } else {
                        0f
                    }

                    // Cinematic 0.35s fade-in on opening slide & fade-out on closing slide
                    val bookendFrames = min(8, max(3, framesPerPhoto / 2))
                    var masterEnvelope = 1f
                    if (i == 0 && rep < bookendFrames) {
                        val u = (rep + 1).toFloat() / (bookendFrames + 1).toFloat()
                        masterEnvelope = u * u * (3f - 2f * u)
                    } else if (!hasNext && rep >= framesPerPhoto - bookendFrames) {
                        val u = (framesPerPhoto - rep).toFloat() / (bookendFrames + 1).toFloat()
                        masterEnvelope = u * u * (3f - 2f * u)
                    }

                    renderFrame(
                        canvas = frameCanvas,
                        destRect = destRect,
                        current = cur,
                        next = if (blendT > 0.001f) nextSlide else null,
                        progress = progress,
                        blendT = blendT,
                        masterEnvelope = masterEnvelope,
                        watermarkText = watermarkText
                    )
                    frameBitmap.getPixels(pixels, 0, WIDTH, 0, 0, WIDTH, HEIGHT)

                    var queued = false
                    while (!queued) {
                        val inIdx = codec.dequeueInputBuffer(10_000)
                        if (inIdx >= 0) {
                            val inputImage = codec.getInputImage(inIdx)
                            val inputBuf = codec.getInputBuffer(inIdx)
                            if (inputImage != null) {
                                fillYuv420Image(inputImage, pixels, WIDTH, HEIGHT)
                                inputImage.close()
                            }
                            val byteCount = inputBuf?.capacity() ?: (WIDTH * HEIGHT * 3 / 2)
                            val ptsUs = frameIndex * frameDurationUs
                            codec.queueInputBuffer(inIdx, 0, byteCount, ptsUs, 0)
                            frameIndex++
                            queued = true
                        }
                        drainEncoder(false)
                    }
                }

                cur.bitmap?.recycle()
                currentSlide = nextSlide
                nextSlide = null
            }

            // Signal end of stream
            var eosSent = false
            while (!eosSent) {
                val inIdx = codec.dequeueInputBuffer(10_000)
                if (inIdx >= 0) {
                    codec.queueInputBuffer(
                        inIdx,
                        0,
                        0,
                        frameIndex * frameDurationUs,
                        MediaCodec.BUFFER_FLAG_END_OF_STREAM
                    )
                    eosSent = true
                }
                drainEncoder(false)
            }
            drainEncoder(true)

            // Mux lossless ambient sound bites sequentially across the video timeline
            if (muxerStarted && audioTrackIndex >= 0 && validAudioFiles.isNotEmpty()) {
                val totalVideoUs = frameIndex * frameDurationUs
                muxAmbientAudioTrack(
                    muxer = muxer,
                    audioTrackIndex = audioTrackIndex,
                    audioFiles = validAudioFiles,
                    totalVideoDurationUs = totalVideoUs
                )
            }
        } catch (e: Exception) {
            try {
                if (outFile.exists()) outFile.delete()
            } catch (_: Exception) {}
            throw e
        } finally {
            currentSlide?.bitmap?.recycle()
            nextSlide?.bitmap?.recycle()
            frameBitmap.recycle()
            try {
                codec.stop()
            } catch (_: Exception) {}
            try {
                codec.release()
            } catch (_: Exception) {}
            try {
                if (muxerStarted) muxer.stop()
            } catch (_: Exception) {}
            try {
                muxer.release()
            } catch (_: Exception) {}
        }

        return outputPath
    }

    private fun renderFrame(
        canvas: Canvas,
        destRect: RectF,
        current: SlideMedia,
        next: SlideMedia?,
        progress: Float,
        blendT: Float,
        masterEnvelope: Float,
        watermarkText: String?
    ) {
        // Obsidian Darkroom #08080A matching Jotlook's signature OLED surface
        canvas.drawColor(Color.rgb(8, 8, 10))

        val env = masterEnvelope.coerceIn(0f, 1f)

        // Subtle cinema ambient glow tinted with each photo's real dominant color,
        // cross-fading smoothly from slide to slide like a short film!
        val c1 = current.dominantColor
        val c2 = next?.dominantColor ?: c1
        val tCol = if (next != null) blendT.coerceIn(0f, 1f) else 0f
        val r = (Color.red(c1) + (Color.red(c2) - Color.red(c1)) * tCol).roundToInt().coerceIn(0, 255)
        val g = (Color.green(c1) + (Color.green(c2) - Color.green(c1)) * tCol).roundToInt().coerceIn(0, 255)
        val b = (Color.blue(c1) + (Color.blue(c2) - Color.blue(c1)) * tCol).roundToInt().coerceIn(0, 255)
        val glowCenterX = destRect.centerX()
        val glowCenterY = destRect.centerY() - 28f
        val glowRadius = WIDTH * 0.86f
        val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = RadialGradient(
                glowCenterX,
                glowCenterY,
                glowRadius,
                intArrayOf(
                    Color.argb((46 * env).roundToInt().coerceIn(0, 255), r, g, b),
                    Color.argb((18 * env).roundToInt().coerceIn(0, 255), r, g, b),
                    Color.TRANSPARENT
                ),
                floatArrayOf(0f, 0.52f, 1f),
                Shader.TileMode.CLAMP
            )
        }
        canvas.drawRect(0f, 0f, WIDTH.toFloat(), HEIGHT.toFloat(), glowPaint)

        val curAlpha = ((1f - blendT) * env * 255f).roundToInt().coerceIn(0, 255)
        val curScale = 1.00f + 0.028f * progress
        drawOrganicSlideLayer(canvas, destRect, current, curScale, curAlpha)

        if (next != null && blendT > 0.005f) {
            val nextAlpha = (blendT * env * 255f).roundToInt().coerceIn(0, 255)
            val nextScale = 0.985f + 0.015f * blendT
            drawOrganicSlideLayer(canvas, destRect, next, nextScale, nextAlpha)
        }

        if (!watermarkText.isNullOrEmpty()) {
            val wmPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.argb((148 * env).roundToInt().coerceIn(0, 255), 146, 144, 138)
                textSize = 20f
                letterSpacing = 0.08f
                typeface = Typeface.create("sans-serif-light", Typeface.NORMAL)
                textAlign = Paint.Align.RIGHT
            }
            canvas.drawText(watermarkText, WIDTH - 38f, HEIGHT - 44f, wmPaint)
        }
    }

    private fun drawOrganicSlideLayer(
        canvas: Canvas,
        destRect: RectF,
        slide: SlideMedia,
        scale: Float,
        alpha: Int
    ) {
        if (alpha <= 2) return
        val cx = destRect.centerX()
        val cy = destRect.centerY()

        val bmp = slide.bitmap
        if (bmp != null) {
            canvas.save()
            canvas.clipPath(slide.blobPath)
            canvas.scale(scale, scale, cx, cy)
            val imgPaint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply {
                this.alpha = alpha
            }
            canvas.drawBitmap(bmp, Rect(0, 0, bmp.width, bmp.height), destRect, imgPaint)
            canvas.restore()

            val rimPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = 1.8f
                color = Color.argb((alpha * 0.28f).roundToInt(), 245, 244, 240)
            }
            canvas.drawPath(slide.blobPath, rimPaint)
        }

        if (slide.dateLabel.isNotEmpty()) {
            val datePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.argb((alpha * 0.74f).roundToInt(), 184, 182, 174)
                textSize = 22f
                letterSpacing = 0.08f
                typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
                textAlign = Paint.Align.CENTER
            }
            canvas.drawText(slide.dateLabel, cx, destRect.bottom + 58f, datePaint)
        }

        if (slide.caption.isNotEmpty()) {
            val clean = if (slide.caption.length > 44) {
                "${slide.caption.take(43)}…"
            } else {
                slide.caption
            }
            val captionPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.argb((alpha * 0.94f).roundToInt(), 245, 244, 240)
                textSize = 28f
                typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.NORMAL)
                textAlign = Paint.Align.CENTER
            }
            canvas.drawText(clean, cx, destRect.bottom + 104f, captionPaint)
        }
    }

    /**
     * Builds the exact same superellipse Catmull-Rom organic blob Path as Dart's
     * [OrganicBlobPathGenerator.buildPath] so exported MP4 videos preserve each
     * moment's unique organic droplet silhouette.
     */
    private fun buildOrganicBlobPath(rect: RectF, specJson: String?): Path {
        val scales = mutableListOf<Double>()
        var rotation = 0.0
        if (!specJson.isNullOrBlank()) {
            try {
                val obj = JSONObject(specJson)
                val arr = obj.optJSONArray("s")
                if (arr != null && arr.length() >= 3) {
                    for (i in 0 until arr.length()) {
                        scales.add(arr.optDouble(i, 0.94).coerceIn(0.84, 1.02))
                    }
                }
                rotation = obj.optDouble("r", 0.0)
            } catch (_: Exception) {}
        }
        if (scales.size < 3) {
            repeat(9) { scales.add(0.95) }
        }

        val cx = rect.centerX().toDouble()
        val cy = rect.centerY().toDouble()
        val half = min(rect.width(), rect.height()) / 2.0
        val n = scales.size
        val ptsX = DoubleArray(n)
        val ptsY = DoubleArray(n)

        for (i in 0 until n) {
            val theta = (2.0 * PI * i / n) + rotation
            val cosT = abs(cos(theta))
            val sinT = abs(sin(theta))
            val p = 3.2
            val squircleNorm = (cosT.pow(p) + sinT.pow(p)).pow(-1.0 / p)
            val baseR = half * 0.96 * (0.65 + 0.35 * squircleNorm)
            val r = baseR * scales[i]
            ptsX[i] = cx + r * cos(theta)
            ptsY[i] = cy + r * sin(theta)
        }

        val path = Path()
        path.moveTo(ptsX[0].toFloat(), ptsY[0].toFloat())
        val tension = 1.0 / 6.0
        for (i in 0 until n) {
            val i0 = (i - 1 + n) % n
            val i1 = i
            val i2 = (i + 1) % n
            val i3 = (i + 2) % n

            val cp1x = ptsX[i1] + (ptsX[i2] - ptsX[i0]) * tension
            val cp1y = ptsY[i1] + (ptsY[i2] - ptsY[i0]) * tension
            val cp2x = ptsX[i2] - (ptsX[i3] - ptsX[i1]) * tension
            val cp2y = ptsY[i2] - (ptsY[i3] - ptsY[i1]) * tension

            path.cubicTo(
                cp1x.toFloat(),
                cp1y.toFloat(),
                cp2x.toFloat(),
                cp2y.toFloat(),
                ptsX[i2].toFloat(),
                ptsY[i2].toFloat()
            )
        }
        path.close()
        return path
    }

    private fun fillYuv420Image(image: Image, argb: IntArray, width: Int, height: Int) {
        val yPlane = image.planes[0]
        val uPlane = image.planes[1]
        val vPlane = image.planes[2]

        val yBuf = yPlane.buffer
        val uBuf = uPlane.buffer
        val vBuf = vPlane.buffer

        val yRowStride = yPlane.rowStride
        val yPixelStride = yPlane.pixelStride
        val uRowStride = uPlane.rowStride
        val uPixelStride = uPlane.pixelStride
        val vRowStride = vPlane.rowStride
        val vPixelStride = vPlane.pixelStride

        for (j in 0 until height) {
            val yRowOffset = j * yRowStride
            val uvRowOffsetU = (j shr 1) * uRowStride
            val uvRowOffsetV = (j shr 1) * vRowStride

            for (i in 0 until width) {
                val c = argb[j * width + i]
                val r = (c shr 16) and 0xFF
                val g = (c shr 8) and 0xFF
                val b = c and 0xFF

                val y = ((66 * r + 129 * g + 25 * b + 128) shr 8) + 16
                yBuf.put(yRowOffset + i * yPixelStride, y.coerceIn(0, 255).toByte())

                if ((j and 1) == 0 && (i and 1) == 0) {
                    val u = ((-38 * r - 74 * g + 112 * b + 128) shr 8) + 128
                    val v = ((112 * r - 94 * g - 18 * b + 128) shr 8) + 128
                    val col = i shr 1
                    uBuf.put(uvRowOffsetU + col * uPixelStride, u.coerceIn(0, 255).toByte())
                    vBuf.put(uvRowOffsetV + col * vPixelStride, v.coerceIn(0, 255).toByte())
                }
            }
        }
    }

    private fun probeCompatibleAudioClips(
        audioPaths: List<String>
    ): Pair<MediaFormat?, List<File>> {
        var refFormat: MediaFormat? = null
        var refMime: String? = null
        var refRate = -1
        var refChannels = -1
        val compatible = mutableListOf<File>()
        val seen = HashSet<String>()

        for (rawPath in audioPaths) {
            if (rawPath.isBlank() || !seen.add(rawPath)) continue
            val file = File(rawPath)
            if (!file.exists() || file.length() < 256L) continue

            val extractor = MediaExtractor()
            try {
                extractor.setDataSource(file.absolutePath)
                var foundFormat: MediaFormat? = null
                for (t in 0 until extractor.trackCount) {
                    val fmt = extractor.getTrackFormat(t)
                    val mime = fmt.getString(MediaFormat.KEY_MIME) ?: ""
                    if (mime.startsWith("audio/")) {
                        foundFormat = fmt
                        break
                    }
                }
                if (foundFormat != null) {
                    val mime = foundFormat.getString(MediaFormat.KEY_MIME) ?: ""
                    val rate = if (foundFormat.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                        foundFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                    } else {
                        -1
                    }
                    val channels = if (foundFormat.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                        foundFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                    } else {
                        -1
                    }
                    if (refFormat == null) {
                        refFormat = foundFormat
                        refMime = mime
                        refRate = rate
                        refChannels = channels
                        compatible.add(file)
                    } else if (mime == refMime && rate == refRate && channels == refChannels) {
                        compatible.add(file)
                    }
                }
            } catch (_: Exception) {
                // Skip unreadable audio clip safely
            } finally {
                try {
                    extractor.release()
                } catch (_: Exception) {}
            }
        }
        return Pair(refFormat, compatible)
    }

    private fun muxAmbientAudioTrack(
        muxer: MediaMuxer,
        audioTrackIndex: Int,
        audioFiles: List<File>,
        totalVideoDurationUs: Long
    ) {
        if (audioFiles.isEmpty() || totalVideoDurationUs <= 0L) return
        try {
            val buffer = ByteBuffer.allocate(256 * 1024)
            val info = MediaCodec.BufferInfo()
            val aacFrameStepUs = 23_220L
            val clipBudgetUs = max(1_800_000L, totalVideoDurationUs / audioFiles.size)

            var timelineCursorUs = 0L
            var lastWrittenPtsUs = -1L

            for (file in audioFiles) {
                if (timelineCursorUs >= totalVideoDurationUs) break
                val extractor = MediaExtractor()
                try {
                    extractor.setDataSource(file.absolutePath)
                    var trackIdx = -1
                    for (t in 0 until extractor.trackCount) {
                        val mime = extractor.getTrackFormat(t)
                            .getString(MediaFormat.KEY_MIME) ?: ""
                        if (mime.startsWith("audio/")) {
                            trackIdx = t
                            break
                        }
                    }
                    if (trackIdx < 0) continue
                    extractor.selectTrack(trackIdx)

                    var firstClipPtsUs = -1L
                    var clipWrittenSpanUs = 0L

                    while (true) {
                        buffer.clear()
                        val sampleSize = extractor.readSampleData(buffer, 0)
                        if (sampleSize <= 0) break
                        val sampleTimeUs = extractor.sampleTime
                        if (sampleTimeUs < 0L) break

                        if (firstClipPtsUs < 0L) firstClipPtsUs = sampleTimeUs
                        val clipLocalUs = max(0L, sampleTimeUs - firstClipPtsUs)
                        if (clipLocalUs >= clipBudgetUs) break

                        val candidatePtsUs = timelineCursorUs + clipLocalUs
                        val targetPtsUs = if (lastWrittenPtsUs < 0L) {
                            candidatePtsUs
                        } else {
                            max(lastWrittenPtsUs + 1_000L, candidatePtsUs)
                        }
                        if (targetPtsUs > totalVideoDurationUs) break

                        val sampleFlags = extractor.sampleFlags
                        val muxFlags = if ((sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC) != 0) {
                            MediaCodec.BUFFER_FLAG_KEY_FRAME
                        } else {
                            0
                        }

                        info.offset = 0
                        info.size = sampleSize
                        info.presentationTimeUs = targetPtsUs
                        info.flags = muxFlags

                        buffer.position(0)
                        buffer.limit(sampleSize)
                        muxer.writeSampleData(audioTrackIndex, buffer, info)

                        lastWrittenPtsUs = targetPtsUs
                        clipWrittenSpanUs = max(clipWrittenSpanUs, clipLocalUs + aacFrameStepUs)
                        if (!extractor.advance()) break
                    }

                    if (clipWrittenSpanUs > 0L) {
                        timelineCursorUs = max(
                            timelineCursorUs + clipWrittenSpanUs,
                            lastWrittenPtsUs + aacFrameStepUs
                        )
                    }
                } catch (_: Exception) {
                    // Never fail video export if an individual clip cannot be extracted
                } finally {
                    try {
                        extractor.release()
                    } catch (_: Exception) {}
                }
            }
        } catch (_: Exception) {
            // Keep video intact on any unexpected muxer audio issue
        }
    }
}
