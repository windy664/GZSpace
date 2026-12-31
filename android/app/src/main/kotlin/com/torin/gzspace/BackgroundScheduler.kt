package com.torin.gzspace

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import androidx.core.app.NotificationCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * 平台后台唤醒（Android）：AlarmManager 负责下一次刷新，NotificationManager 负责预排提醒。
 *
 * 与 Dart 侧 `BackgroundScheduler` 的契约见 lib/platform/background.dart：
 * - apply: {wakeAtMillis?, wakeNow, reminders: [{id,title,body,atMillis}]}
 * - cancelReminders
 * - clearWake
 *
 * 说明：真正的静默抓取需要 headless FlutterEngine（FlutterEngineGroup + 回调入口），
 * 这里先做系统级唤醒 + 预排通知；闹钟触发时若进程不在，会发一条「该刷新了」的通知，
 * 点开即回到前台执行 refreshAll（本机模式下 engine 会把过期 job 补跑一轮）。
 */
class BackgroundScheduler private constructor(private val context: Context) {
    private val prefs: SharedPreferences =
        context.getSharedPreferences("gzspace_background", Context.MODE_PRIVATE)
    private val alarm = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "apply" -> {
                    val wakeAt = (call.argument<Number>("wakeAtMillis"))?.toLong()
                    val reminders = call.argument<List<Map<String, Any?>>>("reminders") ?: emptyList()
                    val dbPath = call.argument<String>("dbPath")
                    val configPath = call.argument<String>("configPath")
                    prefs.edit()
                        .putString(KEY_DB_PATH, dbPath)
                        .putString(KEY_CONFIG_PATH, configPath)
                        .apply()
                    scheduleWake(wakeAt)
                    scheduleReminders(reminders)
                    result.success(null)
                }
                "configure" -> {
                    val dbPath = call.argument<String>("dbPath")
                    prefs.edit().putString(KEY_DB_PATH, dbPath).apply()
                    result.success(null)
                }
                "cancelReminders" -> {
                    cancelReminders()
                    result.success(null)
                }
                "clearWake" -> {
                    cancelWake()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            result.error("background_failed", error.message, null)
        }
    }

    fun dbPath(): String? = prefs.getString(KEY_DB_PATH, null)

    fun configPath(): String? = prefs.getString(KEY_CONFIG_PATH, null)

    /** 后台 worker 跑完一轮后，按报告的 `next_due_in_secs` 排下一次。 */
    fun scheduleNext(dueInSecs: Long?) {
        val at = dueInSecs?.let { System.currentTimeMillis() + it.coerceAtLeast(0) * 1000 }
        scheduleWake(at)
    }

    fun scheduleWake(atMillis: Long?) {
        cancelWake()
        if (atMillis == null) return
        ensureChannel(WAKE_CHANNEL, "后台刷新")
        val intent = Intent(context, WakeReceiver::class.java)
        val pending = PendingIntent.getBroadcast(
            context,
            WAKE_REQUEST,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val at = maxOf(atMillis, System.currentTimeMillis() + 5_000)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !alarm.canScheduleExactAlarms()) {
            // 没有精确闹钟权限：退化为非精确（系统会合并到维护窗口）。
            alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
        } else {
            alarm.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
        }
        prefs.edit().putLong(KEY_WAKE_AT, at).apply()
    }

    private fun cancelWake() {
        val intent = Intent(context, WakeReceiver::class.java)
        val pending = PendingIntent.getBroadcast(
            context,
            WAKE_REQUEST,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        alarm.cancel(pending)
        prefs.edit().remove(KEY_WAKE_AT).apply()
    }

    private fun scheduleReminders(reminders: List<Map<String, Any?>>) {
        cancelReminders()
        ensureChannel(REMINDER_CHANNEL, "任务与提醒")
        val ids = mutableSetOf<String>()
        for (item in reminders) {
            val id = (item["id"] as? Number)?.toInt() ?: continue
            val title = item["title"] as? String ?: "待办提醒"
            val body = item["body"] as? String ?: ""
            val atMillis = (item["atMillis"] as? Number)?.toLong() ?: continue
            if (atMillis <= System.currentTimeMillis()) continue
            val intent = Intent(context, ReminderReceiver::class.java).apply {
                putExtra("id", id)
                putExtra("title", title)
                putExtra("body", body)
            }
            val pending = PendingIntent.getBroadcast(
                context,
                id,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !alarm.canScheduleExactAlarms()) {
                alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, pending)
            } else {
                alarm.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, pending)
            }
            ids.add(id.toString())
        }
        prefs.edit().putStringSet(KEY_REMINDER_IDS, ids).apply()
    }

    private fun cancelReminders() {
        val ids = prefs.getStringSet(KEY_REMINDER_IDS, emptySet()) ?: emptySet()
        for (raw in ids) {
            val id = raw.toIntOrNull() ?: continue
            val intent = Intent(context, ReminderReceiver::class.java)
            val pending = PendingIntent.getBroadcast(
                context,
                id,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            alarm.cancel(pending)
            notificationManager().cancel(id)
        }
        prefs.edit().remove(KEY_REMINDER_IDS).apply()
    }

    private fun ensureChannel(id: String, name: String) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = notificationManager()
        if (manager.getNotificationChannel(id) != null) return
        val channel = NotificationChannel(id, name, NotificationManager.IMPORTANCE_HIGH)
        manager.createNotificationChannel(channel)
    }

    private fun notificationManager(): NotificationManager =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    /** 闹钟/通知点击都会回到同一个 Activity。 */
    fun openAppIntent(): PendingIntent {
        val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
        return PendingIntent.getActivity(
            context,
            WAKE_REQUEST,
            launch,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun notify(title: String, body: String, id: Int, channelId: String) {
        ensureChannel(channelId, channelId)
        val notification = NotificationCompat.Builder(context, channelId)
            .setSmallIcon(android.R.drawable.ic_popup_reminder)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setContentIntent(openAppIntent())
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .build()
        notificationManager().notify(id, notification)
    }

    companion object {
        private const val WAKE_CHANNEL = "background"
        private const val REMINDER_CHANNEL = "tasks"
        private const val WAKE_REQUEST = 7_001
        private const val KEY_WAKE_AT = "wake_at"
        private const val KEY_REMINDER_IDS = "reminder_ids"
        private const val KEY_DB_PATH = "db_path"
        private const val KEY_CONFIG_PATH = "config_path"

        fun install(context: Context): BackgroundScheduler = BackgroundScheduler(context.applicationContext)
    }
}
