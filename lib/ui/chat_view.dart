import 'dart:convert';
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import '../core/chat.dart';
import '../core/models.dart';
import 'app_menu.dart';
import 'model_icons.dart';
import 'backdrop.dart';
import 'window_controls.dart';

/// 首页：对话。参照 Codex 桌面 App —— 纯白、无边框、双层输入卡、居中的空态。
class ChatView extends StatefulWidget {
  const ChatView({super.key, required this.controller});

  final AppController controller;

  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  final _scroll = ScrollController();
  final _composerKey = GlobalKey<_ComposerState>();
  int _lastCount = 0;
  int _lastSignature = 0;
  bool _atBottom = true;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
    _scroll.addListener(_onScroll);
    _lastCount = widget.controller.chat.length;
    _lastSignature = _contentSignature();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final bottom =
        _scroll.position.maxScrollExtent - _scroll.position.pixels < 120;
    if (bottom != _atBottom) setState(() => _atBottom = bottom);
  }

  void _jumpToBottom() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 240),
      curve: const Cubic(0.16, 1, 0.3, 1),
    );
  }

  /// 当前最后一条助手回合的内容长度：思考/正文变长、工具增加都要跟随滚动。
  int _contentSignature() {
    final chat = widget.controller.chat;
    if (chat.isEmpty) return 0;
    final turn = chat.last;
    var total = _lastCount * 100000; // 条数变化也算
    total += turn.text.length;
    for (final part in turn.parts) {
      total += part.text.length;
    }
    total += turn.tools.length * 5000;
    for (final tool in turn.tools) {
      total += (tool.detail?.length ?? 0);
    }
    return total;
  }

  void _onChanged() {
    final count = widget.controller.chat.length;
    final signature = _contentSignature();
    final grew = count > _lastCount || signature > _lastSignature;
    _lastCount = count;
    _lastSignature = signature;
    if (!grew || !_atBottom) return;
    _followToBottom();
  }

  /// 内容变长（思考/正文/工具）时跟随到底部。
  void _followToBottom() {
    void toBottom() {
      if (!mounted || !_scroll.hasClients || !_atBottom) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
      );
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => toBottom());
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final theme = Theme.of(context);

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: pageBackground(context),
          body: Column(
            children: [
              _Header(controller: controller),
              if (controller.lastError != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(32, 0, 32, 8),
                  child: _ErrorLine(
                    message: controller.lastError!,
                    onRetry: controller.refreshAll,
                  ),
                ),
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: hasImageBackdrop(context)
                        ? theme.colorScheme.surface.withValues(
                            alpha: theme.brightness == Brightness.dark
                                ? 0.35
                                : 0.40,
                          )
                        : Colors.transparent,
                  ),
                  child: Column(
                    children: [
                      Expanded(
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: controller.chat.isEmpty
                                  ? _Empty(controller: controller)
                                  : _Turns(
                                      turns: controller.chat,
                                      scroll: _scroll,
                                      onRetry: (taskId) =>
                                          controller.retryTask(taskId),
                                      approvals: controller.interactions
                                          .where(
                                            (item) =>
                                                item.pending && !item.expired,
                                          )
                                          .toList(),
                                      onReply: controller.reply,
                                      onEdit: (text) => _composerKey
                                          .currentState
                                          ?.setDraft(text),
                                    ),
                            ),
                            if (!_atBottom && controller.chat.isNotEmpty)
                              Positioned(
                                right: 40,
                                bottom: 12,
                                child: _ScrollToBottom(onTap: _jumpToBottom),
                              ),
                          ],
                        ),
                      ),
                      _Composer(key: _composerKey, controller: controller),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final narrow = MediaQuery.sizeOf(context).width < 880;
    return SizedBox(
      height: 52,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          narrow ? 14 : 26,
          0,
          useCustomWindowControls ? 4 : (narrow ? 8 : 18),
          0,
        ),
        child: Row(
          children: [
            // 侧栏还在时不需要这里再放一个收起按钮；收起后留一个展开入口。
            if (!narrow && controller.sidebarCollapsed) ...[
              _GhostIcon(
                icon: Icons.vertical_split_outlined,
                tooltip: '展开侧栏',
                onTap: controller.toggleSidebar,
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                controller.activeConversation?.displayTitle ?? '新对话',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
            ),
            const SizedBox(width: 10),
            // 工作区名称 + 权限 + 模型：始终贴着窗口按钮的左边。
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.folder_outlined,
                    size: 13,
                    color: theme.colorScheme.outline,
                  ),
                  const SizedBox(width: 5),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: narrow ? 100 : 200),
                    child: Text(
                      controller.activeWorkspaceName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _AccessModeChip(controller: controller, maxWidth: narrow ? 64 : 92),
            _BackendChip(controller: controller, maxWidth: narrow ? 96 : 170),
            if (useCustomWindowControls)
              const WindowControls(padding: EdgeInsets.zero),
          ],
        ),
      ),
    );
  }
}

