import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import '../core/chat.dart';

/// 会话历史（Codex 同款）：新建在顶部，列表按更新时间倒序。
class ConversationList extends StatelessWidget {
  const ConversationList({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = controller.activeConversation;

    return Container(
      width: 240,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border(
          right: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
            child: OutlinedButton.icon(
              onPressed: controller.newConversation,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('新对话'),
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                side: BorderSide(color: theme.colorScheme.outlineVariant),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
          Expanded(
            child: controller.conversations.isEmpty
                ? Center(
                    child: Text(
                      '还没有会话',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    itemCount: controller.conversations.length,
                    itemBuilder: (context, index) {
                      final conversation = controller.conversations[index];
                      return _Row(
                        conversation: conversation,
                        selected: conversation.id == active?.id,
                        onTap: () =>
                            controller.selectConversation(conversation.id),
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
    final showDelete = _hover || selected;

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Material(
          color: selected
              ? theme.colorScheme.surfaceContainerHigh
              : _hover
              ? theme.colorScheme.surfaceContainer
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 4, 9),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.conversation.displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _relative(widget.conversation.updatedAt),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (showDelete)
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
    if (delta < 60 * 60 * 1000) return '${delta ~/ 60000} 分钟前';
    if (delta < 24 * 60 * 60 * 1000) return '${delta ~/ 3600000} 小时前';
    final date = DateTime.fromMillisecondsSinceEpoch(epochMillis).toLocal();
    return '${date.month}-${date.day}';
  }
}
