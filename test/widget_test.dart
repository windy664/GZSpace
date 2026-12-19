import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/ui/connect_page.dart';

void main() {
  testWidgets('连接页校验空输入与过短 token', (tester) async {
    final controller = AppController();
    await tester.pumpWidget(
      MaterialApp(home: ConnectPage(controller: controller)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, '连接'));
    await tester.pumpAndSettle();

    expect(find.text('必填'), findsNWidgets(2));

    await tester.enterText(
      find.widgetWithText(TextFormField, '服务器地址'),
      'http://127.0.0.1:4141',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'API token'),
      'short',
    );
    await tester.tap(find.widgetWithText(FilledButton, '连接'));
    await tester.pumpAndSettle();

    expect(find.text('token 至少 24 字节'), findsOneWidget);
    controller.dispose();
  });
}
