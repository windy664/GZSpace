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
    this.peopleSearch = false,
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

  /// 是否能按 id / 姓名搜索联系人（邮件平台支持）。
  final bool peopleSearch;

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
        peopleSearch: json['people_search'] == true,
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
    'people_search': peopleSearch,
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

/// 会话列表第二行：有消息就用预览；否则只有群聊才显示「群聊 · N 人」，
/// 私聊没有内容就留空（不要拿「2 人」冒充消息）。
String conversationSubtitle(MessageConversation conversation, String preview) {
  if (preview.isNotEmpty) return preview;
  return [
    if (conversation.isGroup) '群聊',
    if (conversation.isGroup && conversation.memberCount != null)
      '${conversation.memberCount} 人',
    if (conversation.disabled) '已停用',
  ].join(' · ');
}

class MessagePerson {
  const MessagePerson({
    required this.platform,
    required this.id,
    required this.name,
    this.nick = '',
    this.avatar,
    this.sources = const [],
    this.direct = false,
    this.email = '',
  });

  final String platform;
  final String id;
  final String name;
  final String nick;
  final String? avatar;

  /// 此人出现的会话 id（学习通跨群聚合；智慧树通讯录为空）。
  final List<String> sources;
  final bool direct;
  final String email;

  String get initial => name.trim().isEmpty ? '?' : name.trim().substring(0, 1);

  String get displayName => nick.trim().isEmpty ? name : '$name（$nick）';

  factory MessagePerson.fromJson(Map<String, dynamic> json) => MessagePerson(
    platform: '${json['platform'] ?? ''}',
    id: '${json['id'] ?? ''}',
    name: '${json['name'] ?? ''}',
    nick: '${json['nick'] ?? ''}',
    avatar: json['avatar'] as String?,
    sources: [
      for (final item in (json['sources'] as List?) ?? const []) '$item',
    ],
    direct: json['direct'] == true,
    email: '${json['email'] ?? ''}',
  );
}

class MessageMember {
  const MessageMember({
    required this.platform,
    required this.id,
    required this.name,
    this.nativeId,
    this.avatar,
    this.role = '',
    this.nick = '',
  });

  final String platform;
  final String id;
  final String? nativeId;
  final String name;
  final String? avatar;
  final String role;

  /// 微信昵称（智慧树 TIM 资料）。
  final String nick;

  String get initial => name.trim().isEmpty ? '?' : name.trim().substring(0, 1);

  String get displayName => nick.trim().isEmpty ? name : '$name（$nick）';

  factory MessageMember.fromJson(Map<String, dynamic> json) => MessageMember(
    platform: '${json['platform'] ?? ''}',
    id: '${json['id'] ?? ''}',
    nativeId: json['native_id']?.toString(),
    name: '${json['name'] ?? ''}',
    avatar: json['avatar'] as String?,
    role: '${json['role'] ?? ''}',
    nick: '${json['nick'] ?? ''}',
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

class MessageMedia {
  const MessageMedia({
    required this.id,
    required this.name,
    this.size = 0,
    this.mime = '',
  });

  final String id;
  final String name;
  final int size;
  final String mime;

  /// 字节地址（id 必须编码：`@TGS#...` 的 `#` 会被当 fragment）。
  String url(String baseUrl) =>
      '$baseUrl/api/v1/messages/media/${Uri.encodeComponent(id)}';

  factory MessageMedia.fromJson(Map<String, dynamic> json) => MessageMedia(
    id: '${json['id'] ?? ''}',
    name: '${json['name'] ?? ''}',
    size: (json['size'] as num?)?.toInt() ?? 0,
    mime: '${json['mime'] ?? ''}',
  );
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
    this.media,
  });

  final String platform;
  final String id;
  final String conversationId;
  final String senderId;
  final String senderName;

  /// Unix 毫秒。
  final int timestampMs;
  final String text;

  /// text | image | file | audio | video | system | recalled | other
  final String kind;

  /// 附件元信息（只有不透明 id，字节走 /messages/media/{id}）。
  final MessageMedia? media;

  DateTime get at => DateTime.fromMillisecondsSinceEpoch(timestampMs);

  bool get isSystem => kind == 'system';
  bool get isRecalled => kind == 'recalled';

  /// 后端把「加入群聊 / 撤回了一条消息」这类提示也发成 kind=text，
  /// 只能按文案识别；它们要居中显示，不能画成聊天气泡。
  static final _noticePatterns = <RegExp>[
    RegExp(r'撤回了一条消息'),
    RegExp(r'加入了?群聊'),
    RegExp(r'加入了?群'),
    RegExp(r'退出了?群聊'),
    RegExp(r'被?移出了?群聊'),
    RegExp(r'解散了?群聊'),
    RegExp(r'创建了?群聊'),
    RegExp(r'成为(了)?群主'),
    RegExp(r'转让群主'),
    RegExp(r'修改群名为'),
    RegExp(r'拍了拍'),
    RegExp(r'^\[.*(消息|群聊|通知).*\]$'),
  ];

