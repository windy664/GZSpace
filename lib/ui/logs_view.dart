import 'package:flutter/services.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import '../core/models.dart';
import 'app_menu.dart';
import 'widgets.dart';

/// 日志 = 任务运行记录。Ru41 的「任务」本身就是一次运行日志，
/// 所以不再单独占一个入口。
class LogsView extends StatelessWidget {
  const LogsView({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('日志'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                Icon(
                  controller.eventsOnline ? Icons.bolt : Icons.bolt_outlined,
                  size: 16,
                  color: controller.eventsOnline
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outline,
                ),
                const SizedBox(width: 4),
                Text(
                  controller.eventsOnline ? '在线' : '未连接',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: '刷新',
            onPressed: controller.busy ? null : controller.refreshAll,
            icon: const Icon(Icons.refresh),
          ),
        ],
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
            child: controller.tasks.isEmpty
                ? Center(
                    child: Text(
                      '还没有运行记录',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: controller.refreshTasks,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: controller.tasks.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        color: theme.colorScheme.outlineVariant,
                      ),
                      itemBuilder: (context, index) => _TaskRow(
                        task: controller.tasks[index],
                        controller: controller,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _TaskRow extends StatefulWidget {
  const _TaskRow({required this.task, required this.controller});

  final TaskItem task;
  final AppController controller;

  @override
  State<_TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends State<_TaskRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final task = widget.task;
    final firstLine = (task.summary ?? '')
        .split('\n')
        .firstWhere((line) => line.trim().isNotEmpty, orElse: () => '')
        .trim();

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () => _openDetail(context),
        onSecondaryTapUp: (details) => _menu(context, details.globalPosition),
        child: Container(
          color: _hover
              ? theme.colorScheme.surfaceContainerLow
              : Colors.transparent,
          padding: const EdgeInsets.fromLTRB(20, 11, 16, 11),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Icon(
                  task.status == TaskStatus.running
                      ? Icons.autorenew
                      : Icons.circle,
                  size: task.status == TaskStatus.running ? 14 : 8,
                  color: statusColor(context, task.status),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      firstLine.isEmpty ? '任务 #${task.id}' : firstLine,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '#${task.id} · ${task.backend} · ${task.status.label}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                        fontFeatures: const [FontFeature.tabularFigures()],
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

  Future<void> _menu(BuildContext context, Offset position) async {
    final task = widget.task;
    await showAppMenu(context, position, [
      AppMenuEntry(
        label: '查看全文',
        icon: Icons.article_outlined,
        onSelected: () => _openDetail(context),
      ),
      if ((task.summary ?? '').isNotEmpty)
        AppMenuEntry(
          label: '复制摘要',
          icon: Icons.copy_outlined,
          onSelected: () {
            Clipboard.setData(ClipboardData(text: task.summary!));
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(const SnackBar(content: Text('已复制')));
          },
        ),
      if (!task.status.isTerminal)
        AppMenuEntry(
          label: '取消任务',
          icon: Icons.stop_circle_outlined,
          danger: true,
          onSelected: () => widget.controller.cancelTask(task.id),
        ),
      if (task.status == TaskStatus.failed)
        AppMenuEntry(
          label: '重试',
          icon: Icons.refresh,
          onSelected: () => widget.controller.retryTask(task.id),
        ),
    ]);
  }

  Future<void> _openDetail(BuildContext context) async {
    final task = widget.task;
    final summary = task.summary?.trim() ?? '';
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760, maxHeight: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '#${task.id} · ${task.backend} · ${task.status.label}',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: summary.isEmpty
                      ? Text(
                          '这次运行没有输出摘要。',
                          style: Theme.of(context).textTheme.bodyMedium,
                        )
                      : GptMarkdown(
                          summary,
                          onCodeCopy: (code) {
                            Clipboard.setData(ClipboardData(text: code));
                          },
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
