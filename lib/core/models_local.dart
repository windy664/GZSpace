/// 待办 / 日程 / 元信息的模型。
///
/// 字段与 Ru41 的 `domain::todo`、`domain::calendar` 一一对应；FFI 与 HTTP
/// 返回同一份 JSON，所以解析器只写一份。
library;

/// 待办的状态。
enum TodoStatus {
  active,
  completed,
  cancelled,
  unknown;

  static TodoStatus parse(String? raw) => switch (raw) {
    'active' => TodoStatus.active,
    'completed' => TodoStatus.completed,
    'cancelled' => TodoStatus.cancelled,
    _ => TodoStatus.unknown,
  };

  String get label => switch (this) {
    TodoStatus.active => '进行中',
    TodoStatus.completed => '已完成',
    TodoStatus.cancelled => '已取消',
    TodoStatus.unknown => '未知',
  };
}

class TodoItem {
  const TodoItem({
    required this.id,
    required this.title,
    required this.status,
    required this.priority,
    required this.labels,
    this.dueAt,
    this.remindAt,
    this.completedAt,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String title;
  final TodoStatus status;

  /// `low|normal|high`，后端是字符串枚举。
  final String priority;
  final List<String> labels;

  /// Unix 秒。
  final int? dueAt;
  final int? remindAt;
  final int? completedAt;
  final int? createdAt;
  final int? updatedAt;

  bool get overdue =>
      status == TodoStatus.active &&
      dueAt != null &&
      dueAt! * 1000 < DateTime.now().millisecondsSinceEpoch;

  factory TodoItem.fromJson(Map<String, dynamic> json) => TodoItem(
    id: json['id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    status: TodoStatus.parse(json['status'] as String?),
    priority: json['priority'] as String? ?? 'normal',
    labels: (json['labels'] as List?)?.whereType<String>().toList() ?? const [],
    dueAt: (json['due_at'] as num?)?.toInt(),
    remindAt: (json['remind_at'] as num?)?.toInt(),
    completedAt: (json['completed_at'] as num?)?.toInt(),
    createdAt: (json['created_at'] as num?)?.toInt(),
    updatedAt: (json['updated_at'] as num?)?.toInt(),
  );
}

/// 待办总览：按视图分好组，直接给界面用。
class TodoOverview {
  const TodoOverview({
    required this.today,
    required this.recent,
    required this.longTerm,
    required this.overdue,
    required this.inbox,
  });

  final List<TodoItem> today;
  final List<TodoItem> recent;
  final List<TodoItem> longTerm;
  final List<TodoItem> overdue;
  final List<TodoItem> inbox;

  int get activeCount =>
      today.length +
      recent.length +
      longTerm.length +
      overdue.length +
      inbox.length;

  static List<TodoItem> _list(dynamic raw) =>
      (raw as List?)
          ?.whereType<Map<String, dynamic>>()
          .map(TodoItem.fromJson)
          .toList() ??
      const [];

  factory TodoOverview.fromJson(Map<String, dynamic> json) => TodoOverview(
    today: _list(json['today']),
    recent: _list(json['recent']),
    longTerm: _list(json['long_term']),
    overdue: _list(json['overdue']),
    inbox: _list(json['inbox']),
  );
}

/// 日程的「发生实例」：重复日程会展开成多条。
class EventOccurrence {
  const EventOccurrence({
    required this.eventId,
    required this.title,
    required this.startsAt,
    required this.endsAt,
    required this.recurring,
    this.location,
  });

  final String eventId;
  final String title;
  final int startsAt;
  final int endsAt;
  final bool recurring;
  final String? location;

  factory EventOccurrence.fromJson(Map<String, dynamic> json) =>
      EventOccurrence(
        eventId: json['event_id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        startsAt: (json['starts_at'] as num?)?.toInt() ?? 0,
        endsAt: (json['ends_at'] as num?)?.toInt() ?? 0,
        recurring: json['recurring'] as bool? ?? false,
        location: json['location'] as String?,
      );
}

/// `meta.status`：瘦核心的自述。
class MetaStatus {
  const MetaStatus({
    required this.abiVersion,
    required this.dbPath,
    required this.defaultBackend,
    required this.todoOffsetMinutes,
    required this.workerActive,
    this.eventCursor = 0,
    this.taskRunning = false,
  });

  final int abiVersion;
  final String dbPath;
  final String defaultBackend;
  final int todoOffsetMinutes;

  /// 执行器是否在线（有 worker 在续租任务时）。
  /// false 时创建的任务会停在 queued —— 界面要显式说明，而不是让用户干等。
  final bool workerActive;

  /// 当前事件游标：SSE 从这里开始订阅，避免重放历史。
  final int eventCursor;

  /// 是否有任务正在执行（`task_running`，比 worker_active 语义准确）。
  final bool taskRunning;

  factory MetaStatus.fromJson(Map<String, dynamic> json) => MetaStatus(
    abiVersion: (json['abi_version'] as num?)?.toInt() ?? 0,
    dbPath: json['db_path'] as String? ?? '',
    defaultBackend: json['default_backend'] as String? ?? '',
    todoOffsetMinutes: (json['todo_offset_minutes'] as num?)?.toInt() ?? 480,
    workerActive: json['worker_active'] as bool? ?? false,
    eventCursor: (json['event_cursor'] as num?)?.toInt() ?? 0,
    taskRunning:
        json['task_running'] as bool? ??
        json['worker_active'] as bool? ??
        false,
  );
}
