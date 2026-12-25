import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/messages_models.dart';
import '../../core/transport.dart';
import '../app_menu.dart';

/// 聊天：学习通 / 智慧树的统一消息接口（真实后端）。
///
/// 能力位驱动 UI：平台不支持的功能不渲染按钮。
/// 没有消息推送，所以用 8 秒轮询 history + 消息 id 去重。
class MessagesPage extends StatefulWidget {
  const MessagesPage({super.key, required this.controller});

  final AppController controller;

  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  List<MessagePlatform> _platforms = const [];
  MessagePlatform? _platform;
  List<MessageConversation> _conversations = const [];
  MessageConversation? _current;
  List<MessageMember> _members = const [];
  List<MsgMessage> _messages = const [];

  /// 自己在各平台的 id（发送成功后才知道）；用来把消息正确放到右侧。
  final _selfIds = <String, String>{};

  bool _loadingPlatforms = true;
  bool _loadingConversations = false;
  bool _loadingHistory = false;
  bool _sending = false;
  String? _error;
  bool _narrowThread = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _loadPlatforms();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  MessageCapabilities get _caps =>
      _platform?.capabilities ?? const MessageCapabilities();

  String? get _selfId => _platform == null ? null : _selfIds[_platform!.id];

  bool _isMine(MsgMessage message) =>
      (message.senderId.isNotEmpty && message.senderId == _selfId) ||
      (message.senderName.isNotEmpty &&
          message.senderName == widget.controller.profile?.name);

  Future<void> _loadPlatforms() async {
    final transport = widget.controller.transport;
    if (transport == null) {
      setState(() {
        _loadingPlatforms = false;
        _error = '未连接后端';
      });
      return;
    }
    setState(() {
      _loadingPlatforms = true;
      _error = null;
    });
    try {
      final raw = await transport.call('messages.platforms');
      final list = [
        for (final item in (raw as List?) ?? const [])
          if (item is Map<String, dynamic>) MessagePlatform.fromJson(item),
      ];
      if (!mounted) return;
      setState(() {
        _platforms = list;
        _platform = list.isEmpty ? null : list.first;
      });
      if (list.isNotEmpty) await _loadConversations();
    } on TransportException catch (error) {
      if (!mounted) return;
      setState(() => _error = _describe(error));
    } finally {
      if (mounted) setState(() => _loadingPlatforms = false);
    }
  }

  Future<void> _loadConversations() async {
    final transport = widget.controller.transport;
    final platform = _platform;
    if (transport == null || platform == null) return;
    setState(() {
      _loadingConversations = true;
      _error = null;
    });
    try {
      final raw = await transport.call('messages.conversations', {
        'platform': platform.id,
      });
      final list = [
        for (final item in (raw as List?) ?? const [])
          if (item is Map<String, dynamic>) MessageConversation.fromJson(item),
      ];
      if (!mounted) return;
      final previousId = _current?.id;
      MessageConversation? next;
      for (final item in list) {
        if (item.id == previousId) next = item;
      }
      setState(() {
        _conversations = list;
        _messages = const [];
        _members = const [];
        _current = next ?? (list.isEmpty ? null : list.first);
      });
      if (_current != null) {
        await _open(_current!);
      }
    } on TransportException catch (error) {
      if (!mounted) return;
      setState(() => _error = _describe(error));
    } finally {
      if (mounted) setState(() => _loadingConversations = false);
    }
  }

  Future<void> _open(MessageConversation conversation) async {
    final platform = _platform;
    if (platform == null) return;
    setState(() {
      _current = conversation;
      _messages = const [];
      _members = const [];
      _error = null;
    });
    _poll?.cancel();
    await Future.wait([_loadMembers(), _loadHistory()]);
    if (!mounted) return;
    _poll = Timer.periodic(
      const Duration(seconds: 8),
      (_) => _loadHistory(silent: true, recentOnly: true),
    );
  }

