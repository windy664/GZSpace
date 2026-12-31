package com.torin.gzspace

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.work.Data
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.OutOfQuotaPolicy
import androidx.work.WorkManager

/**
 * 到点唤醒：交给 WorkManager 跑一轮真正的后台任务（JNI → ru41 engine.run_once）。
 *
 * 不在 receiver 里直接跑——receiver 只有约 10 秒，抓取/转写都会超。
 * WorkManager 给执行窗口并负责失败重试；同一时间只保留一个刷新任务。
 */
class WakeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val scheduler = BackgroundScheduler.install(context)
        val request = OneTimeWorkRequestBuilder<BackgroundWorker>()
            .setInputData(
                Data.Builder()
                    .putString("db_path", scheduler.dbPath())
                    .putString("config_path", scheduler.configPath())
                    .putLong("timeout_secs", 120)
                    .build(),
            )
            .setExpedited(OutOfQuotaPolicy.RUN_AS_NON_EXPEDITED_WORK_REQUEST)
            .build()
        WorkManager.getInstance(context).enqueueUniqueWork(
            "gzspace-refresh",
            ExistingWorkPolicy.REPLACE,
            request,
        )
    }
}
