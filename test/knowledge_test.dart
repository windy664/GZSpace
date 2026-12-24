import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/ui/knowledge/knowledge_page.dart';

void main() {
  testWidgets('知识库：目录树、切换笔记、加粗工具栏', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: KnowledgePage()));
    await tester.pump(const Duration(milliseconds: 200));

    // 目录树
    expect(find.text('知识库'), findsOneWidget);
    expect(find.text('01-Courses-课程'), findsOneWidget);
    expect(find.text('操作系统.md'), findsOneWidget);

    // 默认选中第一篇（随手记）
    expect(find.textContaining('周五前交实验报告'), findsOneWidget);

    // 切换到编译原理
    await tester.tap(find.text('编译原理.md'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('词法分析'), findsOneWidget);

    // 选中文字 → 工具栏加粗
    final editor = tester.widget<TextField>(find.byType(TextField).last);
    final controller = editor.controller!;
    controller.text = 'abc';
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 3);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byIcon(Icons.format_bold));
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.text, '**abc**');
  });

  testWidgets('目录树右键菜单包含 Obsidian 常用项', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: KnowledgePage()));
    await tester.pump(const Duration(milliseconds: 200));

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('操作系统.md')),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    expect(find.text('新建笔记'), findsOneWidget);
    expect(find.text('新建文件夹'), findsOneWidget);
    expect(find.text('复制路径'), findsOneWidget);
  });
}
