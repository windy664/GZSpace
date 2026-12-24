import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_menu.dart';
import 'social_models.dart';

/// 社交聊天（演示版）：TG / WhatsApp 风格的会话列表 + 消息流。
///
/// 纯前端 demo：假数据、本地发送、模拟对方回复。
class SocialChatPage extends StatefulWidget {
  const SocialChatPage({super.key});

  @override
  State<SocialChatPage> createState() => _SocialChatPageState();
}

class _SocialChatPageState extends State<SocialChatPage> {
  late final List<SocialContact> _contacts = demoContacts();
  final _drafts = <String, String>{};
  int _selected = 0;
  bool _typing = false;
  bool _narrowThread = false;

  SocialContact get _current => _contacts[_selected];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 880;
          final thread = _Thread(
            key: ValueKey(_current.id),
            contact: _current,
            typing: _typing,
            draft: _drafts[_current.id] ?? '',
            onDraftChanged: (text) => _drafts[_current.id] = text,
            onSend: _send,
            onBack: wide ? null : () => setState(() => _narrowThread = false),
          );
          if (wide) {
            return Row(
              children: [
                SizedBox(
                  width: 280,
                  child: _ContactList(
                    contacts: _contacts,
                    selected: _selected,
                    onSelect: _select,
                  ),
                ),
                VerticalDivider(
                  width: 1,
                  color: theme.colorScheme.outlineVariant,
                ),
                Expanded(child: thread),
              ],
            );
          }
          if (_narrowThread) return thread;
          return _ContactList(
            contacts: _contacts,
            selected: _selected,
            onSelect: (index) {
              _select(index);
              setState(() => _narrowThread = true);
            },
          );
        },
      ),
    );
  }

  void _select(int index) {
    setState(() {
      _selected = index;
      _contacts[index].unread = 0;
    });
  }

  /// 发送：发送中 → 已送达 → 已读；1.2s 后对方「正在输入」，2.4s 回复。
  void _send(String text, {String? replyTo}) {
    final message = SocialMessage(
      id: 'me-${DateTime.now().microsecondsSinceEpoch}',
      text: text,
      fromMe: true,
      at: DateTime.now(),
      state: MessageState.sending,
      replyTo: replyTo,
    );
    setState(() => _current.messages.add(message));

    Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      setState(() => message.state = MessageState.sent);
    });
    Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      setState(() => message.state = MessageState.read);
    });
    Timer(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      setState(() => _typing = true);
    });
    Timer(const Duration(milliseconds: 2400), () {
      if (!mounted) return;
      setState(() {
        _typing = false;
        _current.messages.add(
          SocialMessage(
            id: 'reply-${DateTime.now().microsecondsSinceEpoch}',
            text: '收到～（演示回复）',
            fromMe: false,
            at: DateTime.now(),
          ),
        );
      });
    });
  }
}

// ---------------------------------------------------------------------------
// 会话列表
// ---------------------------------------------------------------------------

class _ContactList extends StatelessWidget {
  const _ContactList({
    required this.contacts,
    required this.selected,
    required this.onSelect,
  });

