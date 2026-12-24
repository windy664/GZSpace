import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/ui/knowledge/knowledge_page.dart';

void main() {
  testWidgets('默认渲染 Markdown，点击段落才进入源码编辑', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: KnowledgePage()));
    await tester.pump(const Duration(milliseconds: 300));

    // 目录树
    expect(find.text('知识库'), findsOneWidget);
    expect(find.text('01-Courses-课程'), findsOneWidget);

    // 默认渲染：标题没有 #，正文正常显示
    expect(find.textContaining('随手记'), findsWidgets);
    expect(find.textContaining('# 随手记'), findsNothing);
    expect(find.textContaining('周五前交实验报告'), findsOneWidget);

    // 点段落 → 出现源码编辑框（带原文的 - 列表）
    await tester.tap(find.textContaining('周五前交实验报告'));
    await tester.pump(const Duration(milliseconds: 300));
    final editor = tester.widget<TextField>(find.byType(TextField).last);
    expect(editor.controller!.text, contains('- 周五前交实验报告'));

    // 工具栏加粗
    final controller = editor.controller!;
    controller.text = 'abc';
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 3);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byIcon(Icons.format_bold));
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.text, '**abc**');
  });

  testWidgets('行内粗体被渲染成文字而不是星号', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: KnowledgePage()));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('提示注入.md'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('定义'), findsWidgets);
    expect(find.textContaining('**定义**'), findsNothing);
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
