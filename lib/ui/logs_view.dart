import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import '../core/models.dart';

/// 日志：事件流的可读视图（时间 / 级别 / 来源 / 内容）。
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
            padding: const EdgeInsets.only(right: 12),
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
        ],
      ),
      body: controller.events.isEmpty
          ? Center(
              child: Text(
                '等待事件…',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: controller.events.length,
              separatorBuilder: (_, _) =>
                  Divider(height: 1, color: theme.colorScheme.outlineVariant),
              itemBuilder: (context, index) =>
                  _LogRow(event: controller.events[index]),
            ),
    );
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow({required this.event});

  final DomainEvent event;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final level = _level(event);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              formatClock(event.occurredAt),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          SizedBox(
            width: 44,
            child: Text(
              level.label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: level.color(theme),
              ),
            ),
          ),
          SizedBox(
            width: 88,
            child: Text(
              _source(event.kind),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              _message(event),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  ({String label, Color Function(ThemeData) color}) _level(DomainEvent event) {
    final status = event.status;
    if (status == 'failed' || status == 'expired' || status == 'cancelled') {
      return (label: '错误', color: (theme) => theme.colorScheme.error);
    }
    if (status == 'running' || status == 'pending' || status == 'queued') {
      return (label: '提示', color: (theme) => theme.colorScheme.tertiary);
    }
    return (label: '信息', color: (theme) => theme.colorScheme.onSurfaceVariant);
  }

  String _source(String kind) {
    final dot = kind.indexOf('.');
    return dot > 0 ? kind.substring(0, dot) : kind;
  }

  String _message(DomainEvent event) {
    final parts = <String>[
      event.kind,
      if (event.taskId != null) '#${event.taskId}',
      if (event.status.isNotEmpty) event.status,
    ];
    return parts.join(' · ');
  }
}

String _two(int value) => value.toString().padLeft(2, '0');

String formatClock(String iso) {
  final parsed = DateTime.tryParse(iso);
  if (parsed == null) return iso;
  final local = parsed.toLocal();
  return '${_two(local.hour)}:${_two(local.minute)}:${_two(local.second)}';
}