  Future<void> _loadMembers() async {
    final transport = widget.controller.transport;
    final platform = _platform;
    final conversation = _current;
    if (transport == null || platform == null || conversation == null) return;
    if (!platform.capabilities.members) return;
    try {
      final raw = await transport.call('messages.members', {
        'platform': platform.id,
        'conversation_id': conversation.id,
      });
      final list = [
        for (final item in (raw as List?) ?? const [])
          if (item is Map<String, dynamic>) MessageMember.fromJson(item),
      ];
      if (!mounted || _current?.id != conversation.id) return;
      setState(() => _members = list);
      _inferSelf(list);
    } on TransportException {
      // 成员拿不到不影响历史展示。
    }
  }

  void _inferSelf(List<MessageMember> members) {
    final platform = _platform;
    if (platform == null || _selfIds.containsKey(platform.id)) return;
    final profile = widget.controller.profile;
    if (profile == null || profile.name.trim().isEmpty) return;
    final matches = members
        .where((member) => member.name.trim() == profile.name.trim())
        .toList();
    if (matches.length == 1) {
      _selfIds[platform.id] = matches.single.id;
    }
  }

  Future<void> _loadHistory({
    bool silent = false,
    bool recentOnly = false,
  }) async {
    final transport = widget.controller.transport;
    final platform = _platform;
    final conversation = _current;
    if (transport == null || platform == null || conversation == null) return;
    if (!platform.capabilities.history) return;
    if (!silent) setState(() => _loadingHistory = true);
    try {
      // 轮询窗口收窄到 1 天，避免每次拉满 7 天；首屏仍用 7 天。
      final raw = await transport.call('messages.history', {
        'platform': platform.id,
        'conversation_id': conversation.id,
        'days': recentOnly ? 1 : 7,
        'limit': 100,
      });
      final incoming = [
        for (final item in (raw as List?) ?? const [])
          if (item is Map<String, dynamic>) MsgMessage.fromJson(item),
      ];
      if (!mounted || _current?.id != conversation.id) return;
      final merged = <String, MsgMessage>{
        for (final message in _messages) message.id: message,
        for (final message in incoming) message.id: message,
      };
      final list = merged.values.toList()
        ..sort((a, b) => a.timestampMs.compareTo(b.timestampMs));
      final atBottom =
          !_scroll.hasClients ||
          _scroll.position.maxScrollExtent - _scroll.position.pixels < 80;
      setState(() {
        _messages = list;
        _error = null;
      });
      if (!silent || atBottom) _scrollToBottom();
    } on TransportException catch (error) {
      if (!mounted) return;
      if (!silent) setState(() => _error = _describe(error));
    } finally {
      if (mounted && !silent) setState(() => _loadingHistory = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  String _describe(TransportException error) {
    if (error.code == 'network') return '网络超时或连接中断';
    if (error.statusCode == 503) return '消息服务未配置（503）';
    return '${error.code}${error.message.isEmpty ? '' : '：${error.message}'}';
  }

  Future<void> _selectPlatform(MessagePlatform platform) async {
    if (_platform?.id == platform.id) return;
    setState(() {
      _platform = platform;
      _current = null;
      _conversations = const [];
      _messages = const [];
      _members = const [];
    });
    await _loadConversations();
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    final transport = widget.controller.transport;
    final platform = _platform;
    final conversation = _current;
    if (text.isEmpty ||
        _sending ||
        transport == null ||
        platform == null ||
        conversation == null ||
        conversation.disabled ||
        !platform.capabilities.sendText) {
      return;
    }
    setState(() => _sending = true);
    try {
      final result = await transport.call('messages.send', {
        'platform': platform.id,
        'conversation_id': conversation.id,
        'text': text,
      });
      // 后端直接返回 ConversationMessage；兼容误包一层 message 的旧形状。
      final payload = _asMessageMap(result);
      if (payload != null) {
        final sender = '${payload['sender_id'] ?? ''}';
        if (sender.isNotEmpty) {
          _selfIds[platform.id] = sender;
        }
        final sent = MsgMessage.fromJson(payload);
        if (sent.id.isNotEmpty) {
          setState(() {
            _messages = [..._messages, sent]
              ..sort((a, b) => a.timestampMs.compareTo(b.timestampMs));
          });
        }
      }
      if (!mounted) return;
      _input.clear();
      await _loadHistory(silent: true, recentOnly: true);
      _scrollToBottom();
    } on TransportException catch (error) {
      if (!mounted) return;
      _showSnack(_describe(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// 把 send 响应当成消息 DTO：顶层就是消息，或包在 `message` 里。
  Map<String, dynamic>? _asMessageMap(dynamic result) {
    if (result is! Map) return null;
    final map = Map<String, dynamic>.from(result);
    final nested = map['message'];
    if (nested is Map) {
      return Map<String, dynamic>.from(nested);
    }
    if (map.containsKey('id') &&
        (map.containsKey('text') || map.containsKey('kind'))) {
      return map;
    }
    return null;
  }

  Future<void> _recall(MsgMessage message) async {
    final transport = widget.controller.transport;
    final platform = _platform;
    final conversation = _current;
    if (transport == null || platform == null || conversation == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('撤回这条消息？'),
        content: Text(message.displayText, maxLines: 3),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('撤回'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await transport.call('messages.recall', {
        'platform': platform.id,
        'conversation_id': conversation.id,
        'message_id': message.id,
      });
      if (!mounted) return;
      setState(() {
        _messages = _messages.where((item) => item.id != message.id).toList();
      });
    } on TransportException catch (error) {
      if (!mounted) return;
      _showSnack(_describe(error));
    }
  }

  Future<void> _manage(String action) async {
    final transport = widget.controller.transport;
    final platform = _platform;
    final conversation = _current;
    if (transport == null || platform == null) return;
    try {
      switch (action) {
        case 'create':
          final name = await _prompt('新建群聊', '群名称');
          if (name == null) return;
          final created = await transport.call('messages.create', {
            'platform': platform.id,
            'name': name,
          });
          await _loadConversations();
          if (created is Map) {
            final id = '${created['id'] ?? ''}';
            if (id.isNotEmpty) {
              for (final item in _conversations) {
                if (item.id == id) {
                  await _open(item);
                  break;
                }
              }
            }
          }
        case 'rename':
          if (conversation == null) return;
          final name = await _prompt(
            '重命名群聊',
            '新名称',
            initial: conversation.name,
          );
          if (name == null) return;
          await transport.call('messages.rename', {
            'platform': platform.id,
            'conversation_id': conversation.id,
            'name': name,
          });
          await _loadConversations();
        case 'dissolve':
          if (conversation == null) return;
          final ok = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('解散这个群聊？'),
              content: Text(conversation.name),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('取消'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('解散'),
                ),
              ],
            ),
          );
          if (ok != true) return;
          await transport.call('messages.dissolve', {
            'platform': platform.id,
            'conversation_id': conversation.id,
          });
          await _loadConversations();
        case 'add':
          if (conversation == null) return;
          final ids = await _prompt('添加成员', '成员 ID（逗号分隔）');
          if (ids == null) return;
          final memberIds = ids
              .split(',')
              .map((item) => item.trim())
              .where((item) => item.isNotEmpty)
              .toList();
          if (memberIds.isEmpty) return;
          await transport.call('messages.addMembers', {
            'platform': platform.id,
            'conversation_id': conversation.id,
            'member_ids': memberIds,
          });
          await _loadMembers();
          _showSnack('已添加 ${memberIds.length} 位成员');
        case 'remove':
          if (conversation == null || _members.isEmpty) return;
          final member = await _pickMember();
          if (member == null) return;
          await transport.call('messages.removeMember', {
            'platform': platform.id,
            'conversation_id': conversation.id,
            'member_id': member.id,
          });
          await _loadMembers();
          _showSnack('已移除 ${member.name}');
      }
    } on TransportException catch (error) {
      if (!mounted) return;
      _showSnack(_describe(error));
    }
  }

  Future<String?> _prompt(
    String title,
    String label, {
    String initial = '',
  }) async {
    final input = TextEditingController(text: initial);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: input,
          autofocus: true,
          decoration: InputDecoration(labelText: label),
          onSubmitted: (_) => Navigator.of(context).pop(true),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    final value = input.text.trim();
    input.dispose();
    return ok == true && value.isNotEmpty ? value : null;
  }

  Future<MessageMember?> _pickMember() async {
    return showDialog<MessageMember>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('移除成员'),
        content: SizedBox(
          width: 360,
          height: 320,
          child: ListView(
            children: [
              for (final member in _members)
                ListTile(
                  leading: _PersonAvatar(
                    name: member.name,
                    url: member.avatar,
                    size: 36,
                  ),
                  title: Text(member.name),
                  subtitle: member.role.isEmpty ? null : Text(member.role),
                  onTap: () => Navigator.of(context).pop(member),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
        ],
      ),
    );
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 880;
          final list = _ConversationPane(
            width: 300,
            controller: widget.controller,
            platforms: _platforms,
            platform: _platform,
            conversations: _conversations,
            selected: _current,
            loading: _loadingPlatforms || _loadingConversations,
            error: _error,
            onPlatform: _selectPlatform,
            onSelect: (conversation) {
              _open(conversation);
              setState(() => _narrowThread = true);
            },
            onCreate: _caps.createConversation ? () => _manage('create') : null,
            onRetry: _loadPlatforms,
          );
          final thread = _ThreadPane(
            platform: _platform,
            conversation: _current,
            members: _members,
            messages: _messages,
            loading: _loadingHistory,
            sending: _sending,
            input: _input,
            scroll: _scroll,
            isMine: _isMine,
            onSend: _send,
            onRecall: _recall,
            onManage: _manage,
            onMembers: () => _showMembers(context),
            onBack: wide ? null : () => setState(() => _narrowThread = false),
            error: _error,
          );
          if (wide) {
            return Row(
              children: [
                list,
                VerticalDivider(
                  width: 1,
                  color: theme.colorScheme.outlineVariant,
                ),
                Expanded(child: thread),
              ],
            );
          }
          return _narrowThread ? thread : list;
        },
      ),
    );
  }

  Future<void> _showMembers(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('成员（${_members.length}）'),
        content: SizedBox(
          width: 380,
          height: 380,
          child: _members.isEmpty
              ? const Center(child: Text('没有成员信息'))
              : ListView(
                  children: [
                    for (final member in _members)
                      ListTile(
                        dense: true,
                        leading: _PersonAvatar(
                          name: member.name,
                          url: member.avatar,
                          size: 36,
                        ),
                        title: Text(member.name),
                        subtitle: member.role.isEmpty
                            ? null
                            : Text(member.role),
                      ),
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 左侧：平台 + 会话列表
// ---------------------------------------------------------------------------

class _ConversationPane extends StatelessWidget {
  const _ConversationPane({
    required this.width,
    required this.controller,
    required this.platforms,
    required this.platform,
    required this.conversations,
    required this.selected,
    required this.loading,
    required this.error,
    required this.onPlatform,
    required this.onSelect,
    required this.onCreate,
    required this.onRetry,
  });

  final double width;
  final AppController controller;
  final List<MessagePlatform> platforms;
  final MessagePlatform? platform;
  final List<MessageConversation> conversations;
  final MessageConversation? selected;
  final bool loading;
  final String? error;
  final ValueChanged<MessagePlatform> onPlatform;
  final ValueChanged<MessageConversation> onSelect;
  final VoidCallback? onCreate;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: width,
      color: theme.colorScheme.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 52,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Text(
                    '聊天',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  if (onCreate != null)
                    IconButton(
                      tooltip: '新建群聊',
                      onPressed: onCreate,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.add, size: 18),
                    ),
                ],
              ),
            ),
          ),
          if (platforms.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Wrap(
                spacing: 6,
                children: [
                  for (final item in platforms)
                    ChoiceChip(
                      label: Text(item.name),
                      selected: item.id == platform?.id,
                      onSelected: (_) => onPlatform(item),
                    ),
                ],
              ),
            ),
          if (loading) const LinearProgressIndicator(minHeight: 2),
          if (error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      error!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                  TextButton(onPressed: onRetry, child: const Text('重试')),
                ],
              ),
            ),
          Expanded(
            child: conversations.isEmpty && !loading
                ? Center(
                    child: Text(
                      '没有会话',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    itemCount: conversations.length,
                    itemBuilder: (context, index) {
                      final conversation = conversations[index];
                      return _ConversationRow(
                        conversation: conversation,
                        selected: conversation.id == selected?.id,
                        onTap: () => onSelect(conversation),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _ConversationRow extends StatefulWidget {
  const _ConversationRow({
    required this.conversation,
    required this.selected,
    required this.onTap,
  });

  final MessageConversation conversation;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ConversationRow> createState() => _ConversationRowState();
}

class _ConversationRowState extends State<_ConversationRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final conversation = widget.conversation;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: widget.selected
                ? theme.colorScheme.surfaceContainerHigh
                : _hover
                ? theme.colorScheme.surfaceContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              _PersonAvatar(
                name: conversation.name,
                url: conversation.avatar,
                group: conversation.isGroup,
                size: 38,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      conversation.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (conversation.isGroup) '群聊',
                        if (conversation.memberCount != null)
                          '${conversation.memberCount} 人',
                        if (conversation.disabled) '已停用',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 右侧：消息流
// ---------------------------------------------------------------------------

class _ThreadPane extends StatelessWidget {
  const _ThreadPane({
    required this.platform,
    required this.conversation,
    required this.members,
    required this.messages,
    required this.loading,
    required this.sending,
    required this.input,
    required this.scroll,
    required this.isMine,
    required this.onSend,
    required this.onRecall,
    required this.onManage,
    required this.onMembers,
    required this.onBack,
    required this.error,
  });

  final MessagePlatform? platform;
  final MessageConversation? conversation;
  final List<MessageMember> members;
  final List<MsgMessage> messages;
  final bool loading;
  final bool sending;
  final TextEditingController input;
  final ScrollController scroll;
  final bool Function(MsgMessage) isMine;
  final VoidCallback onSend;
  final ValueChanged<MsgMessage> onRecall;
  final ValueChanged<String> onManage;
  final VoidCallback onMembers;
  final VoidCallback? onBack;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final conversation = this.conversation;
    if (conversation == null) {
      return Center(
        child: Text(
          '选择左侧一个会话',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    final caps = platform?.capabilities ?? const MessageCapabilities();
    final names = <String, String>{
      for (final member in members) member.id: member.name,
    };

    return Column(
      children: [
        SizedBox(
          height: 54,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
            child: Row(
              children: [
                if (onBack != null)
                  IconButton(
                    onPressed: onBack,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.arrow_back, size: 20),
                  ),
                _PersonAvatar(
                  name: conversation.name,
                  url: conversation.avatar,
                  group: conversation.isGroup,
                  size: 34,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        conversation.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        conversation.isGroup
                            ? '群聊${members.isEmpty ? '' : ' · ${members.length} 人'}'
                            : '单聊',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.outline,
                        ),
                      ),
                    ],
                  ),
                ),
                if (caps.members)
                  IconButton(
                    tooltip: '成员',
                    onPressed: onMembers,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.people_outline, size: 20),
                  ),
                Builder(
                  builder: (context) => IconButton(
                    tooltip: '管理',
                    onPressed: () => _openMenu(context),
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.more_horiz, size: 20),
                  ),
                ),
              ],
            ),
          ),
        ),
        Divider(height: 1, color: theme.colorScheme.outlineVariant),
        Expanded(
          child: Container(
            color: theme.colorScheme.surfaceContainerLowest,
            child: loading && messages.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : messages.isEmpty
                ? Center(
                    child: Text(
                      error ?? '还没有消息',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: scroll,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final message = messages[index];
                      final previous = index == 0 ? null : messages[index - 1];
                      final sameSender =
                          previous != null &&
                          previous.senderId == message.senderId &&
                          message.timestampMs - previous.timestampMs < 120000;
                      final mine = isMine(message);
                      final name = message.senderName.isNotEmpty
                          ? message.senderName
                          : names[message.senderId] ?? '';
                      return _MessageBubble(
                        message: message,
                        mine: mine,
                        sender: name,
                        showSender: !mine && !sameSender,
                        canRecall: caps.recall && mine,
                        onRecall: () => onRecall(message),
                      );
                    },
                  ),
          ),
        ),
        if (error != null && messages.isNotEmpty)
          Container(
            width: double.infinity,
            color: theme.colorScheme.secondaryContainer,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ),
        if (caps.sendText && !conversation.disabled)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: input,
                    minLines: 1,
                    maxLines: 4,
                    onSubmitted: (_) => onSend(),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: '发消息…',
                      filled: true,
                      fillColor: theme.colorScheme.surfaceContainerHigh,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: sending ? null : onSend,
                  icon: sending
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded, size: 18),
                ),
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Text(
              '该平台暂不支持发送文本',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _openMenu(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    final position = box == null
        ? Offset.zero
        : box.localToGlobal(Offset(0, box.size.height + 4));
    final caps = platform?.capabilities ?? const MessageCapabilities();
    await showAppMenu(context, position, [
      if (caps.renameConversation)
        AppMenuEntry(
          label: '重命名群聊',
          icon: Icons.drive_file_rename_outline,
          onSelected: () => onManage('rename'),
        ),
      if (caps.addMembers)
        AppMenuEntry(
          label: '添加成员',
          icon: Icons.person_add_alt,
          onSelected: () => onManage('add'),
        ),
      if (caps.removeMembers)
        AppMenuEntry(
          label: '移除成员',
          icon: Icons.person_remove,
          onSelected: () => onManage('remove'),
        ),
      if (caps.dissolveConversation)
        AppMenuEntry(
          label: '解散群聊',
          icon: Icons.delete_outline,
          danger: true,
          onSelected: () => onManage('dissolve'),
        ),
    ]);
  }
}

/// 头像：有 URL 用网络图；失败/缺失时群用图标、个人用首字母（对齐早期 demo）。
class _PersonAvatar extends StatelessWidget {
  const _PersonAvatar({
    required this.name,
    this.url,
    this.group = false,
    this.size = 38,
  });

  final String name;
  final String? url;
  final bool group;
  final double size;

  String get _initial =>
      name.trim().isEmpty ? '?' : name.trim().substring(0, 1);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = group
        ? theme.colorScheme.secondaryContainer
        : theme.colorScheme.primaryContainer;
    final fg = group
        ? theme.colorScheme.onSecondaryContainer
        : theme.colorScheme.onPrimaryContainer;
    final fallback = group
        ? Icon(Icons.groups_2_outlined, size: size * 0.5, color: fg)
        : Text(
            _initial,
            style: theme.textTheme.titleSmall?.copyWith(color: fg),
          );
    final trimmed = url?.trim() ?? '';
    if (trimmed.isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: fallback,
      );
    }
    return ClipOval(
      child: Image.network(
        trimmed,
        width: size,
        height: size,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => Container(
          width: size,
          height: size,
          color: bg,
          alignment: Alignment.center,
          child: fallback,
        ),
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return Container(
            width: size,
            height: size,
            color: bg,
            alignment: Alignment.center,
            child: fallback,
          );
        },
      ),
    );
  }
}

class _MessageBubble extends StatefulWidget {
  const _MessageBubble({
    required this.message,
    required this.mine,
    required this.sender,
    required this.showSender,
    required this.canRecall,
    required this.onRecall,
  });

  final MsgMessage message;
  final bool mine;
  final String sender;
  final bool showSender;
  final bool canRecall;
  final VoidCallback onRecall;

  @override
  State<_MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<_MessageBubble> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mine = widget.mine;
    final at = widget.message.at;
    String two(int value) => value.toString().padLeft(2, '0');

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onSecondaryTapUp: widget.canRecall
            ? (details) => _menu(context, details.globalPosition)
            : null,
        onLongPress: widget.canRecall ? widget.onRecall : null,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 520),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(12, 7, 12, 6),
          decoration: BoxDecoration(
            color: mine
                ? theme.colorScheme.primaryContainer
                : theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.showSender)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    widget.sender,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              Text(
                widget.message.displayText,
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.45,
                  color: mine
                      ? theme.colorScheme.onPrimaryContainer
                      : theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${two(at.hour)}:${two(at.minute)}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: mine
                      ? theme.colorScheme.onPrimaryContainer.withValues(
                          alpha: 0.55,
                        )
                      : theme.colorScheme.outline,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _menu(BuildContext context, Offset position) async {
    await showAppMenu(context, position, [
      AppMenuEntry(
        label: '复制',
        icon: Icons.copy_outlined,
        onSelected: () {
          Clipboard.setData(ClipboardData(text: widget.message.text));
        },
      ),
      AppMenuEntry(
        label: '撤回',
        icon: Icons.undo,
        danger: true,
        onSelected: widget.onRecall,
      ),
    ]);
  }
}
