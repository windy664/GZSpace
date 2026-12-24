import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/affairs/affairs_page.dart';

class _NoAffairs implements Ru41Transport {
  @override
  String get label => 'fake';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    throw const TransportException('unknown_method', 'not implemented');
  }

  @override
  Stream<TransportEvent> events({int? after}) => const Stream.empty();
  @override
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) =>
      const Stream.empty();
  @override
  Future<void> dispose() async {}
}

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1200, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller = AppController(_NoAffairs());
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(home: AffairsPage(controller: controller)),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('办事页：分类、卡片与演示标记', (tester) async {
    await _pump(tester);

    expect(find.text('办事'), findsOneWidget);
    expect(find.text('演示数据'), findsOneWidget);
    for (final label in ['全部', '办事大厅', '应用中心', '学工事务']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('29'), findsOneWidget);
    expect(find.text('校园卡密码修改'), findsOneWidget);
    expect(find.text('表单'), findsWidgets);
    expect(find.text('链接'), findsWidgets);
  });

  testWidgets('切换页签只看该分类', (tester) async {
    await _pump(tester);

    await tester.tap(find.text('应用中心'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('智慧树AI教学中心'), findsOneWidget);
    expect(find.text('校园卡密码修改'), findsNothing);

    await tester.tap(find.text('学工事务'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('勤工助学'), findsOneWidget);
    expect(find.text('智慧树AI教学中心'), findsNothing);
  });

  testWidgets('搜索按名称/部门过滤', (tester) async {
    await _pump(tester);

    await tester.enterText(find.byType(TextField), '政审');
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('二级学院代申请政审'), findsOneWidget);
    expect(find.text('校园卡密码修改'), findsNothing);
  });

  testWidgets('点表单卡片说明传导链', (tester) async {
    await _pump(tester);

    await tester.tap(find.text('校园卡密码修改'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('一次性 ST'), findsOneWidget);
    expect(find.textContaining('launch URL'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('关闭'), findsNothing);
  });
}
