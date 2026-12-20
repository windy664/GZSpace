/// 对话记录。**仅内存**：Ru41 目前没有聊天历史接口（`tasks.list` 不含
/// 原始 prompt），重启后会丢。等后端补 `GET /api/v1/chat` 或 TaskDto 带
/// prompt 之后再持久化。
library;

import 'models.dart';

enum ChatRole { user, assistant }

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

  bool get running =>
      role == ChatRole.assistant && status != null && !status!.isTerminal;

  bool get failed =>
      status == TaskStatus.failed || status == TaskStatus.cancelled;
}
