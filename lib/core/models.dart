/// Ru41 接口的数据模型。
///
/// 字段名与 `src/ingress/http/openapi.rs` 的 schema 一一对应，不要在这里
/// 「顺手改名」——后端一改字段，这里就必须跟着改。
library;

/// 任务状态。后端序列化为 snake_case。
enum TaskStatus {
  queued,
  running,
  retryScheduled,
  succeeded,
  failed,
  cancelled,
  unknown;

  static TaskStatus parse(String? raw) => switch (raw) {
    'queued' => TaskStatus.queued,
    'running' => TaskStatus.running,
    'retry_scheduled' => TaskStatus.retryScheduled,
    'succeeded' => TaskStatus.succeeded,
    'failed' => TaskStatus.failed,
    'cancelled' => TaskStatus.cancelled,
    _ => TaskStatus.unknown,
  };

  bool get isTerminal => switch (this) {
    TaskStatus.succeeded || TaskStatus.failed || TaskStatus.cancelled => true,
    _ => false,
  };

  String get label => switch (this) {
    TaskStatus.queued => '排队中',
    TaskStatus.running => '运行中',
    TaskStatus.retryScheduled => '等待重试',
    TaskStatus.succeeded => '成功',
    TaskStatus.failed => '失败',
    TaskStatus.cancelled => '已取消',
    TaskStatus.unknown => '未知',
  };
}

/// 任务。`id` 降序即提交顺序。
class TaskItem {
  const TaskItem({
    required this.id,
    required this.backend,
    required this.status,
    this.summary,
  });

  final int id;
  final String backend;
  final TaskStatus status;

  /// 只包含终态摘要；运行中的任务为空。
  final String? summary;

  /// 用于增量判断：字段没变就不触发界面重建。
  String get signature => '$id|$backend|${status.name}|${summary?.length ?? 0}';

  factory TaskItem.fromJson(Map<String, dynamic> json) => TaskItem(
    id: (json['id'] as num).toInt(),
    backend: json['backend'] as String? ?? '',
    status: TaskStatus.parse(json['status'] as String?),
    summary: json['summary'] as String?,
  );
}

/// 底座声明的原生权限选项（Codex：sandbox 三种）。
class AccessModeOption {
  const AccessModeOption({required this.id, required this.label, this.native});

  final String id;
  final String label;

  /// 原生参数（展示用，例如 `sandbox=read-only`）。
  final String? native;

  factory AccessModeOption.fromJson(Map<String, dynamic> json) =>
      AccessModeOption(
        id: json['id'] as String? ?? '',
        label: json['label'] as String? ?? json['id'] as String? ?? '',
        native: json['native'] as String?,
      );
}

/// 已注册的 Agent 底座（界面上按「模型」展示）。
class BackendInfo {
  const BackendInfo({
    required this.id,
    required this.name,
    this.model,
    this.models = const [],
    this.description,
    this.supportsResume = false,
    this.supportsAccessModes = false,
    this.accessModes = const [],
    this.planIsSandboxed = true,
  });

  /// 路由键（codex / pi …），`tasks.enqueue` 用的是它。
  final String id;

  /// 展示名，没有时等于 [id]。
  final String name;

  /// 该底座实际使用的模型（可能为空，空时展示 id）。
  final String? model;

  /// 该底座可选模型（`/backends[].models`）；为空表示只能用它默认模型。
  final List<String> models;
  final String? description;
  final bool supportsResume;

  /// 底座是否声明了任务级权限模式（Codex 为 true，pi 为 false）。
  final bool supportsAccessModes;

  /// 原生权限选项；为空表示不支持。
  final List<AccessModeOption> accessModes;

  /// 「只读」是否是 OS 沙箱（Codex true / pi false）。
  final bool planIsSandboxed;

  /// 界面上显示什么：优先模型名。
  String get label {
    final value = model?.trim();
    return (value == null || value.isEmpty) ? id : value;
  }

