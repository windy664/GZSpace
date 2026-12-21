import 'package:flutter_test/flutter_test.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/transport.dart';

class _StableTasks implements Ru41Transport {
  _StableTasks(this.payload);

  final List<Map<String, dynamic>> payload;

  @override
  String get label => 'stable';

  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    if (method == 'tasks.list') return payload;
    if (method == 'interactions.list') return const [];
    return const {};
  }

  @override
  Stream<TransportEvent> events({int? after}) => const Stream.empty();
  @override
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) =>
      const Stream.empty();

  @override
  Future<void> dispose() async {}
}

void main() {
  test('数据没变时刷新不触发重建通知', () async {
    final transport = _StableTasks([
      {'id': 1, 'backend': 'pi', 'status': 'running', 'summary': null},
    ]);
    final controller = AppController(transport);
    addTearDown(controller.dispose);

    var notifies = 0;
    controller.addListener(() => notifies++);

    await controller.refreshTasks();
    final afterFirst = notifies;
    expect(afterFirst, greaterThan(0));

    await controller.refreshTasks();
    await controller.refreshTasks();

    expect(notifies, afterFirst, reason: '同样的数据不应再次 notify');
  });
}
