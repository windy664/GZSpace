// 平台后台计划的纯 Dart 判据（不依赖 MethodChannel / 真机）。
//
// 覆盖：提前量取最小 due、过期立刻补跑、提醒窗口/排序/去重、稳定通知 id。
import 'package:flutter_test/flutter_test.dart';
import 'package:gzspace/core/models_local.dart';
import 'package:gzspace/platform/wake_plan.dart';

TodoItem todo({
  required String id,
  required int? remindAt,
  TodoStatus status = TodoStatus.active,
  String title = '',
}) => TodoItem(
  id: id,
  title: title.isEmpty ? id : title,
  status: status,
  priority: 'normal',
  labels: const [],
  remindAt: remindAt,
);

void main() {
  final now = DateTime.utc(2027, 1, 1, 12);

  test('取最小 due，并按提前量唤醒', () {
    final plan = planWakeups(
      engineRows: const [
        {'name': 'papers', 'due_in_secs': 600},
        {'name': 'todo-remind', 'due_in_secs': 120},
        {'name': 'jobs', 'due_in_secs': null},
      ],
      todos: const [],
      now: now,
      lead: const Duration(seconds: 45),
    );
    expect(plan.wakeNow, isFalse);
    expect(plan.wakeAt, now.add(const Duration(seconds: 75)));
  });

  test('过期的 job 立刻唤醒（due_in_secs <= 0）', () {
    final plan = planWakeups(
      engineRows: const [
        {'name': 'chaoxing', 'due_in_secs': -30},
        {'name': 'papers', 'due_in_secs': 3600},
      ],
      todos: const [],
      now: now,
    );
    expect(plan.wakeNow, isTrue);
    expect(plan.wakeAt, now);
  });

  test('提前量大于剩余时间时钳到 now，而不是回到过去', () {
    final plan = planWakeups(
      engineRows: const [
        {'name': 'x', 'due_in_secs': 20},
      ],
      todos: const [],
      now: now,
      lead: const Duration(seconds: 45),
    );
    expect(plan.wakeAt, now);
    expect(plan.wakeNow, isFalse);
  });

  test('没有任何 due 时不排唤醒', () {
    final plan = planWakeups(
      engineRows: const [
        {'name': 'x'},
        {'name': 'y', 'due_in_secs': null},
      ],
      todos: const [],
      now: now,
    );
    expect(plan.wakeAt, isNull);
    expect(plan.hasWake, isFalse);
  });

  test('只预排窗口内、进行中的待办提醒，并按时间排序', () {
    final plan = planWakeups(
      engineRows: const [],
      todos: [
        todo(
          id: 'late',
          remindAt:
              now.add(const Duration(minutes: 30)).millisecondsSinceEpoch ~/
              1000,
        ),
        todo(
          id: 'early',
          remindAt:
              now.add(const Duration(minutes: 5)).millisecondsSinceEpoch ~/
              1000,
        ),
        todo(
          id: 'past',
          remindAt:
              now.subtract(const Duration(minutes: 5)).millisecondsSinceEpoch ~/
              1000,
        ),
        todo(
          id: 'done',
          remindAt:
              now.add(const Duration(minutes: 10)).millisecondsSinceEpoch ~/
              1000,
          status: TodoStatus.completed,
        ),
        todo(
          id: 'far',
          remindAt:
              now.add(const Duration(hours: 30)).millisecondsSinceEpoch ~/ 1000,
        ),
        todo(id: 'none', remindAt: null),
      ],
      now: now,
      horizon: const Duration(hours: 24),
    );
    expect(plan.reminders.map((item) => item.title).toList(), [
      'early',
      'late',
    ]);
    expect(plan.reminders.first.at.isBefore(plan.reminders.last.at), isTrue);
  });

  test('同一待办重复出现只保留一条（按 stable id 覆盖）', () {
    final at =
        now.add(const Duration(minutes: 5)).millisecondsSinceEpoch ~/ 1000;
    final plan = planWakeups(
      engineRows: const [],
      todos: [
        todo(id: 'same', remindAt: at),
        todo(id: 'same', remindAt: at),
      ],
      now: now,
    );
    expect(plan.reminders, hasLength(1));
  });

  test('预排数量有上限', () {
    final todos = [
      for (var i = 0; i < 40; i++)
        todo(
          id: 't$i',
          remindAt:
              now.add(Duration(minutes: i + 1)).millisecondsSinceEpoch ~/ 1000,
        ),
    ];
    final plan = planWakeups(
      engineRows: const [],
      todos: todos,
      now: now,
      maxReminders: 8,
    );
    expect(plan.reminders, hasLength(8));
    // 截断保留最早的 8 条。
    expect(plan.reminders.last.title, 't7');
  });

  test('通知 id 稳定且落在 31 位正数范围', () {
    final a = stableNotificationId('todo:abc');
    expect(a, stableNotificationId('todo:abc'));
    expect(a, isNot(stableNotificationId('todo:abd')));
    expect(a, greaterThanOrEqualTo(0));
    expect(a, lessThanOrEqualTo(0x7FFFFFFF));
  });

  test('toJson 是可跨 MethodChannel 的 JSON 形状', () {
    final plan = planWakeups(
      engineRows: const [
        {'name': 'x', 'due_in_secs': 60},
      ],
      todos: [
        todo(
          id: 'a',
          remindAt:
              now.add(const Duration(minutes: 2)).millisecondsSinceEpoch ~/
              1000,
          title: '交作业',
        ),
      ],
      now: now,
    );
    final json = plan.toJson();
    expect(json['wakeAtMillis'], isA<int>());
    expect(json['wakeNow'], isFalse);
    final reminders = json['reminders'] as List;
    expect(reminders, hasLength(1));
    final reminder = reminders.single as Map;
    expect(reminder['title'], '交作业');
    expect(reminder['atMillis'], isA<int>());
    expect(reminder['id'], isA<int>());
  });
}