  factory BackendInfo.fromJson(Map<String, dynamic> json) => BackendInfo(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? json['id'] as String? ?? '',
    model: json['model'] as String?,
    models: (json['models'] as List?)?.whereType<String>().toList() ?? const [],
    description: json['description'] as String?,
    supportsResume: json['supports_resume'] as bool? ?? false,
    supportsAccessModes: json['supports_access_modes'] as bool? ?? false,
    planIsSandboxed: json['plan_is_sandboxed'] as bool? ?? true,
    accessModes:
        (json['access_modes'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .map(AccessModeOption.fromJson)
            .toList() ??
        const [],
  );
}

/// SSE 推送的持久化业务事件。
class DomainEvent {
  const DomainEvent({
    required this.id,
    required this.version,
    required this.kind,
    required this.occurredAt,
    required this.resourceId,
    required this.status,
    this.taskId,
    this.attemptId,
    this.runId,
  });

  final int id;
  final int version;
  final String kind;
  final String occurredAt;
  final String resourceId;
  final String status;
  final int? taskId;
  final int? attemptId;
  final String? runId;

  /// 序列化回 JSON：两种传输共用同一份事件形状。
  Map<String, dynamic> toJson() => {
    'id': id,
    'version': version,
    'kind': kind,
    'occurred_at': occurredAt,
    'resource_id': resourceId,
    'status': status,
    if (taskId != null) 'task_id': taskId,
    if (attemptId != null) 'attempt_id': attemptId,
    if (runId != null) 'run_id': runId,
  };

  factory DomainEvent.fromJson(Map<String, dynamic> json) => DomainEvent(
    id: (json['id'] as num).toInt(),
    version: (json['version'] as num?)?.toInt() ?? 0,
    kind: json['kind'] as String? ?? '',
    occurredAt: json['occurred_at'] as String? ?? '',
    resourceId: json['resource_id'] as String? ?? '',
    status: json['status'] as String? ?? '',
    taskId: (json['task_id'] as num?)?.toInt(),
    attemptId: (json['attempt_id'] as num?)?.toInt(),
    runId: json['run_id'] as String?,
  );
}

/// 需要人回复的交互（审批、提问）。
///
/// 渲染规则来自后端 `domain/records.rs` 的注释：**优先 `summary`**，
/// 没有才回退 `detail` 的 JSON。`detail` 是给程序看的载荷，直接甩给人
/// 没法读（作业提醒出现过整块 `{"作业":…}`）。
class Interaction {
  const Interaction({
    required this.id,
    required this.method,
    required this.status,
    required this.options,
    required this.expiresAt,
    this.taskId,
    this.summary,
    this.detail,
    this.response,
  });

  final String id;
  final String method;
  final String status;
  final List<dynamic> options;

  /// Unix 秒。
  final int expiresAt;

  /// 所属任务；后端会从 run 记录补齐，前端据此把卡片挂到对应回合。
  final int? taskId;
  final String? summary;
  final dynamic detail;
  final dynamic response;

  /// 用于增量判断。
  String get signature =>
      '$id|$status|${summary?.length ?? 0}|${response != null}';

  bool get pending => status == 'pending';

  bool get expired =>
      expiresAt > 0 &&
      DateTime.now().millisecondsSinceEpoch ~/ 1000 > expiresAt;

  /// 卡片正文：有 summary 用人话，没有才回退 JSON。
  String get body {
    final text = summary?.trim();
    if (text != null && text.isNotEmpty) return text;
    if (detail == null) return '(无内容)';
    return detail is String ? detail as String : _prettyJson(detail);
  }

  /// `/interactions` 返回的是 `Document {id, revision, value}`，真正的
  /// Interaction 在 `value` 里。
  factory Interaction.fromDocument(Map<String, dynamic> doc) {
    final value = doc['value'];
    final json = value is Map<String, dynamic> ? value : <String, dynamic>{};
    return Interaction(
      id: json['id'] as String? ?? doc['id'] as String? ?? '',
      method: json['method'] as String? ?? '',
      status: json['status'] as String? ?? 'pending',
      options: json['options'] as List? ?? const [],
      expiresAt: (json['expires_at'] as num?)?.toInt() ?? 0,
      taskId: (json['task_id'] as num?)?.toInt(),
      summary: json['summary'] as String?,
      detail: json['detail'],
      response: json['response'],
    );
  }
}

String _prettyJson(dynamic value) {
  const encoder = JsonEncoderPretty();
  return encoder.convert(value);
}

/// 只为可读性服务的缩进 JSON 输出，避免引第三方依赖。
class JsonEncoderPretty {
  const JsonEncoderPretty();

  String convert(dynamic value) => _write(value, 0);

  String _write(dynamic value, int depth) {
    final pad = '  ' * depth;
    final inner = '  ' * (depth + 1);
    if (value is Map) {
      if (value.isEmpty) return '{}';
      final entries = value.entries
          .map(
            (e) =>
                '$inner${_quote(e.key.toString())}: '
                '${_write(e.value, depth + 1)}',
          )
          .join(',\n');
      return '{\n$entries\n$pad}';
    }
    if (value is List) {
      if (value.isEmpty) return '[]';
      final items = value
          .map((v) => '$inner${_write(v, depth + 1)}')
          .join(',\n');
      return '[\n$items\n$pad]';
    }
    if (value is String) return _quote(value);
    if (value == null) return 'null';
    return value.toString();
  }

  String _quote(String raw) =>
      '"${raw.replaceAll('\\', r'\\').replaceAll('"', r'\"')}"';
}
