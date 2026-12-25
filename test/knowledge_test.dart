import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:live_markdown_editor/live_markdown_editor.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/ui/knowledge/knowledge_page.dart';

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(home: KnowledgePage()));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('默认是连续的实时预览，不再按块编辑', (tester) async {
    await _pump(tester);

    // 目录树
    expect(find.text('知识库'), findsOneWidget);
    expect(find.text('01-Courses-课程'), findsOneWidget);

    // 单一连续编辑器 + 三种模式
    expect(find.byType(LiveMarkdownEditor), findsOneWidget);
    expect(find.text('实时'), findsOneWidget);
    expect(find.text('源码'), findsOneWidget);
    expect(find.text('阅读'), findsOneWidget);

    // 整篇源码在同一个 controller 里（不是按块拼的）
    final editor = tester.widget<LiveMarkdownEditor>(
      find.byType(LiveMarkdownEditor),
    );
    expect(editor.controller.text, contains('# 随手记'));
    expect(editor.controller.text, contains('- 周五前交实验报告'));
    expect(editor.controller.mode, MarkdownEditorMode.live);
  });

  testWidgets('切换笔记会换整篇内容；源码/阅读模式可切', (tester) async {
    await _pump(tester);

    await tester.tap(find.text('操作系统.md'));
    await tester.pump(const Duration(milliseconds: 300));
    var editor = tester.widget<LiveMarkdownEditor>(
      find.byType(LiveMarkdownEditor),
    );
    expect(editor.controller.text, contains('## 进程调度'));

    await tester.tap(find.text('源码'));
    await tester.pump(const Duration(milliseconds: 100));
    editor = tester.widget<LiveMarkdownEditor>(find.byType(LiveMarkdownEditor));
    expect(editor.controller.mode, MarkdownEditorMode.raw);

    await tester.tap(find.text('阅读'));
    await tester.pump(const Duration(milliseconds: 100));
    editor = tester.widget<LiveMarkdownEditor>(find.byType(LiveMarkdownEditor));
    expect(editor.controller.mode, MarkdownEditorMode.read);
  });

  testWidgets('工具栏加粗作用于选区，仍是一篇连续文本', (tester) async {
    await _pump(tester);

    final editor = tester.widget<LiveMarkdownEditor>(
      find.byType(LiveMarkdownEditor),
    );
    editor.controller.value = const TextEditingValue(
      text: 'abc',
      selection: TextSelection(baseOffset: 0, extentOffset: 3),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byIcon(Icons.format_bold));
    await tester.pump(const Duration(milliseconds: 200));

    expect(editor.controller.text, '**abc**');
    expect(editor.controller.selection.textInside('**abc**'), 'abc');
  });

  testWidgets('目录树右键菜单包含 Obsidian 常用项', (tester) async {
    await _pump(tester);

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
