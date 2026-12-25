import 'package:material_ui/material_ui.dart';

import 'package:gzspace/platform/web_page.dart';

/// WebView 冒烟入口：`flutter run -t tool/webview_smoke.dart`（不参与产品包）。
void main() => runApp(
  MaterialApp(
    home: WebPage(
      uri: Uri.parse('https://ehall.gzus.edu.cn/'),
      title: 'ehall 冒烟',
    ),
  ),
);
