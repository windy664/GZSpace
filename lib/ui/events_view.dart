import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import 'widgets.dart';

/// 实时事件流：最近发生了什么。
///
/// 只保留内存里最近 200 条；这里是「观察窗」，不是归档，历史去后端查。
class EventsView extends StatelessWidget {
  const EventsView({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('事件'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Row(
              children: [
                Icon(
                  controller.eventsOnline ? Icons.bolt : Icons.bolt_outlined,
                  size: 18,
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
        ],
      ),
      body: controller.events.isEmpty
          ? const Center(child: Text('等待事件…'))
          : ListView.separated(
              itemCount: controller.events.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final event = controller.events[index];
                return ListTile(
                  dense: true,
                  leading: SizedBox(
                    width: 64,
                    child: Text(
                      formatClock(event.occurredAt),
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  title: Text(event.kind, style: theme.textTheme.bodyMedium),
                  subtitle: Text(
                    [
                      event.status,
                      if (event.taskId != null) 'task #${event.taskId}',
                      if (event.runId != null) 'run ${_short(event.runId!)}',
                      event.resourceId,
                    ].where((part) => part.isNotEmpty).join(' · '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              },
            ),
    );
  }

  String _short(String id) => id.length <= 8 ? id : '${id.substring(0, 8)}…';
}
