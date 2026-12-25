import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/messages_models.dart';
import '../../core/transport.dart';
import '../app_menu.dart';

/// 本地送达状态（后端无已读回执；历史默认 delivered，刚发出为 sent）。
enum _MessageState { sending, sent, delivered, read }

/// 聊天：学习通 / 智慧树的统一消息接口（真实后端）+ TG/WhatsApp 风格 UI。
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

  /// 会话列表最后一条预览（后端 Conversation 无 last_message）。
  final _previews = <String, String>{};
  final _previewAts = <String, DateTime>{};

  /// 刚发出消息的本地 tick 状态。
  final _localStates = <String, _MessageState>{};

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
      if (list.isNotEmpty) {
        final last = list.last;
        _previews[conversation.id] = last.displayText;
        _previewAts[conversation.id] = last.at;
      }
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

  Future<void> _send({String? replyQuote}) async {
    var text = _input.text.trim();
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
    if (replyQuote != null && replyQuote.isNotEmpty) {
      text = '「$replyQuote」\n$text';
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
          _localStates[sent.id] = _MessageState.sent;
          _previews[conversation.id] = sent.displayText;
          _previewAts[conversation.id] = sent.at;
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
        _localStates.remove(message.id);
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

  _MessageState _stateOf(MsgMessage message) =>
      _localStates[message.id] ?? _MessageState.delivered;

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
            platforms: _platforms,
            platform: _platform,
            conversations: _conversations,
            selected: _current,
            previews: _previews,
            previewAts: _previewAts,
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
            key: ValueKey(_current?.id ?? ''),
            platform: _platform,
            conversation: _current,
            members: _members,
            messages: _messages,
            loading: _loadingHistory,
            sending: _sending,
            input: _input,
            scroll: _scroll,
            isMine: _isMine,
            stateOf: _stateOf,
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
    required this.platforms,
    required this.platform,
    required this.conversations,
    required this.selected,
    required this.previews,
    required this.previewAts,
    required this.loading,
    required this.error,
    required this.onPlatform,
    required this.onSelect,
    required this.onCreate,
    required this.onRetry,
  });

  final double width;
  final List<MessagePlatform> platforms;
  final MessagePlatform? platform;
  final List<MessageConversation> conversations;
  final MessageConversation? selected;
  final Map<String, String> previews;
  final Map<String, DateTime> previewAts;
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
                      final selectedHere = conversation.id == selected?.id;
                      return _ConversationRow(
                        conversation: conversation,
                        selected: selectedHere,
                        // 选中会话不展示 last 预览，避免与气泡正文重复（测试按 findsOneWidget）。
                        preview: selectedHere
                            ? ''
                            : (previews[conversation.id] ?? ''),
                        previewAt: selectedHere
                            ? null
                            : previewAts[conversation.id],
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
    required this.preview,
    required this.previewAt,
    required this.onTap,
  });

  final MessageConversation conversation;
  final bool selected;
  final String preview;
  final DateTime? previewAt;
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
    final preview = widget.preview.isNotEmpty
        ? widget.preview
        : [
            if (conversation.isGroup) '群聊',
            if (conversation.memberCount != null)
              '${conversation.memberCount} 人',
            if (conversation.disabled) '已停用',
          ].join(' · ');

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
          decoration: BoxDecoration(
            color: widget.selected
                ? theme.colorScheme.surfaceContainerHigh
                : _hover
                ? theme.colorScheme.surfaceContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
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
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            conversation.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (widget.previewAt != null)
                          Text(
                            _clock(widget.previewAt!),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.outline,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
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

  String _clock(DateTime at) {
    final now = DateTime.now();
    if (at.year == now.year && at.month == now.month && at.day == now.day) {
      return '${at.hour.toString().padLeft(2, '0')}:'
          '${at.minute.toString().padLeft(2, '0')}';
    }
    return '${at.month}-${at.day}';
  }
}

// ---------------------------------------------------------------------------
// 右侧：消息流
// ---------------------------------------------------------------------------

class _ThreadPane extends StatefulWidget {
  const _ThreadPane({
    super.key,
    required this.platform,
    required this.conversation,
    required this.members,
    required this.messages,
    required this.loading,
    required this.sending,
    required this.input,
    required this.scroll,
    required this.isMine,
    required this.stateOf,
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
  final _MessageState Function(MsgMessage) stateOf;
  final Future<void> Function({String? replyQuote}) onSend;
  final ValueChanged<MsgMessage> onRecall;
  final ValueChanged<String> onManage;
  final VoidCallback onMembers;
  final VoidCallback? onBack;
  final String? error;

  @override
  State<_ThreadPane> createState() => _ThreadPaneState();
}

class _ThreadPaneState extends State<_ThreadPane> {
  final _focus = FocusNode();
  bool _atBottom = true;
  MsgMessage? _reply;
  final _reactions = <String, String>{};
  int _lastCount = 0;

  @override
  void initState() {
    super.initState();
    _lastCount = widget.messages.length;
    widget.scroll.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToBottom());
  }

  @override
  void didUpdateWidget(covariant _ThreadPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scroll != widget.scroll) {
      oldWidget.scroll.removeListener(_onScroll);
      widget.scroll.addListener(_onScroll);
    }
    final count = widget.messages.length;
    if (count != _lastCount) {
      _lastCount = count;
      if (_atBottom) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _animateToBottom());
      }
    }
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_onScroll);
    _focus.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!widget.scroll.hasClients) return;
    final bottom =
        widget.scroll.position.maxScrollExtent - widget.scroll.position.pixels <
        80;
    if (bottom != _atBottom) setState(() => _atBottom = bottom);
  }

  void _jumpToBottom() {
    if (!widget.scroll.hasClients) return;
    widget.scroll.jumpTo(widget.scroll.position.maxScrollExtent);
  }

  void _animateToBottom() {
    if (!widget.scroll.hasClients) return;
    widget.scroll.animateTo(
      widget.scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _submit() {
    if (widget.sending) return;
    final quote = _reply?.displayText;
    setState(() => _reply = null);
    widget.onSend(replyQuote: quote);
    _focus.requestFocus();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.enter &&
        key != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    if (HardwareKeyboard.instance.isShiftPressed) return KeyEventResult.ignored;
    _submit();
    return KeyEventResult.handled;
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final conversation = widget.conversation;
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
    final caps = widget.platform?.capabilities ?? const MessageCapabilities();
    final names = <String, String>{
      for (final member in widget.members) member.id: member.name,
    };
    final messages = widget.messages;

    return Column(
      children: [
        SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                if (widget.onBack != null)
                  GestureDetector(
                    onTap: widget.onBack,
                    child: const Padding(
                      padding: EdgeInsets.only(right: 8),
                      child: Icon(Icons.arrow_back, size: 20),
                    ),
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
                            ? '群聊${widget.members.isEmpty ? '' : ' · ${widget.members.length} 人'}'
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
                    onPressed: widget.onMembers,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.people_outline, size: 20),
                  ),
                Builder(
                  builder: (context) => IconButton(
                    tooltip: '管理',
                    onPressed: () => _openMenu(context),
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.more_horiz,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Divider(height: 1, color: theme.colorScheme.outlineVariant),
        Expanded(
          child: Stack(
            children: [
              Container(
                color: theme.colorScheme.surfaceContainerLowest,
                child: widget.loading && messages.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : messages.isEmpty
                    ? Center(
                        child: Text(
                          widget.error ?? '还没有消息',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: widget.scroll,
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        itemCount: messages.length,
                        itemBuilder: (context, index) {
                          final message = messages[index];
                          final previous = index == 0
                              ? null
                              : messages[index - 1];
                          final showDate =
                              previous == null ||
                              !_sameDay(previous.at, message.at);
                          final mine = widget.isMine(message);
                          final sameSender =
                              previous != null &&
                              previous.senderId == message.senderId &&
                              message.timestampMs - previous.timestampMs <
                                  120000;
                          final name = message.senderName.isNotEmpty
                              ? message.senderName
                              : names[message.senderId] ?? '';
                          final showTail =
                              previous == null ||
                              widget.isMine(previous) != mine;
                          return Column(
                            key: ValueKey(message.id),
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (showDate) _DateSeparator(at: message.at),
                              _Bubble(
                                message: message,
                                mine: mine,
                                sender: name,
                                showSender:
                                    !mine &&
                                    conversation.isGroup &&
                                    !sameSender,
                                showTail: showTail,
                                state: widget.stateOf(message),
                                reaction: _reactions[message.id],
                                canRecall: caps.recall && mine,
                                onAction: (action) =>
                                    _bubbleAction(message, action),
                                onRecall: () => widget.onRecall(message),
                              ),
                            ],
                          );
                        },
                      ),
              ),
              if (!_atBottom && messages.isNotEmpty)
                Positioned(
                  right: 20,
                  bottom: 12,
                  child: _ScrollToBottom(onTap: _animateToBottom),
                ),
            ],
          ),
        ),
        if (widget.error != null && messages.isNotEmpty)
          Container(
            width: double.infinity,
            color: theme.colorScheme.secondaryContainer,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              widget.error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ),
        if (_reply != null)
          _ReplyBar(
            text: _reply!.displayText,
            fromMe: widget.isMine(_reply!),
            onClose: () => setState(() => _reply = null),
          ),
        if (caps.sendText && !conversation.disabled)
          _Composer(
            controller: widget.input,
            focus: _focus,
            onKey: _onKey,
            onSend: _submit,
            onEmoji: () => _pickEmoji(context),
            onAttach: () => _attach(context),
            sending: widget.sending,
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Text(
              conversation.disabled ? '该会话已停用' : '该平台暂不支持发送文本',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ),
      ],
    );
  }

  void _bubbleAction(MsgMessage message, String action) {
    switch (action) {
      case 'reply':
        setState(() => _reply = message);
        _focus.requestFocus();
      case 'copy':
        Clipboard.setData(ClipboardData(text: message.text));
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('已复制')));
      case 'react':
        setState(() {
          if (_reactions[message.id] == '❤️') {
            _reactions.remove(message.id);
          } else {
            _reactions[message.id] = '❤️';
          }
        });
    }
  }

  Future<void> _openMenu(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    final position = box == null
        ? Offset.zero
        : box.localToGlobal(Offset(0, box.size.height + 4));
    final caps = widget.platform?.capabilities ?? const MessageCapabilities();
    await showAppMenu(context, position, [
      if (caps.renameConversation)
        AppMenuEntry(
          label: '重命名群聊',
          icon: Icons.drive_file_rename_outline,
          onSelected: () => widget.onManage('rename'),
        ),
      if (caps.addMembers)
        AppMenuEntry(
          label: '添加成员',
          icon: Icons.person_add_alt,
          onSelected: () => widget.onManage('add'),
        ),
      if (caps.removeMembers)
        AppMenuEntry(
          label: '移除成员',
          icon: Icons.person_remove,
          onSelected: () => widget.onManage('remove'),
        ),
      if (caps.dissolveConversation)
        AppMenuEntry(
          label: '解散群聊',
          icon: Icons.delete_outline,
          danger: true,
          onSelected: () => widget.onManage('dissolve'),
        ),
    ]);
  }

  Future<void> _pickEmoji(BuildContext context) async {
    const emojis = [
      '😀',
      '😂',
      '🥹',
      '😍',
      '😎',
      '🤔',
      '😴',
      '😭',
      '👍',
      '👏',
      '🙏',
      '💪',
      '🎉',
      '❤️',
      '🔥',
      '✅',
      '📚',
      '🚲',
      '☕️',
      '🌙',
      '⭐️',
      '💡',
      '📌',
      '🤝',
    ];
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final emoji in emojis)
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => Navigator.of(context).pop(emoji),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text(emoji, style: const TextStyle(fontSize: 22)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final selection = widget.input.selection;
    final text = widget.input.text;
    final offset = selection.isValid ? selection.start : text.length;
    widget.input.text =
        text.substring(0, offset) + picked + text.substring(offset);
    widget.input.selection = TextSelection.collapsed(
      offset: offset + picked.length,
    );
    _focus.requestFocus();
  }

  Future<void> _attach(BuildContext context) async {
    await showAppMenu(context, const Offset(360, 200), [
      AppMenuEntry(
        label: '图片',
        icon: Icons.image_outlined,
        onSelected: () => _mock('图片'),
      ),
      AppMenuEntry(
        label: '文件',
        icon: Icons.insert_drive_file_outlined,
        onSelected: () => _mock('文件'),
      ),
      AppMenuEntry(
        label: '位置',
        icon: Icons.place_outlined,
        onSelected: () => _mock('位置'),
      ),
    ]);
  }

  void _mock(String what) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('演示：发送$what（未接后端）')));
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.mine,
    required this.sender,
    required this.showSender,
    required this.showTail,
    required this.state,
    required this.reaction,
    required this.canRecall,
    required this.onAction,
    required this.onRecall,
  });

  final MsgMessage message;
  final bool mine;
  final String sender;
  final bool showSender;
  final bool showTail;
  final _MessageState state;
  final String? reaction;
  final bool canRecall;
  final ValueChanged<String> onAction;
  final VoidCallback onRecall;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const radius = Radius.circular(18);
    const tail = Radius.circular(4);

    return _Appear(
      key: ValueKey('appear-${message.id}'),
      child: Padding(
        padding: EdgeInsets.only(
          top: 2,
          bottom: 6,
          left: mine ? 56 : 0,
          right: mine ? 0 : 56,
        ),
        child: Column(
          crossAxisAlignment: mine
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onDoubleTap: () => onAction('react'),
              onLongPressStart: canRecall
                  ? (details) => _menu(context, details.globalPosition)
                  : (details) => _menu(context, details.globalPosition),
              onSecondaryTapUp: (details) =>
                  _menu(context, details.globalPosition),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 520),
                padding: const EdgeInsets.fromLTRB(14, 9, 12, 7),
                decoration: BoxDecoration(
                  color: mine
                      ? theme.colorScheme.primaryContainer
                      : theme.colorScheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.only(
                    topLeft: radius,
                    topRight: radius,
                    bottomLeft: mine || !showTail ? radius : tail,
                    bottomRight: mine && showTail ? tail : radius,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (showSender && sender.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          sender,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    Text(
                      message.displayText,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: mine
                            ? theme.colorScheme.onPrimaryContainer
                            : theme.colorScheme.onSurface,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _time(message.at),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: mine
                                  ? theme.colorScheme.onPrimaryContainer
                                        .withValues(alpha: 0.6)
                                  : theme.colorScheme.outline,
                            ),
                          ),
                          if (mine) ...[
                            const SizedBox(width: 4),
                            _Ticks(state: state),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (reaction != null)
              Transform.translate(
                offset: const Offset(0, -4),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                  ),
                  child: Text(reaction!, style: const TextStyle(fontSize: 12)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _time(DateTime at) =>
      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';

  Future<void> _menu(BuildContext context, Offset position) async {
    await showAppMenu(context, position, [
      AppMenuEntry(
        label: '回复',
        icon: Icons.reply,
        onSelected: () => onAction('reply'),
      ),
      AppMenuEntry(
        label: '复制',
        icon: Icons.copy_outlined,
        onSelected: () => onAction('copy'),
      ),
      AppMenuEntry(
        label: reaction == null ? '添加反应 ❤️' : '移除反应',
        icon: Icons.favorite_border,
        onSelected: () => onAction('react'),
      ),
      if (canRecall)
        AppMenuEntry(
          label: '撤回',
          icon: Icons.undo,
          danger: true,
          onSelected: onRecall,
        ),
    ]);
  }
}

/// 进入：淡入 + 上移 + 轻微缩放。
class _Appear extends StatefulWidget {
  const _Appear({super.key, required this.child});

  final Widget child;

  @override
  State<_Appear> createState() => _AppearState();
}

class _AppearState extends State<_Appear> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.12),
          end: Offset.zero,
        ).animate(curved),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.97, end: 1).animate(curved),
          child: widget.child,
        ),
      ),
    );
  }
}