/// 顶栏小字下拉：图标 + 文案 + 箭头，无背景，悬停才高亮。
class _HeaderSelector extends StatefulWidget {
  const _HeaderSelector({
    required this.label,
    required this.onTap,
    this.icon,
    this.leading,
    this.tooltip,
    this.maxWidth = 140,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final Widget? leading;
  final String? tooltip;
  final double maxWidth;

  @override
  State<_HeaderSelector> createState() => _HeaderSelectorState();
}

class _HeaderSelectorState extends State<_HeaderSelector> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Tooltip(
      message: widget.tooltip ?? widget.label,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: const EdgeInsets.fromLTRB(6, 5, 4, 5),
            decoration: BoxDecoration(
              color: _hover
                  ? theme.colorScheme.surfaceContainerHigh
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                widget.leading ?? Icon(widget.icon, size: 13, color: color),
                const SizedBox(width: 5),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: widget.maxWidth),
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: color,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(Icons.keyboard_arrow_down, size: 13, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GhostIcon extends StatefulWidget {
  const _GhostIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_GhostIcon> createState() => _GhostIconState();
}

class _GhostIconState extends State<_GhostIcon> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: _hover
                  ? theme.colorScheme.surfaceContainerHigh
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              widget.icon,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorLine extends StatelessWidget {
  const _ErrorLine({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 16, color: theme.colorScheme.error),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: theme.textTheme.bodySmall)),
          TextButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 空态：小 logo + 大字 + 靠底部的建议行（Codex 同构）
// ---------------------------------------------------------------------------

class _Empty extends StatelessWidget {
  const _Empty({required this.controller});

  final AppController controller;

  static const _suggestions = [
    (Icons.mail_outline, '今天的课和截止事项有哪些？', Color(0xFFD93025)),
    (Icons.task_alt, '这个周末有什么值得报名的比赛？', Color(0xFF1A73E8)),
    (Icons.calendar_today_outlined, '下午三点提醒我去取快递', Color(0xFF188038)),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 672),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 0, 32, 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.hub_outlined,
                size: 40,
                color: theme.colorScheme.onSurface,
              ),
              const SizedBox(height: 22),
              Text(
                '今天想做什么？',
                textAlign: TextAlign.center,
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w500,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 90),
              for (final (icon, text, color) in _suggestions)
                _SuggestionRow(
                  icon: icon,
                  color: color,
                  text: text,
                  onTap: () => controller.sendChat(text),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SuggestionRow extends StatefulWidget {
  const _SuggestionRow({
    required this.icon,
    required this.color,
    required this.text,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String text;
  final VoidCallback onTap;

  @override
  State<_SuggestionRow> createState() => _SuggestionRowState();
}

class _SuggestionRowState extends State<_SuggestionRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          decoration: BoxDecoration(
            color: _hover
                ? theme.colorScheme.surfaceContainerHigh
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(widget.icon, size: 18, color: widget.color),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  widget.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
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
// 消息
// ---------------------------------------------------------------------------

class _Turns extends StatelessWidget {
  const _Turns({
    required this.turns,
    required this.scroll,
    required this.onRetry,
    required this.approvals,
    required this.onReply,
    required this.onEdit,
  });

  final List<ChatTurn> turns;
  final ScrollController scroll;
  final void Function(int taskId) onRetry;
  final List<Interaction> approvals;
  final Future<bool> Function(String id, dynamic response) onReply;
  final void Function(String text) onEdit;

  @override
  Widget build(BuildContext context) {
    // 审批卡片挂在最后一条助手回合下面；没有助手回合就不显示。
    final anchor = turns.lastIndexWhere(
      (turn) => turn.role == ChatRole.assistant,
    );
    return ListView.builder(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(32, 8, 32, 24),
      itemCount: turns.length,
      itemBuilder: (context, index) {
        final turn = turns[index];
        // 优先按 task_id 精确归属；旧记录没有 task_id 时落到最后一条助手回合。
        final mine = approvals
            .where((item) => item.taskId != null && item.taskId == turn.taskId)
            .toList();
        final orphans = index == anchor
            ? approvals.where((item) => item.taskId == null).toList()
            : const <Interaction>[];
        final cards = mine.isNotEmpty || orphans.isNotEmpty
            ? _ApprovalCards(approvals: [...mine, ...orphans], onReply: onReply)
            : null;
        return RepaintBoundary(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 672),
              // 撑满内容列：否则用户气泡所在 Column 会缩到内容宽度，
              // 再被外层 Center 居中（看起来就像居中而不是靠右）。
              child: SizedBox(
                width: double.infinity,
                child: _FadeSlideIn(
                  key: ValueKey('${turn.at}-$index'),
                  child: Column(
                    // 撑满内容列，用户气泡才能靠右。
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _TurnView(
                        turn: turn,
                        onRetry: turn.taskId != null && turn.failed
                            ? () => onRetry(turn.taskId!)
                            : null,
                        onEdit: () => onEdit(turn.text),
                      ),
                      ?cards,
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FadeSlideIn extends StatefulWidget {
  const _FadeSlideIn({super.key, required this.child});

  final Widget child;

  @override
  State<_FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<_FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(
      parent: _controller,
      curve: const Cubic(0.16, 1, 0.3, 1),
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.02),
          end: Offset.zero,
        ).animate(curved),
        child: widget.child,
      ),
    );
  }
}

class _TurnView extends StatefulWidget {
  const _TurnView({required this.turn, this.onRetry, this.onEdit});

  final ChatTurn turn;
  final VoidCallback? onRetry;
  final VoidCallback? onEdit;

  @override
  State<_TurnView> createState() => _TurnViewState();
}

class _TurnViewState extends State<_TurnView> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final turn = widget.turn;
    final theme = Theme.of(context);

    if (turn.role == ChatRole.user) {
      return MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                constraints: const BoxConstraints(maxWidth: 517),
                padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: SelectableText(
                  turn.text,
                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
                ),
              ),
              const SizedBox(height: 4),
              AnimatedOpacity(
                opacity: _hover ? 1 : 0,
                duration: const Duration(milliseconds: 140),
                child: IgnorePointer(
                  ignoring: !_hover,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _ActionButton(
                        icon: Icons.copy_outlined,
                        tooltip: '复制',
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: turn.text));
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              const SnackBar(content: Text('已复制')),
                            );
                        },
                      ),
                      if (widget.onEdit != null)
                        _ActionButton(
                          icon: Icons.edit_outlined,
                          tooltip: '编辑并重新发送',
                          onTap: widget.onEdit!,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (turn.running) _Running(turn: turn),
            if (turn.tools.isNotEmpty) _ToolChips(tools: turn.tools),
            // 按事件顺序交错：思考 → 正文 → 思考 → 正文 …
            for (var i = 0; i < turn.parts.length; i++)
              if (turn.parts[i].kind == TurnPartKind.thinking &&
                  turn.parts[i].text.isNotEmpty)
                _ThinkingBlock(
                  text: turn.parts[i].text,
                  active: turn.running && i == turn.parts.length - 1,
                )
              else if (turn.parts[i].kind == TurnPartKind.answer &&
                  turn.parts[i].text.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SelectionArea(
                    child: GptMarkdown(
                      turn.parts[i].text,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontSize: 16,
                        height: 1.5,
                      ),
                      followLinkColor: true,
                      onCodeCopy: (code) {
                        Clipboard.setData(ClipboardData(text: code));
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            const SnackBar(content: Text('代码已复制')),
                          );
                      },
                    ),
                  ),
                ),
            _MetaRow(turn: turn, showActions: _hover, onRetry: widget.onRetry),
          ],
        ),
      ),
    );
  }
}

/// 元信息 + 悬停工具条（Codex：28×28、间距 8、140ms 淡入）。
class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.turn, required this.showActions, this.onRetry});

  final ChatTurn turn;
  final bool showActions;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (turn.running || turn.taskId == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Text(
            '#${turn.taskId} · ${turn.status?.label ?? ''}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 8),
          AnimatedOpacity(
            opacity: showActions ? 1 : 0,
            duration: const Duration(milliseconds: 140),
            child: IgnorePointer(
              ignoring: !showActions,
              child: Row(
                children: [
                  _ActionButton(
                    icon: Icons.copy_outlined,
                    tooltip: '复制全文',
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: turn.text));
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(const SnackBar(content: Text('已复制')));
                    },
                  ),
                  if (onRetry != null)
                    _ActionButton(
                      icon: Icons.refresh,
                      tooltip: '重试这个任务',
                      onTap: onRetry!,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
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
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: SizedBox(
          width: 28,
          height: 28,
          child: Icon(
            icon,
            size: 15,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _Running extends StatefulWidget {
  const _Running({required this.turn});

  final ChatTurn turn;

  @override
  State<_Running> createState() => _RunningState();
}

class _RunningState extends State<_Running>
    with SingleTickerProviderStateMixin {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(
      const Duration(seconds: 1),
      (_) => mounted ? setState(() {}) : null,
    );
  }

  String _elapsed() {
    final seconds =
        (DateTime.now().millisecondsSinceEpoch - widget.turn.at) ~/ 1000;
    if (seconds < 60) return '${seconds}s';
    return '${seconds ~/ 60}m${seconds % 60}s';
  }

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _tick?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          FadeTransition(
            opacity: Tween<double>(
              begin: 0.35,
              end: 1,
            ).animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)),
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            widget.turn.status == TaskStatus.queued
                ? '排队中'
                : '运行中 · ${_elapsed()}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 输入卡：浅灰光晕 + 上下文芯片 + 白色输入区（Codex 桌面 App 结构）
// ---------------------------------------------------------------------------

class _Composer extends StatefulWidget {
  const _Composer({super.key, required this.controller});

  final AppController controller;

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  bool _focused = false;
  bool _hasText = false;
  int _historyIndex = -1;
  String _draft = '';

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() => _focused = _focus.hasFocus));
    _text.addListener(() {
      final has = _text.text.trim().isNotEmpty;
      if (has != _hasText) setState(() => _hasText = has);
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// 由「编辑并重发」调用：把内容放回输入框并聚焦。
  void setDraft(String text) {
    _text.text = text;
    _text.selection = TextSelection.collapsed(offset: text.length);
    _historyIndex = -1;
    _draft = '';
    _focus.requestFocus();
  }

  void _send() {
    final value = _text.text.trim();
    if (value.isEmpty) return;
    _text.clear();
    _historyIndex = -1;
    _draft = '';
    widget.controller.sendChat(value);
    _focus.requestFocus();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;

    final isEnter =
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter;
    if (isEnter) {
      if (HardwareKeyboard.instance.isShiftPressed) {
        return KeyEventResult.ignored;
      }
      _send();
      return KeyEventResult.handled;
    }

    // Esc：有文字先清空；没有文字就取消正在跑的那一条（Codex 语义）。
    if (key == LogicalKeyboardKey.escape) {
      if (_text.text.isNotEmpty) {
        _text.clear();
      } else {
        widget.controller.cancelRunning();
      }
      return KeyEventResult.handled;
    }

    // ↑/↓：调用历史输入（TUI 同款行为）。
    if (key == LogicalKeyboardKey.arrowUp) return _history(-1);
    if (key == LogicalKeyboardKey.arrowDown) return _history(1);

    return KeyEventResult.ignored;
  }

  KeyEventResult _history(int step) {
    final items = widget.controller.promptHistory;
    if (items.isEmpty) return KeyEventResult.ignored;
    if (_historyIndex == -1 && step > 0) return KeyEventResult.handled;
    if (_historyIndex == -1) _draft = _text.text;
    final next = _historyIndex + step;
    if (next < -1 || next >= items.length) return KeyEventResult.handled;
    _historyIndex = next;
    if (next == -1) {
      _text.text = _draft;
    } else {
      _text.text = items[next];
    }
    _text.selection = TextSelection.collapsed(offset: _text.text.length);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final running = widget.controller.chat.any((turn) => turn.running);
    final narrow = MediaQuery.sizeOf(context).width < 880;
    final available = MediaQuery.sizeOf(context).width - (narrow ? 24 : 64);
    // 空着且没聚焦时窄一点；点进去或开始打字后拉宽。
    final expanded = _focused || _hasText || narrow;
    final width = expanded
        ? (available < 672 ? available : 672.0)
        : (available < 430 ? available : 430.0);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        narrow ? 12 : 32,
        4,
        narrow ? 12 : 32,
        narrow ? 10 : 22,
      ),
      child: Center(
        child: AnimatedContainer(
          key: const ValueKey('composer'),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          width: width,
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: hasImageBackdrop(context)
                ? theme.colorScheme.surface.withValues(
                    alpha: theme.brightness == Brightness.dark ? 0.22 : 0.28,
                  )
                : theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: _focused
                  ? theme.colorScheme.outline.withValues(alpha: 0.32)
                  : hasImageBackdrop(context)
                  ? theme.colorScheme.outlineVariant.withValues(alpha: 0.55)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _RoundGhost(icon: Icons.add, tooltip: '附件（待接入）', onTap: () {}),
              const SizedBox(width: 4),
              Expanded(
                child: Focus(
                  onKeyEvent: _onKey,
                  child: TextField(
                    controller: _text,
                    focusNode: _focus,
                    minLines: 1,
                    maxLines: 8,
                    textInputAction: TextInputAction.newline,
                    style: theme.textTheme.titleMedium?.copyWith(
                      height: 1.4,
                      fontWeight: FontWeight.w400,
                    ),
                    decoration: InputDecoration(
                      hintText: '想做什么？',
                      hintStyle: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.outlineVariant,
                        fontWeight: FontWeight.w400,
                      ),
                      border: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 7,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              if (running)
                _StopButton(onTap: widget.controller.cancelRunning)
              else
                _SendButton(enabled: _hasText, onTap: _send),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundGhost extends StatefulWidget {
  const _RoundGhost({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_RoundGhost> createState() => _RoundGhostState();
}

class _RoundGhostState extends State<_RoundGhost> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: _hover
                  ? theme.colorScheme.surfaceContainerHigh
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              widget.icon,
              size: 19,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

/// 黑色圆形发送键；按下缩放。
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
        scale: _pressed ? 0.92 : 1,
        duration: const Duration(milliseconds: 110),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: enabled
                ? theme.colorScheme.onSurface
                : Color.alphaBlend(
                    theme.colorScheme.onSurface.withValues(alpha: 0.22),
                    theme.colorScheme.surface,
                  ),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.arrow_upward,
            size: 17,
            color: enabled
                ? theme.colorScheme.surface
                : theme.colorScheme.surfaceContainerHighest,
          ),
        ),
      ),
    );
  }
}

/// 「回到底部」：长对话滚上去后浮出（Codex 同款行为）。
class _ScrollToBottom extends StatefulWidget {
  const _ScrollToBottom({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_ScrollToBottom> createState() => _ScrollToBottomState();
}

class _ScrollToBottomState extends State<_ScrollToBottom> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            shape: BoxShape.circle,
            border: Border.all(color: theme.colorScheme.outlineVariant),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: _hover ? 0.10 : 0.06),
                blurRadius: 10,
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
      ),
    );
  }
}

/// 运行中的「停止」键：Codex 会把发送键换成方块。
class _StopButton extends StatefulWidget {
  const _StopButton({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_StopButton> createState() => _StopButtonState();
}

class _StopButtonState extends State<_StopButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: '停止当前任务（Esc）',
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onTap();
        },
        child: AnimatedScale(
          scale: _pressed ? 0.92 : 1,
          duration: const Duration(milliseconds: 110),
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurface,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.stop_rounded,
              size: 18,
              color: theme.colorScheme.surface,
            ),
          ),
        ),
      ),
    );
  }
}

