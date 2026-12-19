import 'package:material_ui/material_ui.dart';

import '../core/models.dart';

/// 顶部错误条：只在出错时出现，点一下可重试。
class ErrorBanner extends StatelessWidget {
  const ErrorBanner({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      color: theme.colorScheme.errorContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(
            Icons.error_outline,
            size: 18,
            color: theme.colorScheme.onErrorContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: theme.colorScheme.onErrorContainer),
            ),
          ),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}

/// 任务状态色点，颜色只表达「要不要管」，不追求语义精确。
Color statusColor(BuildContext context, TaskStatus status) {
  final scheme = Theme.of(context).colorScheme;
  return switch (status) {
    TaskStatus.succeeded => scheme.primary,
    TaskStatus.failed => scheme.error,
    TaskStatus.cancelled => scheme.outline,
    TaskStatus.running => scheme.tertiary,
    _ => scheme.secondary,
  };
}

String _two(int value) => value.toString().padLeft(2, '0');

String formatClock(String iso) {
  final parsed = DateTime.tryParse(iso);
  if (parsed == null) return iso;
  final local = parsed.toLocal();
  return '${_two(local.hour)}:${_two(local.minute)}:${_two(local.second)}';
}

String formatDateTime(String iso) {
  final parsed = DateTime.tryParse(iso);
  if (parsed == null) return iso;
  final local = parsed.toLocal();
  return '${_two(local.month)}-${_two(local.day)} '
      '${_two(local.hour)}:${_two(local.minute)}';
}

/// 事件类型的中文说明。后端 `kind` 是稳定的枚举值，这里只做展示映射，
/// 不认识的一律原样显示，不猜。
String eventKindLabel(String kind) => switch (kind) {
  'task.queued' => '任务入队',
  'task.started' => '任务开始',
  'task.succeeded' => '任务成功',
  'task.failed' => '任务失败',
  'task.cancelled' => '任务取消',
  'interaction.requested' => '等待你回复',
  'interaction.answered' => '你已回复',
  _ => kind,
};
