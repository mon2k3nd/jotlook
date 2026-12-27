package com.phd.jotlook

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Build
import java.io.File

/**
 * Zero-dependency native Android ambient sound-bite recorder & player.
 * Encodes 4-5 second ambient audio moments as tiny ~28 KB AAC-LC (.m4a) files
 * stored completely offline inside Jotlook's documents directory, with proper
 * Android AudioFocus handling (ducking background music on playback & pausing
 * background audio cleanly while recording).
 */
object JotlookAudioBridge {
    private var recorder: MediaRecorder? = null
    private var recordingPath: String? = null
    private var player: MediaPlayer? = null
    private var audioManager: AudioManager? = null
    private var focusRequest: AudioFocusRequest? = null

    private fun requestFocus(context: Context, forRecording: Boolean) {
        abandonFocus()
        try {
            val mgr = context.applicationContext
                .getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
            audioManager = mgr
            val gainType = if (forRecording) {
                AudioManager.AUDIOFOCUS_GAIN_TRANSIENT
            } else {
                AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(
                        if (forRecording) AudioAttributes.CONTENT_TYPE_SPEECH
                        else AudioAttributes.CONTENT_TYPE_SONIFICATION
                    )
                    .build()
                val req = AudioFocusRequest.Builder(gainType)
                    .setAudioAttributes(attrs)
                    .setAcceptsDelayedFocusGain(false)
                    .setOnAudioFocusChangeListener { }
                    .build()
                focusRequest = req
                mgr.requestAudioFocus(req)
            } else {
                @Suppress("DEPRECATION")
                mgr.requestAudioFocus(null, AudioManager.STREAM_MUSIC, gainType)
            }
        } catch (_: Exception) {}
    }

    private fun abandonFocus() {
        val mgr = audioManager ?: return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                focusRequest?.let { mgr.abandonAudioFocusRequest(it) }
                focusRequest = null
            } else {
                @Suppress("DEPRECATION")
                mgr.abandonAudioFocus(null)
            }
        } catch (_: Exception) {}
        audioManager = null
    }

    fun startRecording(context: Context, outputPath: String): Boolean {
        stopRecording()
        stopPlayback()
        return try {
            val outFile = File(outputPath)
            outFile.parentFile?.mkdirs()
            if (outFile.exists()) outFile.delete()

            requestFocus(context, forRecording = true)

            val mr = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                MediaRecorder(context)
            } else {
                @Suppress("DEPRECATION")
                MediaRecorder()
            }
            mr.apply {
                setAudioSource(MediaRecorder.AudioSource.MIC)
                setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                setAudioEncodingBitRate(48_000)
                setAudioSamplingRate(44_100)
                setAudioChannels(1)
                setMaxDuration(5_500)
                setOutputFile(outputPath)
                prepare()
                start()
            }
            recorder = mr
            recordingPath = outputPath
            true
        } catch (_: Exception) {
            releaseRecorderQuietly()
            abandonFocus()
            false
        }
    }

    fun stopRecording(): String? {
        val path = recordingPath
        val mr = recorder ?: return null
        recorder = null
        recordingPath = null
        return try {
            mr.stop()
            mr.release()
            abandonFocus()
            if (path != null) {
                val f = File(path)
                if (f.exists() && f.length() > 256) path else null
            } else {
                null
            }
        } catch (_: Exception) {
            try {
                mr.release()
            } catch (_: Exception) {
            }
            abandonFocus()
            if (path != null) {
                try {
                    File(path).delete()
                } catch (_: Exception) {
                }
            }
            null
        }
    }

    fun getAmplitudeNormalized(): Double {
        val mr = recorder ?: return 0.0
        return try {
            val amp = mr.maxAmplitude.toDouble()
            (amp / 18_000.0).coerceIn(0.0, 1.0)
        } catch (_: Exception) {
            0.0
        }
    }

    fun playFile(context: Context, filePath: String, onComplete: () -> Unit): Boolean {
        stopPlayback()
        val file = File(filePath)
        if (!file.exists() || file.length() < 128) return false
        return try {
            requestFocus(context, forRecording = false)
            val mp = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                setDataSource(file.absolutePath)
                setOnCompletionListener {
                    stopPlayback()
                    onComplete()
                }
                setOnErrorListener { _, _, _ ->
                    stopPlayback()
                    onComplete()
                    true
                }
                prepare()
                start()
            }
            player = mp
            true
        } catch (_: Exception) {
            stopPlayback()
            false
        }
    }

    fun stopPlayback() {
        val mp = player
        player = null
        if (mp != null) {
            try {
                if (mp.isPlaying) mp.stop()
            } catch (_: Exception) {
            }
            try {
                mp.release()
            } catch (_: Exception) {
            }
        }
        if (recorder == null) {
            abandonFocus()
        }
    }

    private fun releaseRecorderQuietly() {
        val mr = recorder
        recorder = null
        recordingPath = null
        try {
            mr?.release()
        } catch (_: Exception) {
        }
    }
}