/// 对话流里的审批卡片（Codex 的 approval 就在对话里）。
class _ApprovalCards extends StatelessWidget {
  const _ApprovalCards({required this.approvals, required this.onReply});

  final List<Interaction> approvals;
  final Future<bool> Function(String id, dynamic response) onReply;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in approvals)
          _ApprovalCard(item: item, onReply: onReply),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _ApprovalCard extends StatefulWidget {
  const _ApprovalCard({required this.item, required this.onReply});

  final Interaction item;
  final Future<bool> Function(String id, dynamic response) onReply;

  @override
  State<_ApprovalCard> createState() => _ApprovalCardState();
}

class _ApprovalCardState extends State<_ApprovalCard> {
  bool _sending = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = widget.item;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                item.method.contains('approval')
                    ? Icons.verified_user_outlined
                    : Icons.help_outline,
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Text(
                item.method.contains('approval') ? '需要你确认' : '需要你回答',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              if (item.expiresAt > 0)
                Text(
                  '截止 ${_clock(item.expiresAt)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          SelectableText(
            item.body,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.55),
          ),
          if (item.options.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in item.options)
                  FilledButton.tonal(
                    onPressed: _sending ? null : () => _reply(option),
                    child: Text(_label(option)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _reply(dynamic option) async {
    setState(() => _sending = true);
    final ok = await widget.onReply(widget.item.id, option);
    if (!mounted) return;
    setState(() => _sending = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(ok ? '已提交' : '提交失败（可能已过期）')));
  }

  String _label(dynamic option) {
    if (option is String) return option;
    if (option is Map) {
      for (final key in const ['label', 'title', 'name', 'decision', 'value']) {
        final value = option[key];
        if (value is String && value.isNotEmpty) return value;
      }
    }
    return jsonEncode(option);
  }

  String _clock(int epochSeconds) {
    final local = DateTime.fromMillisecondsSinceEpoch(epochSeconds * 1000)
        .toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${local.month}-${two(local.day)} ${two(local.hour)}:${two(local.minute)}';
  }
}

/// 底座选择（Codex 的模型选择器）：来源是 `backends.list`。
class _BackendChip extends StatelessWidget {
  const _BackendChip({required this.controller, this.maxWidth = 170});

