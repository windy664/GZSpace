import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import '../core/chat.dart';
import 'app_menu.dart';
import 'backdrop.dart';

/// 会话历史栏，对齐 Codex：标题行 + 搜索、New chat、工作区、最近。
class ConversationList extends StatefulWidget {
  const ConversationList({super.key, required this.controller});

  final AppController controller;

  @override
  State<ConversationList> createState() => _ConversationListState();
}

class _ConversationListState extends State<ConversationList> {
  bool _searching = false;
  String _query = '';
  bool _workspacesCollapsed = false;
  final _collapsed = <String>{};
  String? _editWorkspaceId;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = widget.controller;
    final query = _query.trim().toLowerCase();
    final active = controller.activeConversation;

    bool matches(Conversation item) =>
        query.isEmpty || item.displayTitle.toLowerCase().contains(query);

    // 分组：默认工作区在前，其后是用户新建的。
    final sections = <({Workspace workspace, List<Conversation> items})>[];
    for (final workspace in controller.workspaces) {
      final items = controller
          .conversationsIn(workspace.id)
          .where(matches)
          .toList();
      sections.add((workspace: workspace, items: items));
    }
    final searching = query.isNotEmpty;
    final groupCollapsed = _workspacesCollapsed && !searching;
    final hasMatches = sections.any((section) => section.items.isNotEmpty);

