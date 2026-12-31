/// 平台后台唤醒通道：把 [WakePlan] 交给 Android / iOS 的系统调度。
///
/// 原生侧契约（`MethodChannel('gzspace/background')`）：
/// - `apply` 参数 = `WakePlan.toJson()`：
///   - `wakeAtMillis`（可空）：下一次静默刷新的时间；
///   - `wakeNow`：已经过期，回前台立即补跑；
///   - `reminders`：`[{id,title,body,atMillis}]` 预排通知。
/// - `cancelReminders`：清掉本应用预排的提醒（回前台时调用，避免和
///   进程内 `todo-remind` 重复弹）。
/// - `clearWake`：取消已排的唤醒。
///
/// Android：AlarmManager（`setExactAndAllowWhileIdle` / 退化 `setAndAllowWhileIdle`）
/// 负责 `wakeAtMillis`，`NotificationManager` 负责 `reminders`。
/// iOS：`BGAppRefreshTask`（identifier `com.gzspace.refresh`）+ `UNUserNotificationCenter`。
/// 桌面三端不支持，调用直接返回。
library;

import 'dart:io';

import 'package:flutter/services.dart';

import 'wake_plan.dart';

class BackgroundScheduler {
  BackgroundScheduler._();

  static const MethodChannel channel = MethodChannel('gzspace/background');

  static bool get supported => Platform.isAndroid || Platform.isIOS;

  /// 把计划交给系统：下次唤醒 + 预排提醒。
  static Future<void> apply(
    WakePlan plan, {
    String? dbPath,
    String? configPath,
  }) async {
    if (!supported) return;
    try {
      await channel.invokeMethod<void>('apply', {
        ...plan.toJson(),
        'dbPath': ?dbPath,
        'configPath': ?configPath,
      });
    } on PlatformException {
      // 权限/厂商限制都可能失败；失败只是「没有后台唤醒」，不影响前台。
    } on MissingPluginException {
      // 原生侧没接（旧包/开发桌面）：静默降级。
    }
  }

  /// 记住 SQLite 路径：后台 worker 需要打开同一份库（首次启动、还没进过后台时）。
  static Future<void> rememberDbPath(String? dbPath) async {
    if (!supported || dbPath == null || dbPath.isEmpty) return;
    try {
      await channel.invokeMethod<void>('configure', {'dbPath': dbPath});
    } on PlatformException {
      // 忽略。
    } on MissingPluginException {
      // 忽略。
    }
  }

  /// 回前台时调用：系统预排的提醒交给进程内 `todo-remind`，避免重复。
  static Future<void> cancelReminders() async {
    if (!supported) return;
    try {
      await channel.invokeMethod<void>('cancelReminders');
    } on PlatformException {
      // 忽略。
    } on MissingPluginException {
      // 忽略。
    }
  }

  static Future<void> clearWake() async {
    if (!supported) return;
    try {
      await channel.invokeMethod<void>('clearWake');
    } on PlatformException {
      // 忽略。
    } on MissingPluginException {
      // 忽略。
    }
  }
}
