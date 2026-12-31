package com.torin.gzspace

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val scheduler = BackgroundScheduler.install(applicationContext)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "gzspace/background",
        ).setMethodCallHandler(scheduler::handle)
    }
}
