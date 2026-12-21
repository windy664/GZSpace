/// 对话记录。**仅内存**：Ru41 目前没有聊天历史接口（`tasks.list` 不含
/// 原始 prompt），重启后会丢。等后端补 `GET /api/v1/chat` 或 TaskDto 带
/// prompt 之后再持久化。
library;

import 'models.dart';

enum ChatRole { user, assistant }

/// 工作区：会话的归属（Codex 的 Project）。
class Workspace {
  const Workspace({required this.id, required this.name});

  final String id;
  final String name;

  Map<String, dynamic> toJson() => {'id': id, 'name': name};

  factory Workspace.fromJson(Map<String, dynamic> json) => Workspace(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '默认',
  );
}

/// 一次工具调用（来自 run.tool 事件）。
class ToolCall {
  ToolCall({required this.name, this.status = 'running', this.detail});

  final String name;
  String status;
  String? detail;

  bool get running => status == 'running' || status == 'start';
}

/// 一个会话（Codex 的 thread）。
///
/// 标题取第一条用户消息的前 28 个字；空会话显示「新对话」。
class Conversation {
  Conversation({
    required this.id,
    required this.turns,
    required this.updatedAt,
    this.title = '',
    this.workspaceId = '',
    this.lastReadAt = 0,
    this.pinned = false,
    this.order = 0,
  });

  final String id;
  String title;

  /// 所属工作区；空串表示未归类。
  String workspaceId;

  /// 上次打开时间（毫秒），用于未读小圆点。
  int lastReadAt;

  /// 置顶（右键菜单）。
  bool pinned;

  /// 手动排序位置（拖动会话调整），越小越靠前。
  int order;
  final List<ChatTurn> turns;
  int updatedAt;

  bool get isEmpty => turns.isEmpty;

  String get displayTitle {
    if (title.trim().isNotEmpty) return title;
    for (final turn in turns) {
      if (turn.role == ChatRole.user && turn.text.trim().isNotEmpty) {
        final text = turn.text.trim();
        return text.length <= 28 ? text : '${text.substring(0, 28)}…';
      }
    }
    return '新对话';
  }
}

class ChatTurn {
  ChatTurn({
    required this.role,
    required this.text,
    required this.at,
    this.taskId,
    this.status,
  });

  final ChatRole role;

  /// 用户发出的原文，或助手的最终答复（任务 summary）。
  String text;

  /// Unix 毫秒（本地会话用，不需要后端时钟）。
  final int at;

  /// 助手回合对应的任务；用户回合为 null。
  final int? taskId;

  /// 任务状态（仅助手回合有意义）。
  TaskStatus? status;

  /// 流式思考片段（run.thinking 事件累积）。
  String thinking = '';

  /// 工具调用（run.tool 事件）。
  final List<ToolCall> tools = [];

  bool get running =>
      role == ChatRole.assistant && status != null && !status!.isTerminal;

  bool get failed =>
      status == TaskStatus.failed || status == TaskStatus.cancelled;
}
