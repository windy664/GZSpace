/// 本地持久化：对话记录与用户身份。
///
/// 为什么在前端存：Ru41 的 `tasks.list` 不含原始 prompt，没有聊天历史接口，
/// 所以跨设备/跨重启的历史暂时只能靠本地。后端补上 `prompt` 字段或
/// `GET /api/v1/chat` 后，这里可以退化成离线缓存。
library;

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'chat.dart';
import 'image_theme.dart';
import 'models.dart';

/// 本机使用者身份。目前只用于界面展示，不做鉴权。
///
/// `avatarUrl` 默认取智慧树账号头像（本机 polymas cookie / 后端成员表）。
class UserProfile {
  const UserProfile({required this.name, this.studentId = '', this.avatarUrl});

  final String name;
  final String studentId;

  /// 自己的头像；其他人的头像仍走后端会话/成员里的 avatar。
  final String? avatarUrl;

  bool get isEmpty => name.trim().isEmpty;

  String get initial {
    final trimmed = name.trim();
    return trimmed.isEmpty ? '?' : trimmed.substring(0, 1);
  }

  UserProfile copyWith({
    String? name,
    String? studentId,
    String? avatarUrl,
    bool clearAvatar = false,
  }) => UserProfile(
    name: name ?? this.name,
    studentId: studentId ?? this.studentId,
    avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl),
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'student_id': studentId,
    if (avatarUrl != null && avatarUrl!.trim().isNotEmpty)
      'avatar_url': avatarUrl,
  };

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final avatar = '${json['avatar_url'] ?? ''}'.trim();
    return UserProfile(
      name: json['name'] as String? ?? '',
      studentId: json['student_id'] as String? ?? '',
      avatarUrl: avatar.isEmpty ? null : avatar,
    );
  }
}

class LocalStore {
  LocalStore({this.root});

  final Directory? root;

  Future<Directory> _dir() async {
    final base = root ?? await getApplicationSupportDirectory();
    if (!await base.exists()) {
      await base.create(recursive: true);
    }
    return base;
  }

  Future<String?> _read(String name) async {
    try {
      final file = File('${(await _dir()).path}/$name');
      if (!await file.exists()) return null;
      return await file.readAsString();
    } catch (_) {
      return null;
    }
  }