  final List<SocialContact> contacts;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: theme.colorScheme.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 52,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Text(
                    '聊天',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              itemCount: contacts.length,
              itemBuilder: (context, index) => _ContactRow(
                contact: contacts[index],
                selected: index == selected,
                onTap: () => onSelect(index),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactRow extends StatefulWidget {
  const _ContactRow({
    required this.contact,
    required this.selected,
    required this.onTap,
  });

  final SocialContact contact;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ContactRow> createState() => _ContactRowState();
}

class _ContactRowState extends State<_ContactRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final contact = widget.contact;
    final last = contact.messages.isEmpty ? null : contact.messages.last;
    final preview = contact.subtitle.isNotEmpty
        ? contact.subtitle
        : (last?.text ?? '');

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
              _Avatar(contact: contact),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            contact.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (last != null)
                          Text(
                            _clock(last.at),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: contact.unread > 0
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.outline,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (contact.unread > 0)
                          Container(
                            margin: const EdgeInsets.only(left: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${contact.unread}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onPrimary,
                              ),
                            ),
                          ),
                      ],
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

class _Avatar extends StatelessWidget {
  const _Avatar({required this.contact, this.size = 38});

  final SocialContact contact;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: contact.group
                ? theme.colorScheme.secondaryContainer
                : theme.colorScheme.primaryContainer,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: contact.group
              ? Icon(
                  Icons.groups_2_outlined,
                  size: size * 0.5,
                  color: theme.colorScheme.onSecondaryContainer,
                )
              : Text(
                  contact.initial,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
        ),
        if (contact.online)
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(
                color: const Color(0xFF22C55E),
                shape: BoxShape.circle,
                border: Border.all(color: theme.colorScheme.surface, width: 2),
              ),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 消息流
// ---------------------------------------------------------------------------

class _Thread extends StatefulWidget {
  const _Thread({
    super.key,
    required this.contact,
    required this.typing,
    required this.draft,
    required this.onDraftChanged,
    required this.onSend,
    this.onBack,
  });

  final SocialContact contact;
  final bool typing;
  final String draft;
  final ValueChanged<String> onDraftChanged;
  final void Function(String text, {String? replyTo}) onSend;
  final VoidCallback? onBack;

  @override
  State<_Thread> createState() => _ThreadState();
}

class _ThreadState extends State<_Thread> {
  final _scroll = ScrollController();
  late final TextEditingController _input = TextEditingController(
    text: widget.draft,
  );
  final _focus = FocusNode();
  int _lastCount = 0;
  bool _atBottom = true;
  SocialMessage? _reply;

  @override
  void initState() {
    super.initState();
    _lastCount = widget.contact.messages.length;
    _input.addListener(() => widget.onDraftChanged(_input.text));
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToBottom());
  }

  @override
  void didUpdateWidget(covariant _Thread oldWidget) {
    super.didUpdateWidget(oldWidget);
    final count = widget.contact.messages.length;
    if (count != _lastCount || widget.typing != oldWidget.typing) {
      _lastCount = count;
      WidgetsBinding.instance.addPostFrameCallback((_) => _animateToBottom());
    }
  }

  @override
  void dispose() {
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final bottom =
        _scroll.position.maxScrollExtent - _scroll.position.pixels < 80;
    if (bottom != _atBottom) setState(() => _atBottom = bottom);
  }

  void _jumpToBottom() {
    if (!_scroll.hasClients) return;
    _scroll.jumpTo(_scroll.position.maxScrollExtent);
  }

  void _animateToBottom() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    final replyTo = _reply?.text;
    _input.clear();
    setState(() => _reply = null);
    widget.onSend(text, replyTo: replyTo);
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
    _send();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final contact = widget.contact;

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
                _Avatar(contact: contact, size: 34),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      contact.name,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      contact.group ? '群聊' : (contact.online ? '在线' : '离线'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: contact.online
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outline,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Icon(
                  Icons.more_horiz,
                  color: theme.colorScheme.onSurfaceVariant,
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
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  itemCount: contact.messages.length + (widget.typing ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index >= contact.messages.length) {
                      return const KeyedSubtree(
                        key: ValueKey('social-typing'),
                        child: _TypingIndicator(),
                      );
                    }
                    final message = contact.messages[index];
                    final previous = index == 0
                        ? null
                        : contact.messages[index - 1];
                    final showDate =
                        previous == null || !_sameDay(previous.at, message.at);
                    return Column(
                      key: ValueKey(message.id),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (showDate) _DateSeparator(at: message.at),
                        _Bubble(
                          message: message,
                          showTail:
                              previous == null ||
                              previous.fromMe != message.fromMe,
                          onAction: (action, position) =>
                              _bubbleAction(context, message, action, position),
                        ),
                      ],
                    );
                  },
                ),
              ),
              if (!_atBottom)
                Positioned(
                  right: 20,
                  bottom: 12,
                  child: _ScrollToBottom(onTap: _animateToBottom),
                ),
            ],
          ),
        ),
        if (_reply != null)
          _ReplyBar(
            message: _reply!,
            onClose: () {
              setState(() => _reply = null);
            },
          ),
        _Composer(
          controller: _input,
          focus: _focus,
          onKey: _onKey,
          onSend: _send,
          onEmoji: () => _pickEmoji(context),
          onAttach: () => _attach(context),
        ),
      ],
    );
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  void _bubbleAction(
    BuildContext context,
    SocialMessage message,
    String action,
    Offset position,
  ) {
    switch (action) {
      case 'reply':
        setState(() => _reply = message);
        _focus.requestFocus();
      case 'copy':
        Clipboard.setData(ClipboardData(text: message.text));
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('已复制')));
      case 'delete':
        setState(() => widget.contact.messages.remove(message));
      case 'react':
        setState(() {
          message.reaction = message.reaction == '❤️' ? null : '❤️';
        });
    }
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
    final selection = _input.selection;
    final text = _input.text;
    final offset = selection.isValid ? selection.start : text.length;
    _input.text = text.substring(0, offset) + picked + text.substring(offset);
    _input.selection = TextSelection.collapsed(offset: offset + picked.length);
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
    required this.showTail,
    required this.onAction,
  });

  final SocialMessage message;
  final bool showTail;
  final void Function(String action, Offset position) onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mine = message.fromMe;
    const radius = Radius.circular(18);
    const tail = Radius.circular(4);

    return _Appear(
      key: ValueKey(message.id),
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
              onDoubleTap: () => onAction('react', Offset.zero),
              onLongPressStart: (details) =>
                  _menu(context, details.globalPosition),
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
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (message.replyTo != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface.withValues(
                            alpha: 0.5,
                          ),
                          borderRadius: BorderRadius.circular(8),
                          border: Border(
                            left: BorderSide(
                              color: theme.colorScheme.primary,
                              width: 2,
                            ),
                          ),
                        ),
                        child: Text(
                          message.replyTo!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    Text(
                      message.text,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: mine
                            ? theme.colorScheme.onPrimaryContainer
                            : theme.colorScheme.onSurface,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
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
                          _Ticks(state: message.state),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (message.reaction != null)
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
                  child: Text(
                    message.reaction!,
                    style: const TextStyle(fontSize: 12),
                  ),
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
        onSelected: () => onAction('reply', position),
      ),
      AppMenuEntry(
        label: '复制',
        icon: Icons.copy_outlined,
        onSelected: () => onAction('copy', position),
      ),
      AppMenuEntry(
        label: message.reaction == null ? '添加反应 ❤️' : '移除反应',
        icon: Icons.favorite_border,
        onSelected: () => onAction('react', position),
      ),
      AppMenuEntry(
        label: '删除',
        icon: Icons.delete_outline,
        danger: true,
        onSelected: () => onAction('delete', position),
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

  final MessageState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = state == MessageState.read
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5);
    if (state == MessageState.sending) {
      return SizedBox.square(
        dimension: 11,
        child: CircularProgressIndicator(strokeWidth: 1.3, color: color),
      );
    }
    return Icon(
      state == MessageState.sent ? Icons.check : Icons.done_all,
      size: 13,
      color: color,
    );
  }
}

