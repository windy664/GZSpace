package com.torin.gzspace

/**
 * 后台无界面执行：直接调 ru41-ffi 的 C ABI（`ru41_engine_run_once`），
 * 不启动 FlutterEngine，也不依赖 HTTP 端口。
 *
 * 库加载顺序：先 `libru41_ffi.so`（jniLibs 提供），再本模块的 JNI 壳
 * （`libru41_headless.so`，内部用 dlopen 取符号，缺库时返回 JSON 错误）。
 */
object Headless {
    @Volatile
    private var loaded = false

    private fun ensureLoaded(): Boolean {
        if (loaded) return true
        return try {
            System.loadLibrary("ru41_ffi")
            System.loadLibrary("ru41_headless")
            loaded = true
            true
        } catch (error: Throwable) {
            false
        }
    }

    external fun ru41RunOnce(
        dbPath: String,
        configPath: String?,
        requestJson: String,
    ): String

    /** 跑一轮引擎，返回 JSON（成功是报告，失败是 `{"error":...}`）。 */
    fun runOnce(
        dbPath: String?,
        configPath: String?,
        timeoutSecs: Long = 120,
    ): String {
        if (dbPath.isNullOrBlank()) {
            return """{"error":{"code":"unavailable","message":"db_path missing"}}"""
        }
        if (!ensureLoaded()) {
            return """{"error":{"code":"unavailable","message":"ru41 ffi not loaded"}}"""
        }
        val request = """{"timeout_secs":$timeoutSecs}"""
        return try {
            ru41RunOnce(dbPath, configPath, request)
        } catch (error: Throwable) {
            val message = (error.message ?: "jni failed").replace("\"", "'")
            """{"error":{"code":"internal","message":"$message"}}"""
        }
    }
}
