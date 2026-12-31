package com.torin.gzspace

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.work.Data
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager

/**
 * 仅调试构建注册（见 `src/debug/AndroidManifest.xml`）：让 adb 能触发一次后台执行。
 *
 * 生产构建里这个 receiver **没有在 manifest 声明**，外部无法调用。
 * 用法：`adb shell am broadcast -n com.torin.gzspace/.DebugWakeReceiver \
 *        --es db /data/user/0/com.torin.gzspace/files/ru41/state.db`
 */
class DebugWakeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val scheduler = BackgroundScheduler.install(context)
        val db = intent.getStringExtra("db") ?: scheduler.dbPath()
        val request = OneTimeWorkRequestBuilder<BackgroundWorker>()
            .setInputData(
                Data.Builder()
                    .putString("db_path", db)
                    .putString("config_path", scheduler.configPath())
                    .putLong("timeout_secs", 60)
                    .build(),
            )
            .setExpedited(androidx.work.OutOfQuotaPolicy.RUN_AS_NON_EXPEDITED_WORK_REQUEST)
            .build()
        WorkManager.getInstance(context).enqueueUniqueWork(
            "gzspace-refresh-debug",
            ExistingWorkPolicy.REPLACE,
            request,
        )
    }
}
