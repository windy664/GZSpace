/// 桌面托盘：窗口关掉不退出，留在托盘；菜单可显示窗口 / 退出。
///
/// 只在 Windows / macOS / Linux 生效，失败时静默降级（没有托盘就当普通窗口）。
/// Linux 需要 `libayatana-appindicator3`；用 rootBundle 把图标写进临时文件，
/// 因为 tray_manager 在 Linux 上要的是**文件路径**而不是 asset key。
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tray_manager/legacy.dart';
import 'package:window_manager/window_manager.dart';

class AppTray with TrayListener, WindowListener {
  AppTray._();

  static final AppTray instance = AppTray._();

  bool _ready = false;
  Future<void> Function()? _show;
  Future<void> Function()? _quit;

  bool get ready => _ready;

  bool get supported =>
      Platform.isLinux || Platform.isWindows || Platform.isMacOS;

  Future<void> init({
    required Future<void> Function() onShow,
    required Future<void> Function() onQuit,
  }) async {
    if (!supported) return;
    _show = onShow;
    _quit = onQuit;
    try {
      final icon = await _writeIcon();
      await trayManager.setIcon(icon);
      await trayManager.setToolTip('GZSpace');
      await trayManager.setContextMenu(
        Menu(
          items: [
            MenuItem(key: 'show', label: '显示 GZSpace'),
            MenuItem.separator(),
            MenuItem(key: 'quit', label: '退出'),
          ],
        ),
      );
      trayManager.addListener(this);
      windowManager.addListener(this);
      // 关窗口 = 收进托盘；真正退出走托盘菜单。
      await windowManager.setPreventClose(true);
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  Future<String> _writeIcon() async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/gzspace_tray.png');
    if (!file.existsSync()) {
      final data = await rootBundle.load('assets/tray_icon.png');
      await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
    }
    return file.path;
  }

  @override
  void onTrayIconMouseDown() {
    _show?.call();
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'show':
        _show?.call();
      case 'quit':
        _quit?.call();
    }
  }

  @override
  void onWindowClose() async {
    // 只有托盘可用时才「关到托盘」，否则关窗口就退出（保持旧行为）。
    if (_ready) {
      await windowManager.hide();
    }
  }

  Future<void> dispose() async {
    if (!_ready) return;
    trayManager.removeListener(this);
    windowManager.removeListener(this);
    await trayManager.destroy();
    _ready = false;
  }
}
