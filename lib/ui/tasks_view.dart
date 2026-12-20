import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import '../core/models.dart';
import 'widgets.dart';

class TasksView extends StatelessWidget {
  const TasksView({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('任务'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: controller.busy ? null : controller.refreshTasks,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _newTask(context),
        icon: const Icon(Icons.add),
        label: const Text('交给 Ru41'),
      ),
      body: Column(
        children: [
          if (controller.lastError != null)
            ErrorBanner(
              message: controller.lastError!,
              onRetry: controller.refreshAll,
            ),
          if (controller.engineActive == false)
            Container(
              width: double.infinity,
              color: Theme.of(context).colorScheme.secondaryContainer,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '本机没有执行器：任务会停在排队，等 worker 启动后才执行。',
                      style: TextStyle(
                        color: Theme.of(context)
                            .colorScheme
                            .onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (controller.busy) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: controller.tasks.isEmpty
                ? const Center(child: Text('还没有任务'))
                : RefreshIndicator(
                    onRefresh: controller.refreshTasks,
                    child: ListView.separated(
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: controller.tasks.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final task = controller.tasks[index];
                        return ListTile(
                          leading: Icon(
                            Icons.circle,
                            size: 10,
                            color: statusColor(context, task.status),
                          ),
                          title: Text(
                            task.summary?.trim().isNotEmpty == true
                                ? task.summary!.trim()
                                : '任务 #${task.id}',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '#${task.id} · ${task.backend} · ${task.status.label}',
                            style: theme.textTheme.bodySmall,
                          ),
                          trailing: PopupMenuButton<String>(
                            onSelected: (value) {
                              switch (value) {
                                case 'cancel':
                                  controller.cancelTask(task.id);
                                case 'retry':
                                  controller.retryTask(task.id);
                              }
                            },
                            itemBuilder: (context) => [
                              if (!task.status.isTerminal)
                                const PopupMenuItem(
                                  value: 'cancel',
                                  child: Text('取消'),
                                ),
                              if (task.status == TaskStatus.failed)
                                const PopupMenuItem(
                                  value: 'retry',
                                  child: Text('重试'),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _newTask(BuildContext context) async {
    final promptController = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('交给 Ru41'),
        content: SizedBox(
          width: 520,
          child: TextField(
            controller: promptController,
            autofocus: true,
            minLines: 4,
            maxLines: 12,
            decoration: const InputDecoration(
              hintText: '要它做什么？写清楚目标、约束和交付物。',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('提交'),
          ),
        ],
      ),
    );
    final prompt = promptController.text.trim();
    promptController.dispose();
    if (submitted != true || prompt.isEmpty) return;
    await controller.submitTask(prompt: prompt);
  }
}