    return Container(
      color: glassBackground(
        context,
        theme.colorScheme.surfaceContainerLow,
        alpha: 0.88,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 46,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 6, 0),
              child: Row(
                children: [
                  Text(
                    'GZSpace',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.keyboard_arrow_down,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const Spacer(),
                  _MiniIcon(
                    icon: Icons.search,
                    tooltip: '搜索会话',
                    onTap: () {
                      setState(() {
                        _searching = !_searching;
                        if (!_searching) {
                          _query = '';
                          _search.clear();
                        }
                      });
                    },
                  ),
                  _MiniIcon(
                    icon: Icons.vertical_split_outlined,
                    tooltip: '收起侧栏',
                    onTap: controller.toggleSidebar,
                  ),
                ],
              ),
            ),
          ),
          if (_searching)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
              child: TextField(
                controller: _search,
                autofocus: true,
                onChanged: (value) => setState(() => _query = value),
                style: theme.textTheme.bodySmall,
                decoration: InputDecoration(
                  hintText: '搜索会话…',
                  isDense: true,
                  prefixIcon: const Icon(Icons.search, size: 15),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 30,
                    minHeight: 30,
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
            child: Column(
              children: [
                _ActionTile(
                  icon: Icons.edit_outlined,
                  label: '新对话',
                  onTap: controller.newConversation,
                ),
                _ActionTile(
                  icon: Icons.schedule_outlined,
                  label: '自动化',
                  trailing: '即将上线',
                  onTap: () => _toast('自动化功能准备中'),
                ),
                _ActionTile(
                  icon: Icons.widgets_outlined,
                  label: '插件市场',
                  trailing: '即将上线',
                  onTap: () => _toast('插件市场准备中'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Divider(
              height: 1,
              thickness: 0.6,
              color: theme.colorScheme.outlineVariant,
            ),
          ),
          _WorkspaceGroupHeader(
            collapsed: _workspacesCollapsed,
            onToggle: () =>
                setState(() => _workspacesCollapsed = !_workspacesCollapsed),
            onAdd: _addWorkspace,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 8),
              children: [
                AnimatedSize(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: groupCollapsed
                      ? const SizedBox(width: double.infinity)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final section in sections)
                              _WorkspaceSection(
                                key: ValueKey(section.workspace.id),
                                workspace: section.workspace,
                                conversations: section.items,
                                selected:
                                    controller.workspaceId ==
                                    section.workspace.id,
                                collapsed:
                                    !searching &&
                                    _collapsed.contains(section.workspace.id),
                                filtering: searching,
                                autoEdit:
                                    _editWorkspaceId == section.workspace.id,
                                active: active,
                                onSelectWorkspace: () => controller
                                    .selectWorkspace(section.workspace.id),
                                onToggleCollapse: () => setState(() {
                                  final id = section.workspace.id;
                                  if (!_collapsed.remove(id)) {
                                    _collapsed.add(id);
                                  }
                                }),
                                onAutoEditHandled: () {
                                  if (_editWorkspaceId ==
                                      section.workspace.id) {
                                    setState(() => _editWorkspaceId = null);
                                  }
                                },
                                onSelectConversation: (id) =>
                                    controller.selectConversation(id),
                                onRenameWorkspace: (name) =>
                                    controller.renameWorkspace(
                                      section.workspace.id,
                                      name,
                                    ),
                                onRenameConversation: (conversation) =>
                                    _renameConversation(
                                      context,
                                      controller,
                                      conversation,
                                    ),
                                onTogglePin: (id) => controller.togglePin(id),
                                onMove: (id, delta) =>
                                    controller.moveConversation(id, delta),
                                onDeleteConversation: (id) =>
                                    controller.deleteConversation(id),
                                onDeleteWorkspace:
                                    section.workspace.id == 'default'
                                    ? null
                                    : () => _deleteWorkspace(
                                        context,
                                        controller,
                                        section.workspace,
                                      ),
                                onReorder: (ids, oldIndex, newIndex) =>
                                    controller.reorderConversations(
                                      ids,
                                      oldIndex,
                                      newIndex,
                                      adjusted: true,
                                    ),
                              ),
                            if (searching && !hasMatches)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  18,
                                  18,
                                  8,
                                ),
                                child: Text(
                                  '没有匹配的会话',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.outline,
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _addWorkspace() {
    final id = widget.controller.addWorkspace('');
    setState(() {
      _workspacesCollapsed = false;
      _collapsed.remove(id);
      _editWorkspaceId = id;
    });
  }
}

class _MiniIcon extends StatelessWidget {
  const _MiniIcon({required this.icon, required this.tooltip, this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final child = Padding(
      padding: const EdgeInsets.all(7),
      child: Icon(icon, size: 17, color: theme.colorScheme.onSurfaceVariant),
    );
    return Tooltip(
      message: tooltip,
      child: onTap == null
          ? child
          : InkWell(
              borderRadius: BorderRadius.circular(7),
              onTap: onTap,
              child: child,
            ),
    );
  }
}

class _ActionTile extends StatefulWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? trailing;

  @override
  State<_ActionTile> createState() => _ActionTileState();
}

class _ActionTileState extends State<_ActionTile> {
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
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: _hover
                ? theme.colorScheme.surfaceContainerHigh
                : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            children: [
              Icon(
                widget.icon,
                size: 17,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(widget.label, style: theme.textTheme.bodyMedium),
              ),
              if (widget.trailing != null)
                Text(
                  widget.trailing!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends StatefulWidget {
  const _Row({
    required this.index,
    required this.conversation,
    required this.selected,
    required this.onTap,
    required this.onRename,
    required this.onTogglePin,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onDelete,
    this.dragHandle,
  });

  final int index;
  final Conversation conversation;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onTogglePin;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final VoidCallback onDelete;

  /// 外部注入的拖动入口（由分组提供 Draggable）。
  final Widget? dragHandle;

  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = widget.selected;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onSecondaryTapUp: (details) =>
            _showContextMenu(context, details.globalPosition),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.only(bottom: 1),
          padding: const EdgeInsets.fromLTRB(8, 6, 2, 6),
          decoration: BoxDecoration(
            color: selected
                ? theme.colorScheme.surfaceContainerHigh
                : _hover
                ? theme.colorScheme.surfaceContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              // 悬停出现、按下即拖的手柄；整行长按也能拖。
              SizedBox(
                width: 16,
                child:
                    widget.dragHandle ??
                    Icon(
                      Icons.drag_indicator,
                      size: 14,
                      color: _hover
                          ? theme.colorScheme.onSurfaceVariant
                          : theme.colorScheme.outline.withValues(alpha: 0.7),
                    ),
              ),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        widget.conversation.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (widget.conversation.pinned)
                      const Padding(
                        padding: EdgeInsets.only(left: 6),
                        child: Icon(Icons.push_pin, size: 12),
                      ),
                    if (!selected &&
                        widget.conversation.updatedAt >
                            widget.conversation.lastReadAt &&
                        widget.conversation.updatedAt > 0)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: Color(0xFF2F6FED),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    if (widget.conversation.turns.any((turn) => turn.running))
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: Color(0xFF2F6FED),
                            shape: BoxShape.circle,
                          ),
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

  Future<void> _showContextMenu(BuildContext context, Offset position) async {
    final title = widget.conversation.displayTitle;
    await showAppMenu(context, position, [
      AppMenuEntry(
        label: '重命名',
        icon: Icons.edit_outlined,
        onSelected: widget.onRename,
      ),
      AppMenuEntry(
        label: widget.conversation.pinned ? '取消置顶' : '置顶',
        icon: widget.conversation.pinned
            ? Icons.push_pin_outlined
            : Icons.push_pin,
        onSelected: widget.onTogglePin,
      ),
      AppMenuEntry(
        label: '复制标题',
        icon: Icons.copy_outlined,
        onSelected: () {
          Clipboard.setData(ClipboardData(text: title));
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(const SnackBar(content: Text('已复制标题')));
        },
      ),
      AppMenuEntry(
        label: '上移',
        icon: Icons.arrow_upward,
        shortcut: '⌘↑',
        onSelected: widget.onMoveUp,
      ),
      AppMenuEntry(
        label: '下移',
        icon: Icons.arrow_downward,
        shortcut: '⌘↓',
        onSelected: widget.onMoveDown,
      ),
      AppMenuEntry(
        label: '删除',
        icon: Icons.delete_outline,
        danger: true,
        onSelected: () async {
          if (!mounted) return;
          await _confirmDelete(this.context);
        },
      ),
    ]);
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除会话？'),
        content: const Text('只删除本地记录，后端任务不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok == true) widget.onDelete();
  }
}

Future<void> _deleteWorkspace(
  BuildContext context,
  AppController controller,
  Workspace workspace,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('删除工作区「${workspace.name}」？'),
      content: const Text('其中的会话不会被删除，会回到「全部」。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  if (ok == true) controller.deleteWorkspace(workspace.id);
}

Future<void> _renameConversation(
  BuildContext context,
  AppController controller,
  Conversation conversation,
) async {
  final name = await _promptName(
    context,
    title: '重命名会话',
    initial: conversation.displayTitle,
  );
  if (name != null) controller.renameConversation(conversation.id, name);
}

Future<String?> _promptName(
  BuildContext context, {
  required String title,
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
        decoration: const InputDecoration(
          labelText: '名称',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('保存'),
        ),
      ],
    ),
  );
  final value = input.text.trim();
  input.dispose();
  return ok == true && value.isNotEmpty ? value : null;
}

/// 工作区标题栏：折叠箭头 + 名称 + 新建工作区。
class _WorkspaceGroupHeader extends StatelessWidget {
  const _WorkspaceGroupHeader({
    required this.collapsed,
    required this.onToggle,
    required this.onAdd,
  });

  final bool collapsed;
  final VoidCallback onToggle;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(8, 2, 8, 2),
      padding: const EdgeInsets.only(left: 2, right: 2),
      child: Row(
        children: [
          InkWell(
            key: const ValueKey('workspace-group-toggle'),
            borderRadius: BorderRadius.circular(7),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: AnimatedRotation(
                turns: collapsed ? -0.25 : 0,
                duration: const Duration(milliseconds: 160),
                curve: Curves.easeOutCubic,
                child: Icon(
                  Icons.keyboard_arrow_down,
                  size: 17,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          const SizedBox(width: 2),
          Expanded(
            child: GestureDetector(
              onTap: onToggle,
              behavior: HitTestBehavior.opaque,
              child: Text(
                '工作区',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          _MiniIcon(icon: Icons.add, tooltip: '新建工作区', onTap: onAdd),
        ],
      ),
    );
  }
}

/// 一个工作区分组：可折叠标题 + 其下的会话。
class _WorkspaceSection extends StatefulWidget {
  const _WorkspaceSection({
    super.key,
    required this.workspace,
    required this.conversations,
    required this.selected,
    required this.collapsed,
    required this.filtering,
    required this.autoEdit,
    required this.active,
    required this.onSelectWorkspace,
    required this.onToggleCollapse,
    required this.onAutoEditHandled,
    required this.onSelectConversation,
    required this.onRenameWorkspace,
    required this.onRenameConversation,
    required this.onTogglePin,
    required this.onMove,
    required this.onDeleteConversation,
    required this.onReorder,
    this.onDeleteWorkspace,
  });

  final Workspace workspace;
  final List<Conversation> conversations;
  final bool selected;
  final bool collapsed;
  final bool filtering;
  final bool autoEdit;
  final Conversation? active;
  final VoidCallback onSelectWorkspace;
  final VoidCallback onToggleCollapse;
  final VoidCallback onAutoEditHandled;
  final void Function(String id) onSelectConversation;
  final void Function(String name) onRenameWorkspace;
  final void Function(Conversation conversation) onRenameConversation;
  final void Function(String id) onTogglePin;
  final void Function(String id, int delta) onMove;
  final void Function(String id) onDeleteConversation;
  final void Function(List<String> ids, int oldIndex, int newIndex) onReorder;
  final VoidCallback? onDeleteWorkspace;

  @override
  State<_WorkspaceSection> createState() => _WorkspaceSectionState();
}

class _WorkspaceSectionState extends State<_WorkspaceSection> {
  late final TextEditingController _name;
  late final FocusNode _focus;
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.workspace.name);
    _focus = FocusNode()..addListener(_onFocusChanged);
    if (widget.autoEdit) _scheduleEdit();
  }

  @override
  void didUpdateWidget(covariant _WorkspaceSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && widget.workspace.name != _name.text) {
      _name.text = widget.workspace.name;
    }
    if (widget.autoEdit && !oldWidget.autoEdit) _scheduleEdit();
  }

  @override
  void dispose() {
    _focus
      ..removeListener(_onFocusChanged)
      ..dispose();
    _name.dispose();
    super.dispose();
  }

  void _scheduleEdit() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.autoEdit || _editing) return;
      _beginEdit();
      widget.onAutoEditHandled();
    });
  }

  void _beginEdit() {
    if (_editing) return;
    setState(() {
      _editing = true;
      _name
        ..text = widget.workspace.name
        ..selection = TextSelection(
          baseOffset: 0,
          extentOffset: widget.workspace.name.length,
        );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editing) _focus.requestFocus();
    });
  }

  void _finishEdit({required bool save}) {
    if (!_editing) return;
    final value = _name.text.trim();
    setState(() => _editing = false);
    if (save && value.isNotEmpty && value != widget.workspace.name) {
      widget.onRenameWorkspace(value);
    }
  }

  void _onFocusChanged() {
    if (_editing && !_focus.hasFocus) _finishEdit(save: true);
  }

  Future<void> _menu(BuildContext context, Offset position) async {
    await showAppMenu(context, position, [
      AppMenuEntry(
        label: '重命名工作区',
        icon: Icons.edit_outlined,
        onSelected: _beginEdit,
      ),
      AppMenuEntry(
        label: '复制名称',
        icon: Icons.copy_outlined,
        onSelected: () {
          Clipboard.setData(ClipboardData(text: widget.workspace.name));
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(const SnackBar(content: Text('已复制名称')));
        },
      ),
      if (widget.onDeleteWorkspace != null)
        AppMenuEntry(
          label: '删除工作区',
          icon: Icons.delete_outline,
          danger: true,
          onSelected: widget.onDeleteWorkspace,
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final conversationCount = widget.conversations.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: widget.selected ? null : widget.onSelectWorkspace,
            onSecondaryTapUp: (details) =>
                _menu(context, details.globalPosition),
            child: Container(
              margin: const EdgeInsets.fromLTRB(8, 2, 8, 2),
              padding: const EdgeInsets.only(
                left: 4,
                right: 8,
                top: 2,
                bottom: 2,
              ),
              decoration: BoxDecoration(
                color: widget.selected
                    ? theme.colorScheme.surfaceContainerHigh
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  InkWell(
                    key: ValueKey('workspace-toggle-${widget.workspace.id}'),
                    borderRadius: BorderRadius.circular(7),
                    onTap: widget.onToggleCollapse,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: AnimatedRotation(
                        turns: widget.collapsed ? -0.25 : 0,
                        duration: const Duration(milliseconds: 160),
                        curve: Curves.easeOutCubic,
                        child: Icon(
                          Icons.keyboard_arrow_down,
                          size: 15,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                  Icon(
                    Icons.folder_outlined,
                    size: 15,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: _editing
                        ? Focus(
                            onKeyEvent: (node, event) {
                              if (event is KeyDownEvent &&
                                  event.logicalKey ==
                                      LogicalKeyboardKey.escape) {
                                _finishEdit(save: false);
                                return KeyEventResult.handled;
                              }
                              return KeyEventResult.ignored;
                            },
                            child: TextField(
                              key: ValueKey(
                                'workspace-name-input-${widget.workspace.id}',
                              ),
                              controller: _name,
                              focusNode: _focus,
                              style: theme.textTheme.bodySmall,
                              decoration: const InputDecoration(
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                                border: InputBorder.none,
                              ),
                              onSubmitted: (_) => _finishEdit(save: true),
                            ),
                          )
                        : GestureDetector(
                            key: ValueKey(
                              'workspace-name-${widget.workspace.id}',
                            ),
                            behavior: HitTestBehavior.opaque,
                            onTap: widget.selected
                                ? _beginEdit
                                : widget.onSelectWorkspace,
                            child: Text(
                              widget.workspace.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontWeight: widget.selected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          ),
                  ),
                  Text(
                    '$conversationCount',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: widget.collapsed
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: widget.conversations.isEmpty
                      ? (widget.filtering
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  32,
                                  2,
                                  16,
                                  8,
                                ),
                                child: Text(
                                  widget.selected ? '这个工作区还没有对话' : '暂无对话',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.outline,
                                  ),
                                ),
                              ))
                      : Column(
                          children: [
                            for (
                              var index = 0;
                              index < widget.conversations.length;
                              index++
                            )
                              _DragRow(
                                key: ValueKey(widget.conversations[index].id),
                                index: index,
                                count: widget.conversations.length,
                                conversation: widget.conversations[index],
                                active: widget.active,
                                onTap: widget.onSelectConversation,
                                onRename: widget.onRenameConversation,
                                onTogglePin: widget.onTogglePin,
                                onMove: widget.onMove,
                                onDelete: widget.onDeleteConversation,
                                onReorder: (from, to) => widget.onReorder(
                                  widget.conversations
                                      .map((item) => item.id)
                                      .toList(),
                                  from,
                                  to,
                                ),
                              ),
                          ],
                        ),
                ),
        ),
      ],
    );
  }
}

/// 一行会话：整行长按可拖、左侧手柄按下即拖，落到目标行即换位。
class _DragRow extends StatelessWidget {
  const _DragRow({
    super.key,
    required this.index,
    required this.count,
    required this.conversation,
    required this.active,
    required this.onTap,
    required this.onRename,
    required this.onTogglePin,
    required this.onMove,
    required this.onDelete,
    required this.onReorder,
  });

  final int index;
  final int count;
  final Conversation conversation;
  final Conversation? active;
  final void Function(String id) onTap;
  final void Function(Conversation conversation) onRename;
  final void Function(String id) onTogglePin;
  final void Function(String id, int delta) onMove;
  final void Function(String id) onDelete;
  final void Function(int from, int to) onReorder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final row = _Row(
      index: index,
      conversation: conversation,
      selected: conversation.id == active?.id,
      onTap: () => onTap(conversation.id),
      onRename: () => onRename(conversation),
      onTogglePin: () => onTogglePin(conversation.id),
      onMoveUp: () => onMove(conversation.id, -1),
      onMoveDown: () => onMove(conversation.id, 1),
      onDelete: () => onDelete(conversation.id),
      dragHandle: Draggable<int>(
        data: index,
        feedback: _DragFeedback(conversation: conversation),
        childWhenDragging: const SizedBox(width: 16),
        child: MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: Icon(
            Icons.drag_indicator,
            size: 14,
            color: theme.colorScheme.outline,
          ),
        ),
      ),
    );

    return DragTarget<int>(
      onWillAcceptWithDetails: (details) => details.data != index,
      onAcceptWithDetails: (details) {
        if (details.data < count && details.data != index) {
          onReorder(details.data, index);
        }
      },
      builder: (context, candidates, rejected) => LongPressDraggable<int>(
        data: index,
        feedback: _DragFeedback(conversation: conversation),
        childWhenDragging: Opacity(opacity: 0.35, child: row),
        child: row,
      ),
    );
  }
}

class _DragFeedback extends StatelessWidget {
  const _DragFeedback({required this.conversation});

  final Conversation conversation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      elevation: 8,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 220,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Text(
          conversation.displayTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium,
        ),
      ),
    );
  }
}
