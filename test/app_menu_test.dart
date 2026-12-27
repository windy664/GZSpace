import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/ui/app_menu.dart';

void main() {
  testWidgets('菜单宽度按内容收缩（短菜单不留大片空白）', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAppMenu(context, const Offset(100, 100), [
                AppMenuEntry(label: '复制', icon: Icons.copy_outlined),
                AppMenuEntry(label: '撤回', icon: Icons.undo),
              ]),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    final size = tester.getSize(find.byKey(const ValueKey('app-menu')));
    expect(size.width, lessThan(120));
    expect(size.width, greaterThan(80));
  });

  testWidgets('长菜单不会超过上限', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAppMenu(context, const Offset(100, 100), [
                const AppMenuEntry(
                  label: '这是一个特别特别长的菜单项名称用来测试宽度上限',
                  icon: Icons.settings,
                  shortcut: 'Ctrl+Shift+SomethingVeryLong',
                ),
              ]),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    final size = tester.getSize(find.byKey(const ValueKey('app-menu')));
    expect(size.width, lessThanOrEqualTo(300));
  });

  testWidgets('条目很多时菜单限高并可滚动', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAppMenu(context, const Offset(100, 100), [
                for (var i = 0; i < 140; i++) AppMenuEntry(label: 'model-$i'),
              ]),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    final size = tester.getSize(find.byKey(const ValueKey('app-menu')));
    expect(size.height, lessThanOrEqualTo(800 * 0.7 + 4));
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    final before = tester.getTopLeft(find.text('model-0')).dy;
    await tester.drag(find.text('model-0'), const Offset(0, -300));
    await tester.pumpAndSettle();
    final after = tester.getTopLeft(find.text('model-0')).dy;
    expect(after, lessThan(before - 100));
  });
}
