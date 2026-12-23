import 'package:flutter_test/flutter_test.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/chat.dart';
import 'package:gzspace/core/models.dart';
import 'package:gzspace/core/transport.dart';

class _Tasks implements Ru41Transport {
  Map<String, dynamic> task = {
    'id': 42,
    'backend': 'pi',
    'status': 'running',
    'summary': null,
  };

  @override
  String get label => 'tasks';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    if (method == 'tasks.list') return [task];
    if (method == 'tasks.get') return task;
    if (method == 'interactions.list') return const [];
    if (method == 'meta.status') return null;
    return null;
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
  test('轮询到终态时保留流式思考与工具', () async {
    final transport = _Tasks();
    final controller = AppController(transport);
    addTearDown(controller.dispose);

    controller.conversations.add(
      Conversation(
        id: 'c1',
        updatedAt: 1,
        turns: [
          ChatTurn(role: ChatRole.user, text: '看课表', at: 1),
          ChatTurn(
            role: ChatRole.assistant,
            text: '',
            at: 2,
            taskId: 42,
            status: TaskStatus.running,
          ),
        ],
      ),
    );
    controller.selectConversation('c1');

    controller.applyRunEvent(
      const TransportEvent(
        type: 'run.thinking',
        data: {'task_id': 42, 'text': '先调 jwxt'},
      ),
    );
    controller.applyRunEvent(
      const TransportEvent(
        type: 'run.tool',
        data: {'task_id': 42, 'tool': 'jwxt.classes', 'phase': 'end'},
      ),
    );

    await controller.refreshTasks();
    transport.task = {
      'id': 42,
      'backend': 'pi',
      'status': 'succeeded',
      'summary': '明天 3-4 节数据库系统',
    };
    await controller.refreshTasks();

    final turn = controller.conversations.single.turns.last;
    expect(turn.status, TaskStatus.succeeded);
    expect(turn.text, '明天 3-4 节数据库系统');
    expect(turn.thinking, '先调 jwxt', reason: '轮询不能把思考抹掉');
    expect(turn.tools.map((item) => item.name), contains('jwxt.classes'));
  });

  test('聊天轮询只拉单个任务（tasks.get）', () async {
    final transport = _Tasks();
    final controller = AppController(transport);
    addTearDown(controller.dispose);

    var notifies = 0;
    controller.addListener(() => notifies++);
    await controller.refreshTask(42);

    final task = controller.tasks.single;
    expect(task.id, 42);
    expect(task.status, TaskStatus.running);
    expect(notifies, greaterThan(0));
  });
}
