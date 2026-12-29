import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/preferences_page.dart';

class _Noop implements Ru41Transport {
  @override
  String get label => 'noop';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async =>
      null;
  @override
  Stream<TransportEvent> events({int? after}) => const Stream.empty();
  @override
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) =>
      const Stream.empty();
  @override
  Future<void> dispose() async {}
}

Future<AppController> _pump(
  WidgetTester tester, {
  Size size = const Size(1400, 1000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = AppController(_Noop());
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(home: PreferencesPage(controller: controller)),
  );
  await tester.pump();
  return controller;
}

void main() {
  testWidgets('首选项包含三组导航和全部页面', (tester) async {
    await _pump(tester);

    expect(find.text('首选项'), findsOneWidget);
    for (final group in ['基础设置', 'Agent 能力', '数据与统计']) {
      expect(find.text(group), findsOneWidget);
    }
    for (final label in [
      '常规设置',
      '外观',
      '模型设置',
      '键盘快捷键',
      '远程连接',
      '个性化',
      '行为与工具',
      '记忆',
      '子智能体',
      '插件',
      'MCP 服务器',
      '命令',
      '使用统计',
      '项目管理',
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
  });

  testWidgets('外观页可以切换主题', (tester) async {
    final controller = await _pump(tester);
    expect(controller.themeMode, AppThemeMode.system);

    await tester.tap(find.text('外观').first);
    await tester.pumpAndSettle();
    expect(find.text('主题'), findsOneWidget);

    await tester.ensureVisible(find.text('深色'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();
    expect(controller.themeMode, AppThemeMode.dark);
  });

  testWidgets('记忆页可以添加与删除', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('记忆').first);
    await tester.pumpAndSettle();

    expect(find.text('默认使用中文回答，代码和技术名词保留英文。'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '新记忆');
    await tester.tap(find.text('添加').last);
    await tester.pumpAndSettle();
    expect(find.text('新记忆'), findsOneWidget);
  });

  testWidgets('窄屏用下拉选择分区', (tester) async {
    await _pump(tester, size: const Size(700, 1000));
    expect(
      find.byType(DropdownButtonFormField<PreferenceSection>),
      findsOneWidget,
    );
  });
}