  final AppController controller;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final active = controller.activeModelLabel;
    final label = active == null || active.isEmpty ? '模型' : active;
    return Builder(
      builder: (context) => _HeaderSelector(
        tooltip: '模型',
        maxWidth: maxWidth,
        leading: active == null || active.isEmpty
            ? const Icon(Icons.auto_awesome_outlined, size: 13)
            : ModelBrandIcon(model: active, size: 13),
        label: label,
        onTap: () => _open(context),
      ),
    );
  }

  Future<void> _open(BuildContext context) async {
    // 每次打开都重新拉一次，后端新增/切换模型后不用重启客户端。
    await controller.loadBackends();
    if (!context.mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    final position = box == null
        ? Offset.zero
        : box.localToGlobal(Offset(0, box.size.height + 4));
    final selected = controller.activeModelLabel?.trim() ?? '';
    final entries = <AppMenuEntry>[];
    final seen = <String>{};
    // 只列真实可选的模型；没报出模型的后端（codex 当前就是）不占位。
    for (final item in controller.backends) {
      if (item.models.isEmpty) continue;
      for (final model in item.models) {
        if (model.trim().isEmpty || !seen.add(model)) continue;
        entries.add(
          AppMenuEntry(
            label: model,
            leading: ModelBrandIcon(model: model, size: 15),
            selected: selected == model,
            onSelected: () => controller.selectBackend(item.id, model: model),
          ),
        );
      }
    }
    if (entries.isEmpty) {
      // 所有后端都没有模型清单：只保留当前在用的底座，不把未启用的列出来。
      final active = controller.activeBackend;
      for (final item in controller.backends) {
        if (item.id != active) continue;
        entries.add(
          AppMenuEntry(
            label: item.label,
            leading: ModelBrandIcon(
              model: '${item.id} ${item.label}',
              size: 15,
            ),
            selected: true,
            onSelected: () => controller.selectBackend(item.id),
          ),
        );
      }
    }
    await showAppMenu(context, position, entries);
  }
}

/// 工具调用：同名工具合并成一个小胶囊（`bash ×5`），点开看每次的详情。
class _ToolChips extends StatelessWidget {
  const _ToolChips({required this.tools});

