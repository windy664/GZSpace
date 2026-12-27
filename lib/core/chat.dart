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

/// 助手回合里的一段：思考或正文。按事件到达顺序交错，不合成一大块。
enum TurnPartKind { thinking, answer }

class TurnPart {
  TurnPart({required this.kind, this.text = ''});

  final TurnPartKind kind;
  String text;

  TurnPart clone() => TurnPart(kind: kind, text: text);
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
    this.backendId = '',
    this.modelId = '',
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

  /// 这个会话自己的模型选择；空表示用全局默认。
  String backendId;
  String modelId;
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
    String text = '',
    required this.at,
    this.taskId,
    this.status,
  }) {
    if (text.isNotEmpty) {
      parts.add(TurnPart(kind: TurnPartKind.answer, text: text));
    }
  }

  final ChatRole role;

  /// Unix 毫秒（本地会话用，不需要后端时钟）。
  final int at;

  /// 助手回合对应的任务；用户回合为 null。
  final int? taskId;

  /// 任务状态（仅助手回合有意义）。
  TaskStatus? status;

  /// 有序片段：思考 → 正文 → 思考 → 正文 …
  final List<TurnPart> parts = [];

  /// 工具调用（run.tool 事件）。
  final List<ToolCall> tools = [];

  /// 所有正文片段拼接（复制、摘要、用户消息）。
  String get text => parts
      .where((part) => part.kind == TurnPartKind.answer)
      .map((part) => part.text)
      .join();

  set text(String value) {
    // 轮询用 summary 填空：已有流式正文则不动；否则在末尾补一段。
    final hasAnswer = parts.any(
      (part) => part.kind == TurnPartKind.answer && part.text.isNotEmpty,
    );
    if (hasAnswer) return;
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    parts.add(TurnPart(kind: TurnPartKind.answer, text: trimmed));
  }

  /// 任务终态时用后端 summary **覆盖**流式正文。
  ///
  /// 流式 delta 可能因为 SSE 在终态瞬间断开而少最后一截（后端有过这个竞态）；
  /// summary 是落库的完整交付物，终态后以它为准。
  void replaceAnswer(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    parts.removeWhere((part) => part.kind == TurnPartKind.answer);
    parts.add(TurnPart(kind: TurnPartKind.answer, text: trimmed));
  }

  /// 所有思考片段拼接（兼容旧逻辑 / 空判断）。
  String get thinking => parts
      .where((part) => part.kind == TurnPartKind.thinking)
      .map((part) => part.text)
      .join();

  set thinking(String value) {
    // 仅用于同步拷贝的兜底；正常路径走 appendThinking。
    if (value.isEmpty) return;
    if (thinking.isNotEmpty) return;
    parts.add(TurnPart(kind: TurnPartKind.thinking, text: value));
  }

  void appendThinking(String chunk) {
    if (chunk.isEmpty) return;
    if (parts.isNotEmpty && parts.last.kind == TurnPartKind.thinking) {
      parts.last.text += chunk;
    } else {
      parts.add(TurnPart(kind: TurnPartKind.thinking, text: chunk));
    }
  }

  void appendAnswer(String chunk) {
    if (chunk.isEmpty) return;
    if (parts.isNotEmpty && parts.last.kind == TurnPartKind.answer) {
      parts.last.text += chunk;
    } else {
      parts.add(TurnPart(kind: TurnPartKind.answer, text: chunk));
    }
  }

  void copyStreamFrom(ChatTurn other) {
    parts
      ..clear()
      ..addAll(other.parts.map((part) => part.clone()));
    tools
      ..clear()
      ..addAll(
        other.tools.map(
          (tool) => ToolCall(
            name: tool.name,
            status: tool.status,
            detail: tool.detail,
          ),
        ),
      );
  }

  bool get running =>
      role == ChatRole.assistant && status != null && !status!.isTerminal;

  bool get failed =>
      status == TaskStatus.failed || status == TaskStatus.cancelled;
}
