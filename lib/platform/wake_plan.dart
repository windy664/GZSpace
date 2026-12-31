/// 平台后台唤醒的纯计算层（可单测，不碰 MethodChannel）。
///
/// 输入只有两样东西：
/// - `engine.status` 的账本行（`due_in_secs` = 距现在多少秒，负数表示已过期）；
/// - 待办列表（`remind_at` 是 Unix 秒）。
///
/// 输出一个 [WakePlan]：**下次唤醒时间** + **要预排到系统通知中心的提醒**。
/// Android 用 AlarmManager/WorkManager，iOS 用 BGAppRefreshTask +
/// UNNotificationRequest；两端共用这一份计划，避免平台各算一套。
library;

import '../core/models_local.dart';

const Duration kDefaultLead = Duration(seconds: 45);
const Duration kDefaultHorizon = Duration(hours: 24);
const int kDefaultMaxReminders = 32;

class ReminderPlan {
  const ReminderPlan({
    required this.id,
    required this.title,
    required this.body,
    required this.at,
  });

  /// 稳定的系统通知 id（同一待办重排不会堆出第二条）。
  final int id;
  final String title;
  final String body;
  final DateTime at;

  Map<String, Object> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'atMillis': at.millisecondsSinceEpoch,
  };
}

class WakePlan {
  const WakePlan({this.wakeAt, this.wakeNow = false, required this.reminders});

  /// 下次唤醒时间；null = 没有已知的调度（不排唤醒）。
  final DateTime? wakeAt;

  /// 已到点/过期的 job：应该在回到前台时立刻补跑一次。
  final bool wakeNow;

  final List<ReminderPlan> reminders;

  bool get hasWake => wakeAt != null;

  Map<String, Object?> toJson() => {
    'wakeAtMillis': wakeAt?.millisecondsSinceEpoch,
    'wakeNow': wakeNow,
    'reminders': reminders.map((item) => item.toJson()).toList(),
  };

  static const empty = WakePlan(reminders: []);
}

/// 计算下次唤醒与提醒预排。
///
/// [engineRows] 每行至少含 `name` 与 `due_in_secs`（可缺省/为 null）。
/// [lead] 是提前量：到点前多久醒，给抓取留出时间。
/// [horizon] 只预排窗口内的提醒（系统通知数量有限，也避免长尾堆积）。
WakePlan planWakeups({
  required List<Map<String, dynamic>> engineRows,
  required Iterable<TodoItem> todos,
  required DateTime now,
  Duration lead = kDefaultLead,
  Duration horizon = kDefaultHorizon,
  int maxReminders = kDefaultMaxReminders,
}) {
  DateTime? wakeAt;
  var wakeNow = false;

  for (final row in engineRows) {
    final due = (row['due_in_secs'] as num?)?.toInt();
    if (due == null) continue;
    if (due <= 0) {
      wakeNow = true;
      continue;
    }
    var candidate = now.add(Duration(seconds: due) - lead);
    if (candidate.isBefore(now)) candidate = now;
    if (wakeAt == null || candidate.isBefore(wakeAt)) wakeAt = candidate;
  }
  if (wakeNow) wakeAt = now;

  final horizonEnd = now.add(horizon);
  final byId = <String, ReminderPlan>{};
  for (final todo in todos) {
    if (todo.status != TodoStatus.active) continue;
    final remindAt = todo.remindAt;
    if (remindAt == null) continue;
    final at = DateTime.fromMillisecondsSinceEpoch(
      remindAt * 1000,
      isUtc: false,
    );
    if (!at.isAfter(now) || at.isAfter(horizonEnd)) continue;
    final plan = ReminderPlan(
      id: stableNotificationId(todo.id),
      title: todo.title.isEmpty ? '待办提醒' : todo.title,
      body: '待办到点提醒',
      at: at,
    );
    byId['todo:${todo.id}'] = plan;
  }

  final reminders = byId.values.toList()
    ..sort((a, b) => a.at.compareTo(b.at));
  if (reminders.length > maxReminders) {
    reminders.removeRange(maxReminders, reminders.length);
  }
  return WakePlan(wakeAt: wakeAt, wakeNow: wakeNow, reminders: reminders);
}

/// 稳定的 31 位通知 id（FNV-1a）。同一待办每次得到同一个 id，
/// 重排时系统会覆盖而不是叠加。
int stableNotificationId(String key) {
  var hash = 0x811c9dc5;
  for (final unit in key.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash & 0x7FFFFFFF;
}
