/// 聊天（消息统一接口）的 DTO：平台能力、会话、成员、消息。
///
/// 与后端 `docs/frontend-messages-api.md` 对齐；id 一律当不透明字符串。
library;

class MessageCapabilities {
  const MessageCapabilities({
    this.members = false,
    this.history = false,
    this.sendText = false,
    this.recall = false,
    this.createConversation = false,
    this.renameConversation = false,
    this.dissolveConversation = false,
    this.addMembers = false,
    this.removeMembers = false,
    this.direct = false,
  });

  final bool members;
  final bool history;
  final bool sendText;
  final bool recall;
  final bool createConversation;
  final bool renameConversation;
  final bool dissolveConversation;
  final bool addMembers;
  final bool removeMembers;
  final bool direct;

  factory MessageCapabilities.fromJson(Map<String, dynamic> json) =>
      MessageCapabilities(
        members: json['members'] == true,
        history: json['history'] == true,
        sendText: json['send_text'] == true,
        recall: json['recall'] == true,
        createConversation: json['create_conversation'] == true,
        renameConversation: json['rename_conversation'] == true,
        dissolveConversation: json['dissolve_conversation'] == true,
        addMembers: json['add_members'] == true,
        removeMembers: json['remove_members'] == true,
        direct: json['direct'] == true,
      );

  Map<String, dynamic> toJson() => {
    'members': members,
    'history': history,
    'send_text': sendText,
    'recall': recall,
    'create_conversation': createConversation,
    'rename_conversation': renameConversation,
    'dissolve_conversation': dissolveConversation,
    'add_members': addMembers,
    'remove_members': removeMembers,
    'direct': direct,
  };
}

class MessagePlatform {
  const MessagePlatform({
    required this.id,
    required this.name,
    required this.capabilities,
  });

  final String id;
  final String name;
  final MessageCapabilities capabilities;

  factory MessagePlatform.fromJson(Map<String, dynamic> json) =>
      MessagePlatform(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? json['id'] ?? ''}',
        capabilities: MessageCapabilities.fromJson(
          (json['capabilities'] as Map?)?.cast<String, dynamic>() ?? const {},
        ),
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'capabilities': capabilities.toJson(),
  };
}

class MessageConversation {
  const MessageConversation({
    required this.platform,
    required this.id,
    required this.name,
    this.nativeId,
    this.avatar,
    this.kind = 'group',
    this.memberCount,
    this.disabled = false,
  });

  final String platform;
  final String id;
  final String? nativeId;
  final String name;
  final String? avatar;
  final String kind;
  final int? memberCount;
  final bool disabled;

  bool get isGroup => kind != 'direct';

  String get initial => name.trim().isEmpty ? '?' : name.trim().substring(0, 1);

  factory MessageConversation.fromJson(Map<String, dynamic> json) =>
      MessageConversation(
        platform: '${json['platform'] ?? ''}',
        id: '${json['id'] ?? ''}',
        nativeId: json['native_id']?.toString(),
        name: '${json['name'] ?? '未命名'}',
        avatar: json['avatar'] as String?,
        kind: '${json['kind'] ?? 'group'}',
        memberCount: (json['member_count'] as num?)?.toInt(),
        disabled: json['disabled'] == true,
      );

  Map<String, dynamic> toJson() => {
    'platform': platform,
    'id': id,
    if (nativeId != null) 'native_id': nativeId,
    'name': name,
    if (avatar != null) 'avatar': avatar,
    'kind': kind,
    if (memberCount != null) 'member_count': memberCount,
    'disabled': disabled,
  };
}

class MessageMember {
  const MessageMember({
    required this.platform,
    required this.id,
    required this.name,
    this.nativeId,
    this.avatar,
    this.role = '',
  });

  final String platform;
  final String id;
  final String? nativeId;
  final String name;
  final String? avatar;
  final String role;

  String get initial => name.trim().isEmpty ? '?' : name.trim().substring(0, 1);

  factory MessageMember.fromJson(Map<String, dynamic> json) => MessageMember(
    platform: '${json['platform'] ?? ''}',
    id: '${json['id'] ?? ''}',
    nativeId: json['native_id']?.toString(),
    name: '${json['name'] ?? ''}',
    avatar: json['avatar'] as String?,
    role: '${json['role'] ?? ''}',
  );

  Map<String, dynamic> toJson() => {
    'platform': platform,
    'id': id,
    if (nativeId != null) 'native_id': nativeId,
    'name': name,
    if (avatar != null) 'avatar': avatar,
    if (role.isNotEmpty) 'role': role,
  };
}

class MsgMessage {
  const MsgMessage({
    required this.platform,
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.timestampMs,
    required this.text,
    this.senderName = '',
    this.kind = 'text',
  });

  final String platform;
  final String id;
  final String conversationId;
  final String senderId;
  final String senderName;

  /// Unix 毫秒。
  final int timestampMs;
  final String text;

  /// text | image | file | audio | video | other
  final String kind;

  DateTime get at => DateTime.fromMillisecondsSinceEpoch(timestampMs);

  String get displayText => switch (kind) {
    'text' => text,
    'image' => text.isEmpty ? '[图片]' : '[图片] $text',
    'file' => text.isEmpty ? '[文件]' : '[文件] $text',
    'audio' => text.isEmpty ? '[语音]' : '[语音] $text',
    'video' => text.isEmpty ? '[视频]' : '[视频] $text',
    _ => text.isEmpty ? '[非文本消息]' : text,
  };

  factory MsgMessage.fromJson(Map<String, dynamic> json) => MsgMessage(
    platform: '${json['platform'] ?? ''}',
    id: '${json['id'] ?? ''}',
    conversationId: '${json['conversation_id'] ?? ''}',
    senderId: '${json['sender_id'] ?? ''}',
    senderName: '${json['sender_name'] ?? ''}',
    timestampMs: (json['timestamp'] as num?)?.toInt() ?? 0,
    text: '${json['text'] ?? ''}',
    kind: '${json['kind'] ?? 'text'}',
  );

  Map<String, dynamic> toJson() => {
    'platform': platform,
    'id': id,
    'conversation_id': conversationId,
    'sender_id': senderId,
    if (senderName.isNotEmpty) 'sender_name': senderName,
    'timestamp': timestampMs,
    'text': text,
    'kind': kind,
  };
}

/// TG 式历史分页：`GET .../history` 的响应对象。
///
/// 兼容过渡期裸数组（当成一页、无更旧）。
class MessageHistoryPage {
  const MessageHistoryPage({
    required this.messages,
    this.hasMore = false,
    this.nextBeforeId,
  });

  final List<MsgMessage> messages;
  final bool hasMore;
  final String? nextBeforeId;

  factory MessageHistoryPage.fromJson(dynamic raw) {
    if (raw is List) {
      final messages = [
        for (final item in raw)
          if (item is Map<String, dynamic>) MsgMessage.fromJson(item),
      ];
      return MessageHistoryPage(messages: messages);
    }
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      final list = map['messages'];
      final messages = [
        for (final item in (list as List?) ?? const [])
          if (item is Map<String, dynamic>)
            MsgMessage.fromJson(item)
          else if (item is Map)
            MsgMessage.fromJson(Map<String, dynamic>.from(item)),
      ];
      final next = map['next_before_id']?.toString().trim();
      return MessageHistoryPage(
        messages: messages,
        hasMore: map['has_more'] == true,
        nextBeforeId: (next == null || next.isEmpty) ? null : next,
      );
    }
    return const MessageHistoryPage(messages: []);
  }
}
