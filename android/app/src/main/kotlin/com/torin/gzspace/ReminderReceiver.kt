package com.torin.gzspace

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** 预排的待办提醒：AlarmManager 到点 → 发系统通知（点开回前台）。 */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra("id", 0)
        val title = intent.getStringExtra("title") ?: "待办提醒"
        val body = intent.getStringExtra("body") ?: ""
        BackgroundScheduler.install(context).notify(
            title = title,
            body = body,
            id = id,
            channelId = "tasks",
        )
    }
}
