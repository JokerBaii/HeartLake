package com.heartlake.heart_lake

import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var voice: VoiceChannel? = null

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code == VoiceChannel.REQUEST_MIC) {
            voice?.onPermission(results.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        }
    }

    override fun onResume() {
        super.onResume()
        MessageAlerts.activityResumed = true
    }

    override fun onPause() {
        MessageAlerts.activityResumed = false
        super.onPause()
    }

    override fun onStop() {
        voice?.cancel()
        super.onStop()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        voice?.close()
        voice = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    @Suppress("DEPRECATION")
    private fun buildNumber(info: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()

    @Suppress("DEPRECATION")
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        voice = VoiceChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        MessageAlerts(this, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "heartlake/media")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "playVideo" -> {
                        try {
                            val url = call.argument<String>("url")?.trim().orEmpty()
                            val title = call.argument<String>("title")?.trim().orEmpty()
                            if (url.isEmpty()) {
                                result.error("INVALID_URL", "视频地址无效", null)
                            } else {
                                val intent = Intent(this, VideoPlayerActivity::class.java).apply {
                                    putExtra(VideoPlayerActivity.EXTRA_URL, url)
                                    putExtra(VideoPlayerActivity.EXTRA_TITLE, title)
                                }
                                startActivity(intent)
                                result.success(true)
                            }
                        } catch (e: Exception) {
                            result.error("VIDEO_ERROR", "暂时无法播放该视频", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "heartlake/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getHardwareId" -> {
                        try {
                            val androidId = Settings.Secure.getString(
                                contentResolver,
                                Settings.Secure.ANDROID_ID
                            )
                            result.success(androidId ?: "")
                        } catch (e: Exception) {
                            result.success("")
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "heartlake/updates")
            .setMethodCallHandler { call, result ->
                try {
                    val installed = packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNATURES)
                    val apk = File(cacheDir, "updates/heartlake.apk")
                    when (call.method) {
                        "info" -> result.success(mapOf(
                            "version" to installed.versionName,
                            "build" to buildNumber(installed),
                            "path" to apk.absolutePath
                        ))
                        "install", "resumeInstall" -> {
                            val archive = requireNotNull(packageManager.getPackageArchiveInfo(apk.path, PackageManager.GET_SIGNATURES))
                            val signatures = requireNotNull(installed.signatures)
                            require(signatures.isNotEmpty() &&
                                signatures.toSet() == archive.signatures?.toSet() &&
                                archive.packageName == packageName &&
                                buildNumber(archive) == (call.arguments as Number).toLong() &&
                                buildNumber(archive) > buildNumber(installed))
                            if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                                if (call.method == "install") startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.parse("package:$packageName")))
                                result.success(false)
                            } else {
                                val uri = FileProvider.getUriForFile(this, "$packageName.updates", apk)
                                startActivity(Intent(Intent.ACTION_VIEW)
                                    .setDataAndType(uri, "application/vnd.android.package-archive")
                                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                                result.success(true)
                            }
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("UPDATE", "无法读取版本或打开安装包", null)
                }
            }
    }
}
