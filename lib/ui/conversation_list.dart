import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import '../core/chat.dart';
import 'app_menu.dart';

/// 会话历史栏，对齐 Codex：标题行 + 搜索、New chat、工作区、最近。
class ConversationList extends StatefulWidget {
  const ConversationList({super.key, required this.controller});

  final AppController controller;

  @override
  State<ConversationList> createState() => _ConversationListState();
}

class _ConversationListState extends State<ConversationList> {
  bool _searching = false;
  bool _showAll = false;
  String _query = '';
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
    final active = controller.activeConversation;
    final query = _query.trim().toLowerCase();
    final matched = controller.visibleConversations
        .where(
          (item) =>
              query.isEmpty || item.displayTitle.toLowerCase().contains(query),
        )
        .toList();
    // Codex 只显示前 8 条，其余折在「显示更多」后面。
    const collapsed = 8;
    final hidden = matched.length - collapsed;
    final items = (!_showAll && hidden > 0)
        ? matched.take(collapsed).toList()
        : matched;

    return Container(
      color: theme.colorScheme.surfaceContainerLow,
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
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
            child: _ActionTile(
              icon: Icons.edit_outlined,
              label: '新对话',
              onTap: controller.newConversation,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 10, 4),
            child: Row(
              children: [
                Text(
                  '工作区',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.outline,
                    letterSpacing: 0.3,
                  ),
                ),
                const Spacer(),
                Tooltip(
                  message: '新建工作区',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => _addWorkspace(context, controller),
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(Icons.add, size: 14),
                    ),
                  ),
                ),
              ],
            ),
          ),
          _WorkspaceRow(
            label: '全部工作区',
            selected: controller.workspaceId.isEmpty,
            onTap: () => controller.selectWorkspace(''),
          ),
          for (final workspace in controller.workspaces)
            _WorkspaceRow(
              label: workspace.name,
              selected: controller.workspaceId == workspace.id,
              onTap: () => controller.selectWorkspace(workspace.id),
              onRename: workspace.id == 'default'
                  ? null
                  : () => _renameWorkspace(context, controller, workspace),
              onDelete: workspace.id == 'default'
                  ? null
                  : () => _deleteWorkspace(context, controller, workspace),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
            child: Text(
              '最近',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.outline,
                letterSpacing: 0.3,
              ),
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Text(
                      query.isEmpty ? '还没有会话' : '没有匹配的会话',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ReorderableListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    buildDefaultDragHandles: false,
                    itemCount: items.length,
                    onReorderItem: (oldIndex, newIndex) =>
                        controller.reorderConversations(
                          items.map((item) => item.id).toList(),
                          oldIndex,
                          newIndex,
                          adjusted: true,
                        ),
                    proxyDecorator: (child, index, animation) => Material(
                      color: Colors.transparent,
                      elevation: 6,
                      borderRadius: BorderRadius.circular(10),
                      child: child,
                    ),
                    itemBuilder: (context, index) {
                      final conversation = items[index];
                      return ReorderableDelayedDragStartListener(
                        key: ValueKey(conversation.id),
                        index: index,
                        child: _Row(
                          index: index,
                          conversation: conversation,
                          workspaceName: _workspaceName(
                            controller,
                            conversation,
                          ),
                          selected: conversation.id == active?.id,
                          onTap: () =>
                              controller.selectConversation(conversation.id),
                          onRename: () => _renameConversation(
                            context,
                            controller,
                            conversation,
                          ),
                          onTogglePin: () =>
                              controller.togglePin(conversation.id),
                          onMoveUp: () =>
                              controller.moveConversation(conversation.id, -1),
                          onMoveDown: () =>
                              controller.moveConversation(conversation.id, 1),
                          onDelete: () =>
                              controller.deleteConversation(conversation.id),
                        ),
                      );
                    },
                  ),
          ),
          if (hidden > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _showAll = !_showAll),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 7,
                  ),
                  child: Text(
                    _showAll ? '收起' : '显示更多（还有 $hidden 条）',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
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
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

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
              Text(widget.label, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkspaceRow extends StatefulWidget {
  const _WorkspaceRow({
    required this.label,
    required this.selected,
    required this.onTap,
    this.onRename,
    this.onDelete,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;

  @override
  State<_WorkspaceRow> createState() => _WorkspaceRowState();
}

class _WorkspaceRowState extends State<_WorkspaceRow> {
  bool _hover = false;

  Future<void> _showWorkspaceMenu(BuildContext context, Offset position) async {
    if (widget.onRename == null && widget.onDelete == null) return;
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        position.dx,
        position.dy,
      ),
      items: [
        if (widget.onRename != null)
          const PopupMenuItem(value: 'rename', child: Text('重命名')),
        if (widget.onDelete != null)
          const PopupMenuItem(value: 'delete', child: Text('删除')),
      ],
    );
    if (selected == 'rename') widget.onRename?.call();
    if (selected == 'delete') widget.onDelete?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onSecondaryTapUp: (details) =>
            _showWorkspaceMenu(context, details.globalPosition),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: widget.selected
                ? theme.colorScheme.surfaceContainerHigh
                : _hover
                ? theme.colorScheme.surfaceContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(
                Icons.folder_outlined,
                size: 15,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  widget.label,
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
              if (_hover &&
                  (widget.onRename != null || widget.onDelete != null))
                PopupMenuButton<String>(
                  tooltip: '工作区操作',
                  padding: EdgeInsets.zero,
                  iconSize: 14,
                  onSelected: (value) {
                    if (value == 'rename') widget.onRename?.call();
                    if (value == 'delete') widget.onDelete?.call();
                  },
                  itemBuilder: (context) => [
                    if (widget.onRename != null)
                      const PopupMenuItem(value: 'rename', child: Text('重命名')),
                    if (widget.onDelete != null)
                      const PopupMenuItem(value: 'delete', child: Text('删除')),
                  ],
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
    this.workspaceName,
    required this.onTap,
    required this.onRename,
    required this.onTogglePin,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onDelete,
  });

  final int index;
  final Conversation conversation;
  final bool selected;
  final String? workspaceName;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onTogglePin;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final VoidCallback onDelete;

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
                child: ReorderableDragStartListener(
                  index: widget.index,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Tooltip(
                      message: '按住拖动排序（整行长按也可）',
                      child: Icon(
                        Icons.drag_indicator,
                        size: 14,
                        color: _hover
                            ? theme.colorScheme.onSurfaceVariant
                            : theme.colorScheme.outline.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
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
                    if (widget.workspaceName != null) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          widget.workspaceName!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      ),
                    ],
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

Future<void> _addWorkspace(
  BuildContext context,
  AppController controller,
) async {
  final name = await _promptName(context, title: '新建工作区');
  if (name != null) controller.addWorkspace(name);
}

Future<void> _renameWorkspace(
  BuildContext context,
  AppController controller,
  Workspace workspace,
) async {
  final name = await _promptName(
    context,
    title: '重命名工作区',
    initial: workspace.name,
  );
  if (name != null) controller.renameWorkspace(workspace.id, name);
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

String? _workspaceName(AppController controller, Conversation conversation) {
  if (conversation.workspaceId.isEmpty) return null;
  for (final item in controller.workspaces) {
    if (item.id == conversation.workspaceId) return item.name;
  }
  return null;
}
