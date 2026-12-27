package com.phd.jotlook

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.sin
import kotlin.random.Random

/**
 * Pure synthesized mechanical foley sound effects (zero asset bloat, zero
 * third-party deps). Plays via USAGE_ASSISTANCE_SONIFICATION so it respects
 * the user's Android silent/vibrate ringer mode and never pauses background music.
 */
object JotlookSoundEffects {
    private const val SAMPLE_RATE = 44100
    private val executor = Executors.newSingleThreadExecutor()
    private val cache = ConcurrentHashMap<String, ShortArray>()

    fun play(context: Context, kind: String) {
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        if (am != null && am.ringerMode != AudioManager.RINGER_MODE_NORMAL) {
            return
        }
        executor.execute {
            try {
                val samples = cache.getOrPut(kind) { synthesize(kind) }
                if (samples.isEmpty()) return@execute
                playPcmStatic(samples)
            } catch (_: Exception) {}
        }
    }

    private fun playPcmStatic(samples: ShortArray) {
        val byteLen = samples.size * 2
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val format = AudioFormat.Builder()
            .setSampleRate(SAMPLE_RATE)
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
            .build()
        val track = AudioTrack.Builder()
            .setAudioAttributes(attrs)
            .setAudioFormat(format)
            .setBufferSizeInBytes(byteLen)
            .setTransferMode(AudioTrack.MODE_STATIC)
            .build()
        try {
            track.write(samples, 0, samples.size)
            track.play()
            val durationMs = ((samples.size.toLong() * 1000L) / SAMPLE_RATE) + 35L
            Thread.sleep(durationMs.coerceIn(40L, 450L))
        } catch (_: Exception) {
        } finally {
            try {
                track.stop()
            } catch (_: Exception) {}
            try {
                track.release()
            } catch (_: Exception) {}
        }
    }

    private fun synthesize(kind: String): ShortArray = when (kind) {
        "shutter" -> synthesizeShutter()
        "reelStop" -> synthesizeReelStop()
        "waxCrack" -> synthesizeWaxCrack()
        "paperTap" -> synthesizePaperTap()
        else -> ShortArray(0)
    }

    /** Crisp mechanical rangefinder leaf-shutter click + soft second curtain. */
    private fun synthesizeShutter(): ShortArray {
        val len = (SAMPLE_RATE * 0.056).toInt()
        val out = ShortArray(len)
        val rng = Random(4207)
        var prevNoise = 0.0
        for (i in 0 until len) {
            val t = i.toDouble() / SAMPLE_RATE
            val white = rng.nextDouble() * 2.0 - 1.0
            val highPassed = white - prevNoise * 0.68
            prevNoise = white

            // Primary metallic click at t = 0
            val c1Noise = highPassed * exp(-t * 420.0) * 0.55
            val c1Body = sin(2.0 * PI * 210.0 * t) * exp(-t * 145.0) * 0.42 +
                sin(2.0 * PI * 760.0 * t) * exp(-t * 280.0) * 0.25

            // Subtle second curtain settle at t = 23ms
            val t2 = t - 0.023
            val c2 = if (t2 > 0.0) {
                (highPassed * 0.24 * exp(-t2 * 520.0)) +
                    sin(2.0 * PI * 320.0 * t2) * exp(-t2 * 190.0) * 0.24
            } else {
                0.0
            }

            val v = (c1Noise + c1Body + c2) * 0.34
            out[i] = (v.coerceIn(-1.0, 1.0) * 32767.0).toInt().toShort()
        }
        return out
    }

    /** Warm tactile Super-8 / analog cassette reel stop clunk. */
    private fun synthesizeReelStop(): ShortArray {
        val len = (SAMPLE_RATE * 0.082).toInt()
        val out = ShortArray(len)
        val rng = Random(1984)
        for (i in 0 until len) {
            val t = i.toDouble() / SAMPLE_RATE
            val noise = rng.nextDouble() * 2.0 - 1.0
            val thud = sin(2.0 * PI * (155.0 - 45.0 * t) * t) * exp(-t * 68.0) * 0.62
            val click1 = noise * exp(-t * 360.0) * 0.28
            val t2 = t - 0.028
            val latch = if (t2 > 0.0) {
                sin(2.0 * PI * 490.0 * t2) * exp(-t2 * 170.0) * 0.34 +
                    noise * exp(-t2 * 480.0) * 0.16
            } else {
                0.0
            }
            val v = (thud + click1 + latch) * 0.34
            out[i] = (v.coerceIn(-1.0, 1.0) * 32767.0).toInt().toShort()
        }
        return out
    }

    /** Brittle sealing-wax snap & multi-crack burst + warm parchment unfold pop. */
    private fun synthesizeWaxCrack(): ShortArray {
        val len = (SAMPLE_RATE * 0.155).toInt()
        val out = ShortArray(len)
        val rng = Random(9137)
        var hp = 0.0
        val crackTimes = doubleArrayOf(0.0, 0.032, 0.068)
        val crackAmps = doubleArrayOf(0.85, 0.62, 0.48)
        for (i in 0 until len) {
            val t = i.toDouble() / SAMPLE_RATE
            val n = rng.nextDouble() * 2.0 - 1.0
            val crisp = n - hp * 0.55
            hp = n
            var sum = 0.0
            for (k in crackTimes.indices) {
                val dt = t - crackTimes[k]
                if (dt > 0.0) {
                    val snap = crisp * exp(-dt * 340.0) * crackAmps[k]
                    val tone = sin(2.0 * PI * (1180.0 + k * 240.0) * dt) *
                        exp(-dt * 260.0) * 0.30 * crackAmps[k]
                    sum += snap + tone
                }
            }
            // Warm deep envelope release resonance at 62ms
            val tPop = t - 0.062
            if (tPop > 0.0) {
                sum += sin(2.0 * PI * 185.0 * tPop) * exp(-tPop * 52.0) * 0.45
            }
            val v = sum * 0.36
            out[i] = (v.coerceIn(-1.0, 1.0) * 32767.0).toInt().toShort()
        }
        return out
    }

    /** Subtle archival paper flick / wooden desk tap. */
    private fun synthesizePaperTap(): ShortArray {
        val len = (SAMPLE_RATE * 0.034).toInt()
        val out = ShortArray(len)
        val rng = Random(701)
        var lp = 0.0
        for (i in 0 until len) {
            val t = i.toDouble() / SAMPLE_RATE
            val n = rng.nextDouble() * 2.0 - 1.0
            lp = lp * 0.72 + n * 0.28
            val tap = sin(2.0 * PI * 240.0 * t) * exp(-t * 185.0) * 0.52
            val paper = lp * exp(-t * 140.0) * 0.32
            val v = (tap + paper) * 0.28
            out[i] = (v.coerceIn(-1.0, 1.0) * 32767.0).toInt().toShort()
        }
        return out
    }
}
