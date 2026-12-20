import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import '../core/chat.dart';

/// 会话历史栏，对齐 Codex：标题行 + 搜索、New chat、Recent 分组。
class ConversationList extends StatelessWidget {
  const ConversationList({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = controller.activeConversation;
    final items = controller.visibleConversations;

    return Container(
      color: theme.colorScheme.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 标题行：Codex 这里是「Codex ⌄」+ 搜索 + 收起。
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 10, 6),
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
                _MiniIcon(icon: Icons.search, tooltip: '搜索（待接入）'),
                _MiniIcon(
                  icon: Icons.vertical_split_outlined,
                  tooltip: '收起侧栏',
                  onTap: controller.toggleSidebar,
                ),
              ],
            ),
          ),
          // New chat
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
            label: '全部',
            selected: controller.workspaceId.isEmpty,
            onTap: () => controller.selectWorkspace(''),
          ),
          for (final workspace in controller.workspaces)
            _WorkspaceRow(
              label: workspace.name,
              selected: controller.workspaceId == workspace.id,
              onTap: () => controller.selectWorkspace(workspace.id),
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
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final conversation = items[index];
                return _Row(
                  conversation: conversation,
                  selected: conversation.id == active?.id,
                  onTap: () => controller.selectConversation(conversation.id),
                  onDelete: () =>
                      controller.deleteConversation(conversation.id),
                );
              },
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

/// 工作区行：像 Codex 的 Project 一样是文件夹条目。
class _WorkspaceRow extends StatefulWidget {
  const _WorkspaceRow({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_WorkspaceRow> createState() => _WorkspaceRowState();
}

class _WorkspaceRowState extends State<_WorkspaceRow> {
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
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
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
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _addWorkspace(
  BuildContext context,
  AppController controller,
) async {
  final input = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('新建工作区'),
      content: TextField(
        controller: input,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: '名称',
          hintText: '例如：期末复习',
          border: OutlineInputBorder(),
        ),
        onSubmitted: (_) => Navigator.of(context).pop(true),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('创建'),
        ),
      ],
    ),
  );
  if (ok == true) controller.addWorkspace(input.text);
  input.dispose();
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

class _Row extends StatefulWidget {
  const _Row({
    required this.conversation,
    required this.selected,
    required this.onTap,
    required this.onDelete,
  });

  final Conversation conversation;
  final bool selected;
  final VoidCallback onTap;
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
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.only(bottom: 1),
          padding: const EdgeInsets.fromLTRB(10, 9, 4, 9),
          decoration: BoxDecoration(
            color: selected
                ? theme.colorScheme.surfaceContainerHigh
                : _hover
                ? theme.colorScheme.surfaceContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            children: [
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
                    const SizedBox(width: 6),
                    Text(
                      _relative(widget.conversation.updatedAt),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
              if (_hover || selected)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: '删除会话',
                  onPressed: () => _confirmDelete(context),
                  icon: const Icon(Icons.close, size: 14),
                ),
            ],
          ),
        ),
      ),
    );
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

  String _relative(int epochMillis) {
    if (epochMillis <= 0) return '';
    final delta = DateTime.now().millisecondsSinceEpoch - epochMillis;
    if (delta < 60 * 1000) return '刚刚';
    if (delta < 60 * 60 * 1000) return '${delta ~/ 60000} 分钟';
    if (delta < 24 * 60 * 60 * 1000) return '${delta ~/ 3600000} 小时';
    final date = DateTime.fromMillisecondsSinceEpoch(epochMillis).toLocal();
    return '${date.month}-${date.day}';
  }
}
