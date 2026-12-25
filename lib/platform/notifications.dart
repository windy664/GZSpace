import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// 本地通知：五端统一入口。
///
/// - Android：通知渠道 `tasks`
/// - iOS / macOS：Darwin 通知（首次使用时申请权限）
/// - Windows：Toast（AppUserModelID + 固定 GUID）
/// - Linux：D-Bus 通知（需要 org.freedesktop.Notifications）
///
/// 任何一步失败都只是「没有通知」，不影响业务。
class Notifications {
  Notifications._();

  static final Notifications instance = Notifications._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  int _nextId = 1;

  Future<void> init() async {
    if (_ready) return;
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
        macOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
        linux: LinuxInitializationSettings(defaultActionName: '打开 GZSpace'),
        windows: WindowsInitializationSettings(
          appName: 'GZSpace',
          appUserModelId: 'Torin.GZSpace.Client',
          guid: 'b6ac1f2e-6b0a-4a63-9a3e-2f2f3f4c5d6e',
        ),
      );
      final ok = await _plugin.initialize(settings: settings);
      _ready = ok ?? true;
    } catch (_) {
      _ready = false;
    }
  }

  /// 首次发通知前请求权限（Android 13+ / iOS / macOS）。
  Future<void> requestPermission() async {
    try {
      if (Platform.isAndroid) {
        await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      } else if (Platform.isIOS) {
        await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, badge: true, sound: true);
      } else if (Platform.isMacOS) {
        await _plugin
            .resolvePlatformSpecificImplementation<
              MacOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, badge: true, sound: true);
      }
    } catch (_) {
      // 权限被拒也不报错。
    }
  }

  Future<void> show({required String title, String? body}) async {
    await init();
    if (!_ready) return;
    try {
      await _plugin.show(
        id: _nextId++,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'tasks',
            '任务与提醒',
            channelDescription: '任务完成、审批与日程提醒',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
          macOS: DarwinNotificationDetails(),
          linux: LinuxNotificationDetails(),
        ),
      );
    } catch (_) {
      // 失败保持静默。
    }
  }
}
