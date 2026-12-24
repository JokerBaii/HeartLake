package com.heartlake.heart_lake

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.media.MediaMetadataRetriever
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.net.Uri
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

internal class VoiceChannel(private val activity: Activity, messenger: BinaryMessenger) {
    companion object { const val REQUEST_MIC = 7541 }

    private val channel = MethodChannel(messenger, "heartlake/voice")
    private var permission: MethodChannel.Result? = null
    private var player: MediaPlayer? = null
    private var playback: MethodChannel.Result? = null
    // 所有录音器和文件操作都在同一队列上，取消与停止不能同时操作一个录音器。
    private val worker = Executors.newSingleThreadExecutor()
    private var recorder: MediaRecorder? = null
    private val file = File(activity.cacheDir, "heartlake-voice.m4a")

    init {
        worker.execute { discard() }
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    stopPlaying()
                    when {
                        permission != null -> result.error("BUSY", "正在申请麦克风权限", null)
                        activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
                            PackageManager.PERMISSION_GRANTED -> record(result)
                        else -> {
                            permission = result
                            activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQUEST_MIC)
                        }
                    }
                }
                "finish" -> worker.execute { finish(result) }
                "cancel" -> { cancel(); result.success(null) }
                "play" -> play(call.arguments as String, result)
                "stop" -> { stopPlaying(); result.success(null) }
                else -> result.notImplemented()
            }
        }
    }

    private fun replySuccess(result: MethodChannel.Result, value: Any? = null) {
        activity.runOnUiThread { result.success(value) }
    }

    private fun replyError(result: MethodChannel.Result, code: String, message: String) {
        activity.runOnUiThread { result.error(code, message, null) }
    }

    fun onPermission(granted: Boolean) {
        val result = permission ?: return
        permission = null
        if (granted) record(result)
        else replyError(result, "PERMISSION", "请在系统设置中允许心湖使用麦克风")
    }

    @Suppress("DEPRECATION")
    private fun record(result: MethodChannel.Result) {
        worker.execute {
            try {
                discard()
                val mic = MediaRecorder()
                recorder = mic
                mic.setAudioSource(MediaRecorder.AudioSource.MIC)
                mic.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                mic.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                mic.setAudioChannels(1)
                mic.setAudioSamplingRate(44100)
                mic.setAudioEncodingBitRate(64000)
                mic.setMaxDuration(62000)
                mic.setOutputFile(file.absolutePath)
                mic.prepare()
                mic.start()
                replySuccess(result)
            } catch (e: Exception) {
                Log.w("HeartLakeVoice", "Recorder failed to start", e)
                discard()
                replyError(result, "RECORD", "无法开始录音，请检查麦克风是否被占用")
            }
        }
    }

    private fun finish(result: MethodChannel.Result) {
        try {
            val mic = checkNotNull(recorder)
            mic.stop()
            mic.release()
            recorder = null
            val info = MediaMetadataRetriever()
            val duration = try {
                info.setDataSource(file.absolutePath)
                info.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toIntOrNull() ?: 0
            } finally {
                info.release()
            }
            if (duration < 500) replyError(result, "SHORT", "录音太短，请再试一次")
            else replySuccess(result, mapOf("bytes" to file.readBytes(), "durationMs" to duration))
        } catch (e: Exception) {
            Log.w("HeartLakeVoice", "No usable recording", e)
            replyError(result, "RECORD", "录音无效或时间太短，请重新录制")
        } finally {
            discard()
        }
    }

    private fun discard() {
        recorder?.release()
        recorder = null
        if (file.exists() && !file.delete()) Log.w("HeartLakeVoice", "Could not remove recording")
    }

    private fun play(url: String, result: MethodChannel.Result) {
        stopPlaying()
        playback = result
        try {
            require(Uri.parse(url).scheme == "https")
            val next = MediaPlayer()
            player = next
            next.setOnPreparedListener { if (it === player) it.start() }
            next.setOnCompletionListener { if (it === player) stopPlaying() }
            next.setOnErrorListener { failed, _, _ ->
                if (failed === player) stopPlaying(true)
                true
            }
            next.setDataSource(url)
            next.prepareAsync()
        } catch (e: Exception) {
            Log.w("HeartLakeVoice", "Cannot play recording", e)
            stopPlaying(true)
        }
    }

    private fun stopPlaying(failed: Boolean = false) {
        val old = player
        player = null
        old?.release()
        val cb = playback
        playback = null
        if (cb != null) {
            if (failed) replyError(cb, "PLAY", "无法播放语音，请检查网络")
            else replySuccess(cb)
        }
    }

    fun cancel() {
        val pending = permission
        permission = null
        if (pending != null) replyError(pending, "CANCELLED", "录音已取消")
        stopPlaying()
        worker.execute { discard() }
    }

    fun close() {
        channel.setMethodCallHandler(null)
        cancel()
        worker.shutdown()
    }
}