  bool get isSystemText =>
      kind == 'text' && _noticePatterns.any((p) => p.hasMatch(text));

  /// 居中灰条（系统提示 / 撤回），不是左右气泡。
  bool get isNotice => isSystem || isRecalled || isSystemText;

  /// 「加入群聊 / 退出群聊」但没有任何当事人信息：显示出来只是噪音。
  bool get isAnonymousJoinNotice =>
      kind == 'system' &&
      senderId.isEmpty &&
      senderName.isEmpty &&
      (text.contains('加入群聊') || text.contains('退出群聊'));

  /// 系统提示的完整文案：去掉方括号，并补上「谁」。
  ///
  /// 后端给的是 `[撤回了一条消息]` / `加入群聊` 这类没有主语的片段，
  /// sender_name 才是当事人。前端负责拼成「蔡承峰 撤回了一条消息」。
  String get noticeText {
    final name = senderName.trim();
    var body = text.trim().replaceAll(RegExp(r'^\[+|\]+$'), '').trim();
    if (kind == 'recalled') {
      return name.isEmpty ? '一条消息被撤回' : '$name 撤回了一条消息';
    }
    if (body.isEmpty) body = '系统消息';
    if (name.isEmpty) return body;
    body = body
        .replaceAll(RegExp(r'^加入群聊$'), '加入了群聊')
        .replaceAll(RegExp(r'^退出群聊$'), '退出了群聊')
        .replaceAll(RegExp(r'^移出群聊$'), '被移出了群聊');
    if (body.contains(name)) return body;
    return '$name $body';
  }

  String get displayText {
    if (isNotice) return noticeText;
    return switch (kind) {
      'text' => text.isEmpty ? '[非文本消息]' : text,
      'image' => text.isEmpty ? '[图片]' : '[图片] $text',
      'file' => text.isEmpty ? '[文件]' : '[文件] $text',
      'audio' => text.isEmpty ? '[语音]' : '[语音] $text',
      'video' => text.isEmpty ? '[视频]' : '[视频] $text',
      'system' => text.isEmpty ? '系统消息' : text,
      'recalled' =>
        senderName.trim().isEmpty ? '一条消息被撤回' : '$senderName 撤回了一条消息',
      _ => text.isEmpty ? '[非文本消息]' : text,
    };
  }

  /// 邮件正文是 Markdown（`**主题**` + 正文），气泡按富文本渲染；
  /// 聊天平台仍用纯文本，避免把用户输入的 `*` 当作格式。
  bool get isMarkdown => platform == 'mail' && kind == 'text';

  /// 会话列表预览：邮件取首个可读行（通常是主题）并去掉 Markdown 标记。
  String get previewText =>
      isMarkdown ? _markdownFirstLine(displayText) : displayText;

  factory MsgMessage.fromJson(Map<String, dynamic> json) => MsgMessage(
    platform: '${json['platform'] ?? ''}',
    id: '${json['id'] ?? ''}',
    conversationId: '${json['conversation_id'] ?? ''}',
    senderId: '${json['sender_id'] ?? ''}',
    senderName: '${json['sender_name'] ?? ''}',
    timestampMs: (json['timestamp'] as num?)?.toInt() ?? 0,
    text: '${json['text'] ?? ''}',
    kind: '${json['kind'] ?? 'text'}',
    media: json['media'] is Map<String, dynamic>
        ? MessageMedia.fromJson(json['media'] as Map<String, dynamic>)
        : null,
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
    if (media != null)
      'media': {
        'id': media!.id,
        'name': media!.name,
        'size': media!.size,
        'mime': media!.mime,
      },
  };
}

/// 邮件 Markdown 的首个可读行：给会话列表当预览，不渲染格式标记。
String _markdownFirstLine(String text) {
  for (final raw in text.split('\n')) {
    var line = raw.trim();
    if (line.isEmpty) continue;
    line = line.replaceAllMapped(
      RegExp(r'!?\[([^\]]*)\]\([^)]*\)'),
      (match) => match[1] ?? '',
    );
    line = line.replaceAll(RegExp(r'<[^>]*>'), '');
    line = line.replaceAllMapped(
      RegExp(r'\\([\\`*_{}\[\]()#+\-.!>])'),
      (match) => match[1] ?? '',
    );
    line = line.replaceAll(RegExp(r'^[\s>#*+\-`~_]+'), '');
    line = line.replaceAll(RegExp(r'[*_~`]+'), '');
    line = line.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (line.isNotEmpty) return line;
  }
  return '';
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