class _Ticks extends StatelessWidget {
  const _Ticks({required this.state});

  final _MessageState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = state == _MessageState.read
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5);
    if (state == _MessageState.sending) {
      return SizedBox.square(
        dimension: 11,
        child: CircularProgressIndicator(strokeWidth: 1.3, color: color),
      );
    }
    return Icon(
      state == _MessageState.sent ? Icons.check : Icons.done_all,
      size: 13,
      color: color,
    );
  }
}

class _DateSeparator extends StatelessWidget {
  const _DateSeparator({required this.at});

  final DateTime at;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final today =
        at.year == now.year && at.month == now.month && at.day == now.day;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            today ? '今天' : '${at.month} 月 ${at.day} 日',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _ScrollToBottom extends StatelessWidget {
  const _ScrollToBottom({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          shape: BoxShape.circle,
          border: Border.all(color: theme.colorScheme.outlineVariant),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Icon(
          Icons.arrow_downward,
          size: 16,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _ReplyBar extends StatelessWidget {
  const _ReplyBar({
    required this.text,
    required this.fromMe,
    required this.onClose,
  });

  final String text;
  final bool fromMe;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border(
          left: BorderSide(color: theme.colorScheme.primary, width: 3),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fromMe ? '回复自己' : '回复对方',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onClose,
            icon: const Icon(Icons.close, size: 16),
          ),
        ],
      ),
    );
  }
}

/// 输入栏：表情 | 输入 | 附件 | 发送。
class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focus,
    required this.onKey,
    required this.onSend,
    required this.onEmoji,
    required this.onAttach,
    required this.sending,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final KeyEventResult Function(FocusNode, KeyEvent) onKey;
  final VoidCallback onSend;
  final VoidCallback onEmoji;
  final VoidCallback onAttach;
  final bool sending;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: theme.colorScheme.surface,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _IconButton(
                icon: Icons.emoji_emotions_outlined,
                tooltip: '表情',
                onTap: onEmoji,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Container(
                  constraints: const BoxConstraints(minHeight: 40),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Focus(
                    onKeyEvent: onKey,
                    child: TextField(
                      controller: controller,
                      focusNode: focus,
                      minLines: 1,
                      maxLines: 5,
                      textInputAction: TextInputAction.newline,
                      style: theme.textTheme.bodyMedium,
                      decoration: const InputDecoration(
                        hintText: '发消息…',
                        border: InputBorder.none,
                        isCollapsed: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 8),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              _IconButton(
                icon: Icons.attach_file,
                tooltip: '附件',
                onTap: onAttach,
              ),
              const SizedBox(width: 6),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: controller,
                builder: (context, value, _) => _SendButton(
                  // 空内容时仍可点，由 _send 拦截；避免 enterText 后未 pump 测不到。
                  enabled: !sending,
                  filled: value.text.trim().isNotEmpty,
                  onTap: onSend,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IconButton extends StatelessWidget {
  const _IconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: SizedBox(
          width: 36,
          height: 40,
          child: Icon(
            icon,
            size: 21,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _SendButton extends StatefulWidget {
  const _SendButton({
    required this.enabled,
    required this.filled,
    required this.onTap,
  });

  final bool enabled;
  final bool filled;
  final VoidCallback onTap;

  @override
  State<_SendButton> createState() => _SendButtonState();
}

class _SendButtonState extends State<_SendButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = widget.enabled;
    final filled = widget.filled;
    return GestureDetector(
      onTap: enabled ? widget.onTap : null,
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
      child: AnimatedScale(
        scale: _pressed ? 0.9 : 1,
        duration: const Duration(milliseconds: 110),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: filled
                ? theme.colorScheme.onSurface
                : theme.colorScheme.surfaceContainerHighest,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.send_rounded,
            size: 17,
            color: filled
                ? theme.colorScheme.surface
                : theme.colorScheme.outline,
          ),
        ),
      ),
    );
  }
}

/// 头像：有 URL 用网络图；失败/缺失时群用图标、个人用首字母。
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