  final List<ToolCall> tools;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final groups = <String, List<ToolCall>>{};
    for (final tool in tools) {
      groups.putIfAbsent(tool.name, () => []).add(tool);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final entry in groups.entries)
            _ToolChip(name: entry.key, calls: entry.value, theme: theme),
        ],
      ),
    );
  }
}

class _ToolChip extends StatelessWidget {
  const _ToolChip({
    required this.name,
    required this.calls,
    required this.theme,
  });

  final String name;
  final List<ToolCall> calls;
  final ThemeData theme;

  bool get _running => calls.any((call) => call.running);

  @override
  Widget build(BuildContext context) {
    final count = calls.length;
    return Tooltip(
      message: count > 1 ? '$name ×$count（点击看详情）' : '点击看调用详情',
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _showDetails(context),
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_running)
                SizedBox.square(
                  dimension: 11,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.4,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              else
                Icon(
                  Icons.check,
                  size: 13,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              const SizedBox(width: 6),
              Text(
                count > 1 ? '$name ×$count' : name,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showDetails(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (context) {
        final t = Theme.of(context);
        return AlertDialog(
          title: Text(calls.length > 1 ? '$name ×${calls.length}' : name),
          content: SizedBox(
            width: 460,
            height: 320,
            child: ListView.separated(
              itemCount: calls.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final call = calls[index];
                return Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: t.colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            call.running
                                ? Icons.pending_outlined
                                : Icons.check_circle_outline,
                            size: 14,
                            color: call.running
                                ? t.colorScheme.primary
                                : t.colorScheme.outline,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            call.running
                                ? '第 ${index + 1} 次 · 运行中'
                                : '第 ${index + 1} 次',
                            style: t.textTheme.labelSmall?.copyWith(
                              color: t.colorScheme.outline,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      SelectableText(
                        (call.detail ?? '').trim().isEmpty
                            ? '没有返回详情'
                            : call.detail!,
                        style: t.textTheme.bodySmall?.copyWith(
                          height: 1.5,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('关闭'),
            ),
          ],
        );
      },
    );
  }
}

/// 思考过程：运行中默认展开，结束后自动折叠；仍可手动点开。
class _ThinkingBlock extends StatefulWidget {
  const _ThinkingBlock({required this.text, required this.active});

  final String text;

  /// 对应助手回合仍在跑：展开；转为 false 时自动收起。
  final bool active;

  @override
  State<_ThinkingBlock> createState() => _ThinkingBlockState();
}

class _ThinkingBlockState extends State<_ThinkingBlock> {
  late bool _open = widget.active;

  @override
  void didUpdateWidget(covariant _ThinkingBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      // 思考/任务结束：自动折叠。
      if (_open) setState(() => _open = false);
    } else if (!oldWidget.active && widget.active) {
      if (!_open) setState(() => _open = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _open ? Icons.expand_more : Icons.chevron_right,
                    size: 15,
                    color: theme.colorScheme.outline,
                  ),
                  const SizedBox(width: 2),
                  Text(
                    widget.active
                        ? '正在思考 · ${widget.text.length} 字'
                        : '思考过程 · ${widget.text.length} 字',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topLeft,
            child: _open
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(2, 6, 0, 2),
                    child: SelectableText(
                      widget.text,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.6,
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

/// 原生权限选项（Codex：read-only / workspace-write / full-access）。
/// 后端没声明选项时不显示。
class _AccessModeChip extends StatelessWidget {
  const _AccessModeChip({required this.controller, this.maxWidth = 92});

  final AppController controller;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final options = controller.accessModeOptions;
    if (options.isEmpty) return const SizedBox.shrink();
    final selectedId = controller.selectedAccessMode;
    AccessModeOption? selected;
    for (final item in options) {
      if (item.id == selectedId) selected = item;
    }
    return Builder(
      builder: (context) => _HeaderSelector(
        tooltip: '权限',
        maxWidth: maxWidth,
        icon: Icons.shield_outlined,
        label: selected?.label ?? '权限',
        onTap: () => _open(context),
      ),
    );
  }

  Future<void> _open(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    final position = box == null
        ? Offset.zero
        : box.localToGlobal(Offset(0, box.size.height + 4));
    await showAppMenu(context, position, [
      for (final option in controller.accessModeOptions)
        AppMenuEntry(
          label: option.label,
          selected: controller.selectedAccessMode == option.id,
          onSelected: () => controller.setAccessMode(option.id),
        ),
    ]);
  }
}