class _TypingIndicator extends StatelessWidget {
  const _TypingIndicator();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 6, right: 120),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(18),
          ),
          child: const _Dots(),
        ),
      ),
    );
  }
}

class _Dots extends StatefulWidget {
  const _Dots();

  @override
  State<_Dots> createState() => _DotsState();
}

class _DotsState extends State<_Dots> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < 3; index++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Opacity(
                  opacity: _opacity(index),
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurfaceVariant,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  double _opacity(int index) {
    final phase = (_c.value + index * 0.2) % 1;
    final wave = (phase < 0.5 ? phase : 1 - phase) * 2;
    return 0.3 + wave * 0.7;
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
  const _ReplyBar({required this.message, required this.onClose});

  final SocialMessage message;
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
                  message.fromMe ? '回复自己' : '回复对方',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
                Text(
                  message.text,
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

/// 输入栏：表情 | 输入 | 附件 | 发送（与消息列同宽对齐）。
class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focus,
    required this.onKey,
    required this.onSend,
    required this.onEmoji,
    required this.onAttach,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final KeyEventResult Function(FocusNode, KeyEvent) onKey;
  final VoidCallback onSend;
  final VoidCallback onEmoji;
  final VoidCallback onAttach;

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
                  enabled: value.text.trim().isNotEmpty,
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
  const _SendButton({required this.enabled, required this.onTap});

  final bool enabled;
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
    return GestureDetector(
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: enabled
          ? (_) {
              setState(() => _pressed = false);
              widget.onTap();
            }
          : null,
      child: AnimatedScale(
        scale: _pressed ? 0.9 : 1,
        duration: const Duration(milliseconds: 110),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: enabled
                ? theme.colorScheme.onSurface
                : theme.colorScheme.surfaceContainerHighest,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.send_rounded,
            size: 17,
            color: enabled
                ? theme.colorScheme.surface
                : theme.colorScheme.outline,
          ),
        ),
      ),
    );
  }
}
