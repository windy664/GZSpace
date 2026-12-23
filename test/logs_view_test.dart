import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/models.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/logs_view.dart';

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

void main() {
  testWidgets('日志页展示任务运行记录，可打开全文', (tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = AppController(_Noop());
    addTearDown(controller.dispose);
    controller.tasks = const [
      TaskItem(
        id: 42,
        backend: 'pi',
        status: TaskStatus.succeeded,
        summary: '明天 3-4 节《数据库系统》\n\n- G703\n- 记得带电脑',
      ),
      TaskItem(
        id: 41,
        backend: 'codex',
        status: TaskStatus.failed,
        summary: null,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(home: LogsView(controller: controller)),
    );
    await tester.pump();

    expect(find.text('明天 3-4 节《数据库系统》'), findsOneWidget);
    expect(find.text('#42 · pi · 成功'), findsOneWidget);
    expect(find.text('任务 #41'), findsOneWidget);

    await tester.tap(find.text('明天 3-4 节《数据库系统》'));
    await tester.pumpAndSettle();
    expect(find.textContaining('记得带电脑'), findsOneWidget);
  });
}
