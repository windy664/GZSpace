package com.torin.gzspace

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import org.json.JSONObject

/**
 * 后台一轮：起 JNI → ru41 `engine.run_once`（抓取 + 到点提醒）→ 按报告排下一次。
 *
 * WorkManager 负责给执行窗口（前台服务/延迟队列由系统定），这里只做一件事：
 * 把「该跑的那一轮」跑完并把下一次唤醒排好。失败重试由 WorkManager 的退避策略管。
 */
class BackgroundWorker(
    context: Context,
    params: WorkerParameters,
) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        val scheduler = BackgroundScheduler.install(applicationContext)
        val db = inputData.getString("db_path") ?: scheduler.dbPath()
        val config = inputData.getString("config_path") ?: scheduler.configPath()
        val timeout = inputData.getLong("timeout_secs", 120)

        val output = Headless.runOnce(db, config, timeout)
        val json = runCatching { JSONObject(output) }.getOrNull()
        if (json == null || json.has("error")) {
            val message =
                json?.optJSONObject("error")?.optString("message") ?: output.take(200)
            scheduler.notify(
                title = "后台刷新失败",
                body = message,
                id = 7_002,
                channelId = "background",
            )
            // 下一轮交给 WorkManager 退避；同时保留前台的调度计划。
            return Result.retry()
        }

        val next = if (json.isNull("next_due_in_secs")) null else json.optLong("next_due_in_secs")
        scheduler.scheduleNext(if (next != null && next >= 0) next else null)
        val ran = json.optJSONArray("jobs")?.length() ?: 0
        if (!json.optBoolean("all_ok", true)) {
            scheduler.notify(
                title = "后台任务有失败",
                body = "$ran 个任务里有失败，点开查看",
                id = 7_003,
                channelId = "background",
            )
        }
        return Result.success()
    }
}
