import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/ui/window_controls.dart';

void main() {
  testWidgets('Linux 桌面窗口按钮提供最小化/最大化/关闭', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: WindowControls())),
    );
    await tester.pump();

    expect(find.byIcon(Icons.remove), findsOneWidget);
    expect(find.byIcon(Icons.crop_square), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(find.byTooltip('最小化'), findsOneWidget);
    expect(find.byTooltip('最大化'), findsOneWidget);
    expect(find.byTooltip('关闭'), findsOneWidget);
  });
}
