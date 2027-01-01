/// tray_manager 的最小空实现：只覆盖 `lib/platform/tray.dart` 用到的 API。
///
/// OHOS 构建时用 `dependency_overrides` 指到这里，避免把
/// tray_manager → cnativeapi 的 Linux native-assets 钩子带进鸿蒙流水线。
library;

class MenuItem {
  MenuItem({this.key, String? label, this.sublabel, this.toolTip})
    : label = label,
      type = 'normal';

  MenuItem.separator()
    : key = null,
      label = null,
      sublabel = null,
      toolTip = null,
      type = 'separator';

  final String? key;
  String? label;
  String? sublabel;
  String? toolTip;
  String type;
}

class Menu {
  Menu({this.items = const []});
  final List<MenuItem> items;
}

mixin TrayListener {
  void onTrayIconMouseDown() {}
  void onTrayIconRightMouseDown() {}
  void onTrayMenuItemClick(MenuItem menuItem) {}
}

class TrayManager {
  Future<void> setIcon(String iconPath, {bool isTemplate = false}) async {}
  Future<void> setToolTip(String toolTip) async {}
  Future<void> setContextMenu(Menu menu) async {}
  Future<void> popUpContextMenu() async {}
  Future<void> destroy() async {}
  void addListener(TrayListener listener) {}
  void removeListener(TrayListener listener) {}
}

final trayManager = TrayManager();