  Future<UiState?> loadUi() async {
    final raw = await _read('ui.json');
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      return UiState.fromJson(json);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveUi(UiState state) async {
    await _write('ui.json', jsonEncode(state.toJson()));
  }

  Future<void> _write(String name, String data) async {
    try {
      final file = File('${(await _dir()).path}/$name');
      // 先写临时文件再 rename，避免并发写把 JSON 截成半截。
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(data, flush: true);
      await temp.rename(file.path);
    } catch (_) {
      // 本地存储失败不该影响主流程；界面上的数据仍然可用。
    }
  }

  Future<List<Conversation>> loadConversations() async {
    final raw = await _read('conversations.json');
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return list
          .whereType<Map<String, dynamic>>()
          .map(conversationFromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveConversations(List<Conversation> items) async {
    final trimmed = items.length > 50 ? items.sublist(0, 50) : items;
    await _write(
      'conversations.json',
      jsonEncode(trimmed.map(conversationToJson).toList()),
    );
  }

  Future<List<ChatTurn>> loadChat() async {
    final raw = await _read('chat.json');
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return list
          .whereType<Map<String, dynamic>>()
          .map(chatTurnFromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveChat(List<ChatTurn> turns) async {
    // 只留最近 200 轮，避免文件无限增长。
    final tail = turns.length > 200 ? turns.sublist(turns.length - 200) : turns;
    await _write('chat.json', jsonEncode(tail.map(chatTurnToJson).toList()));
  }

  Future<UserProfile?> loadProfile() async {
    final raw = await _read('profile.json');
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      final profile = UserProfile.fromJson(json);
      return profile.isEmpty ? null : profile;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveProfile(UserProfile profile) async {
    await _write('profile.json', jsonEncode(profile.toJson()));
  }
}

Map<String, dynamic> chatTurnToJson(ChatTurn turn) => {
  'role': turn.role.name,
  'text': turn.text,
  'at': turn.at,
  'task_id': turn.taskId,
  'status': turn.status?.name,
};

ChatTurn chatTurnFromJson(Map<String, dynamic> json) => ChatTurn(
  role: json['role'] == 'user' ? ChatRole.user : ChatRole.assistant,
  text: json['text'] as String? ?? '',
  at: (json['at'] as num?)?.toInt() ?? 0,
  taskId: (json['task_id'] as num?)?.toInt(),
  status: json['status'] == null
      ? null
      : TaskStatus.parse(json['status'] as String?),
);

Map<String, dynamic> conversationToJson(Conversation conversation) => {
  'id': conversation.id,
  'title': conversation.title,
  'updated_at': conversation.updatedAt,
  'workspace_id': conversation.workspaceId,
  'last_read_at': conversation.lastReadAt,
  'pinned': conversation.pinned,
  'order': conversation.order,
  'backend_id': conversation.backendId,
  'model_id': conversation.modelId,
  'turns': conversation.turns.take(200).map(chatTurnToJson).toList(),
};

Conversation conversationFromJson(Map<String, dynamic> json) => Conversation(
  id: json['id'] as String? ?? '',
  title: json['title'] as String? ?? '',
  workspaceId: json['workspace_id'] as String? ?? '',
  lastReadAt: (json['last_read_at'] as num?)?.toInt() ?? 0,
  pinned: json['pinned'] as bool? ?? false,
  order: (json['order'] as num?)?.toInt() ?? 0,
  backendId: json['backend_id'] as String? ?? '',
  modelId: json['model_id'] as String? ?? '',
  updatedAt: (json['updated_at'] as num?)?.toInt() ?? 0,
  turns:
      (json['turns'] as List?)
          ?.whereType<Map<String, dynamic>>()
          .map(chatTurnFromJson)
          .toList() ??
      [],
);

/// 界面状态（侧栏宽度、收起、当前工作区、工作区列表）。
class UiState {
  const UiState({
    this.sidebarWidth = 280,
    this.sidebarCollapsed = false,
    this.workspaceId = '',
    this.workspaces = const [],
    this.themeMode = 'system',
    this.accessMode = 'auto',
    this.accessModeId = '',
    this.backendId = '',
    this.modelId = '',
    this.imageTheme,
    this.imageTuning = const ImageThemeTuning(),
  });

  final double sidebarWidth;
  final bool sidebarCollapsed;
  final String workspaceId;
  final List<Workspace> workspaces;

  /// system | light | dark
  final String themeMode;

  /// 旧字段，保留迁移用。
  final String accessMode;

  /// 当前选择的原生权限项 id（Codex：read_only/workspace_write/full_access）。
  final String accessModeId;

  /// 当前选择的底座 id / 模型 id（空表示默认）。
  final String backendId;
  final String modelId;

  /// 当前启用的图片主题；null 表示纯色主题。
  final ImageThemeSelection? imageTheme;

  /// 图片主题遮罩微调。
  final ImageThemeTuning imageTuning;

  Map<String, dynamic> toJson() => {
    'sidebar_width': sidebarWidth,
    'sidebar_collapsed': sidebarCollapsed,
    'workspace_id': workspaceId,
    'theme_mode': themeMode,
    'access_mode': accessMode,
    'access_mode_id': accessModeId,
    'backend_id': backendId,
    'model_id': modelId,
    if (imageTheme != null) 'image_theme': imageTheme!.toJson(),
    'image_tuning': imageTuning.toJson(),
    'workspaces': workspaces.map((item) => item.toJson()).toList(),
  };

  factory UiState.fromJson(Map<String, dynamic> json) => UiState(
    sidebarWidth: (json['sidebar_width'] as num?)?.toDouble() ?? 280,
    sidebarCollapsed: json['sidebar_collapsed'] as bool? ?? false,
    workspaceId: json['workspace_id'] as String? ?? '',
    themeMode: json['theme_mode'] as String? ?? 'system',
    accessMode: json['access_mode'] as String? ?? 'auto',
    accessModeId: json['access_mode_id'] as String? ?? '',
    backendId: json['backend_id'] as String? ?? '',
    modelId: json['model_id'] as String? ?? '',
    imageTheme: json['image_theme'] is Map<String, dynamic>
        ? ImageThemeSelection.fromJson(
            json['image_theme'] as Map<String, dynamic>,
          )
        : null,
    imageTuning: json['image_tuning'] is Map<String, dynamic>
        ? ImageThemeTuning.fromJson(
            json['image_tuning'] as Map<String, dynamic>,
          )
        : const ImageThemeTuning(),
    workspaces:
        (json['workspaces'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .map(Workspace.fromJson)
            .toList() ??
        const [],
  );
}
