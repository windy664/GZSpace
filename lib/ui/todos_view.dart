import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import '../core/models_local.dart';
import 'widgets.dart';

/// 待办：本机瘦核心的主要界面。
class TodosView extends StatelessWidget {
  const TodosView({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final overview = controller.todos;
    final sections = <({String title, List<TodoItem> items})>[
      (title: '逾期', items: overview?.overdue ?? const []),
      (title: '今天', items: overview?.today ?? const []),
      (title: '近日', items: overview?.recent ?? const []),
      (title: '长期', items: overview?.longTerm ?? const []),
      (title: '收件箱', items: overview?.inbox ?? const []),
    ].where((section) => section.items.isNotEmpty).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('待办'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: controller.busy ? null : controller.refreshTodos,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _addTodo(context),
        tooltip: '新增待办',
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          if (controller.lastError != null)
            ErrorBanner(
              message: controller.lastError!,
              onRetry: controller.refreshAll,
            ),
          if (controller.busy) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: sections.isEmpty
                ? const Center(child: Text('没有待办'))
                : RefreshIndicator(
                    onRefresh: controller.refreshTodos,
                    child: ListView(
                      padding: const EdgeInsets.only(bottom: 96),
                      children: [
                        for (final section in sections) ...[
                          _SectionHeader(
                            title: section.title,
                            count: section.items.length,
                          ),
                          for (final item in section.items)
                            _TodoTile(item: item, controller: controller),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _addTodo(BuildContext context) async {
    final titleController = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('新增待办'),
        content: TextField(
          controller: titleController,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '要做什么',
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
            child: const Text('添加'),
          ),
        ],
      ),
    );
    final title = titleController.text.trim();
    titleController.dispose();
    if (submitted != true || title.isEmpty) return;
    await controller.createTodo(title: title);
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
      child: Row(
        children: [
          Text(title, style: theme.textTheme.titleSmall),
          const SizedBox(width: 8),
          Text(
            '$count',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _TodoTile extends StatelessWidget {
  const _TodoTile({required this.item, required this.controller});

  final TodoItem item;
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final done = item.status == TodoStatus.completed;
    return ListTile(
      leading: Checkbox(
        value: done,
        onChanged: (_) => controller.todoAction(
          done ? 'todos.restore' : 'todos.complete',
          id: item.id,
        ),
      ),
      title: Text(
        item.title,
        style: TextStyle(
          decoration: done ? TextDecoration.lineThrough : null,
          color: done ? theme.colorScheme.onSurfaceVariant : null,
        ),
      ),
      subtitle: Text(
        [
          if (item.dueAt != null) _date(item.dueAt!),
          if (item.labels.isNotEmpty) item.labels.join(' · '),
          if (item.overdue) '已逾期',
        ].where((part) => part.isNotEmpty).join(' · '),
        style: theme.textTheme.bodySmall?.copyWith(
          color: item.overdue
              ? theme.colorScheme.error
              : theme.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: PopupMenuButton<String>(
        onSelected: (value) {
          switch (value) {
            case 'cancel':
              controller.todoAction('todos.cancel', id: item.id);
            case 'tomorrow':
              controller.todoAction('todos.postpone', id: item.id, due: '明天');
            case 'week':
              controller.todoAction('todos.postpone', id: item.id, due: '7天后');
          }
        },
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'tomorrow', child: Text('推迟到明天')),
          PopupMenuItem(value: 'week', child: Text('推迟一周')),
          PopupMenuItem(value: 'cancel', child: Text('取消')),
        ],
      ),
    );
  }

  String _date(int epochSeconds) {
    final local = DateTime.fromMillisecondsSinceEpoch(epochSeconds * 1000)
        .toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }
}
