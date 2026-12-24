package com.heartlake.heart_lake

import android.Manifest
import android.app.Application
import android.app.KeyguardManager
import android.os.PowerManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.pravera.flutter_foreground_task.FlutterForegroundTaskLifecycleListener
import com.pravera.flutter_foreground_task.FlutterForegroundTaskPlugin
import com.pravera.flutter_foreground_task.FlutterForegroundTaskStarter
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

// 独立的后台 Flutter 引擎在 Activity 被移除后仍能投递通知。
class HeartLakeApplication : Application(), FlutterForegroundTaskLifecycleListener {
    override fun onCreate() {
        super.onCreate()
        FlutterForegroundTaskPlugin.addTaskLifecycleListener(this)
    }

    override fun onEngineCreate(flutterEngine: FlutterEngine?) {
        flutterEngine?.let { MessageAlerts(this, it.dartExecutor.binaryMessenger) }
    }

    override fun onTaskStart(starter: FlutterForegroundTaskStarter) {}
    override fun onTaskRepeatEvent() {}
    override fun onTaskDestroy() {}
    override fun onEngineWillDestroy() {}
}

class MessageAlerts(private val context: Context, messenger: BinaryMessenger) {
    companion object {
        private const val CHANNEL = "heartlake_messages"
        private const val NOTICE = 8123
        private const val TEST_NOTICE = 8125
        var activityResumed = false
        // 两个引擎的 MethodChannel 都由主线程调度。
        private val recent = linkedSetOf<String>()
    }

    private val manager = NotificationManagerCompat.from(context)

    init {
        MethodChannel(messenger, "heartlake/notifications").setMethodCallHandler { call, result ->
            try {
                if (Build.VERSION.SDK_INT >= 26) {
                    manager.createNotificationChannel(
                        NotificationChannel(CHANNEL, "消息横幅", NotificationManager.IMPORTANCE_HIGH)
                    )
                }
                when (call.method) {
                    "status" -> {
                        val importance = if (Build.VERSION.SDK_INT >= 26) {
                            manager.getNotificationChannel(CHANNEL)?.importance
                        } else null
                        return@setMethodCallHandler result.success(mapOf(
                            "brand" to Build.BRAND,
                            "allowed" to (manager.areNotificationsEnabled() &&
                                importance != NotificationManager.IMPORTANCE_NONE),
                            "banner" to (importance == null || importance >= NotificationManager.IMPORTANCE_HIGH)
                        ))
                    }
                    "appSettings" -> appSettings()
                    "settings" -> settings(CHANNEL)
                    "connectionSettings" -> settings("heartlake_connection")
                    "show" -> return@setMethodCallHandler result.success(show(call.arguments as? String))
                    "test" -> return@setMethodCallHandler result.success(show("test", test = true))
                    "clear" -> {
                        recent.clear()
                        manager.cancel(NOTICE)
                        manager.cancel(TEST_NOTICE)
                    }
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            } catch (e: RuntimeException) {
                result.error("notifications", e.message, null)
            }
        }
    }

    private fun appSettings() {
        val details = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.parse("package:${context.packageName}"))
        context.startActivity(details.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    private fun settings(channel: String) {
        val intent = if (Build.VERSION.SDK_INT >= 26 && manager.areNotificationsEnabled() &&
            manager.getNotificationChannel(channel) != null) {
            Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                .putExtra(Settings.EXTRA_CHANNEL_ID, channel)
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${context.packageName}"))
        }
        try {
            context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (_: android.content.ActivityNotFoundException) {
            appSettings()
        }
    }

    private fun show(id: String?, test: Boolean = false): Boolean {
        if (id.isNullOrBlank()) return false
        if (!test) {
            if (id in recent) return true
            // 进程优先级无法区分后台服务和可见页面，按实际界面及锁屏状态决定。
            val screen = context.getSystemService(PowerManager::class.java)
            val lock = context.getSystemService(KeyguardManager::class.java)
            if (activityResumed && screen.isInteractive && !lock.isKeyguardLocked) {
                remember(id)
                return true
            }
        }
        if (!manager.areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT >= 26 &&
            manager.getNotificationChannel(CHANNEL)?.importance == NotificationManager.IMPORTANCE_NONE) return false
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return false
        val open = PendingIntent.getActivity(context, 0,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val notice = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_message_lake)
            .setContentTitle(if (test) "心湖 · 测试通知" else "心湖")
            .setContentText(if (test) "能看到这条通知，说明消息横幅渠道可用" else "你有新消息，点击打开心湖")
            .setCategory(NotificationCompat.CATEGORY_MESSAGE)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setContentIntent(open).setAutoCancel(true).build()
        manager.notify(if (test) TEST_NOTICE else NOTICE, notice)
        if (!test) remember(id)
        return true
    }

    private fun remember(id: String) {
        recent.add(id)
        if (recent.size > 128) recent.remove(recent.first())
    }
}
