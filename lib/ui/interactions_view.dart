import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import '../core/models.dart';
import 'widgets.dart';

/// 待回复的交互：审批、提问。
///
/// 正文优先用后端给的 `summary`（人话），`detail` 只在没有 summary 时
/// 回退成 JSON —— 这是后端 `domain/records.rs` 里明确的约定。
class InteractionsView extends StatelessWidget {
  const InteractionsView({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final pending = controller.interactions
        .where((item) => item.pending && !item.expired)
        .toList();
    final settled = controller.interactions
        .where((item) => !item.pending || item.expired)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(pending.isEmpty ? '待办审批' : '待办审批 (${pending.length})'),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: controller.busy ? null : controller.refreshInteractions,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          if (controller.lastError != null)
            ErrorBanner(
              message: controller.lastError!,
              onRetry: controller.refreshInteractions,
            ),
          Expanded(
            child: controller.interactions.isEmpty
                ? const Center(child: Text('没有需要你决定的事'))
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      for (final item in pending)
                        _InteractionCard(
                          item: item,
                          controller: controller,
                          dimmed: false,
                        ),
                      if (pending.isEmpty && settled.isNotEmpty)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: Text('当前没有待处理项'),
                        ),
                      if (settled.isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text('已处理'),
                        ),
                        for (final item in settled)
                          _InteractionCard(
                            item: item,
                            controller: controller,
                            dimmed: true,
                          ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _InteractionCard extends StatelessWidget {
  const _InteractionCard({
    required this.item,
    required this.controller,
    required this.dimmed,
  });

  final Interaction item;
  final AppController controller;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Opacity(
      opacity: dimmed ? 0.55 : 1,
      child: Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    item.method.contains('approval')
                        ? Icons.verified_user_outlined
                        : Icons.help_outline,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item.method.isEmpty ? '交互' : item.method,
                      style: theme.textTheme.labelLarge,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    _statusLabel(item),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: item.pending && !item.expired
                          ? theme.colorScheme.primary
                          : theme.colorScheme.outline,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SelectableText(item.body, style: theme.textTheme.bodyMedium),
              if (item.expiresAt > 0) ...[
                const SizedBox(height: 8),
                Text(
                  '截止 ${formatDateTime(DateTime.fromMillisecondsSinceEpoch(item.expiresAt * 1000).toIso8601String())}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (item.pending && !item.expired && item.options.isNotEmpty) ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final option in item.options)
                      FilledButton.tonal(
                        onPressed: () => _reply(context, option),
                        child: Text(_optionLabel(option)),
                      ),
                  ],
                ),
              ],
              if (item.response != null) ...[
                const SizedBox(height: 12),
                Text(
                  '已答复：${_optionLabel(item.response)}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _reply(BuildContext context, dynamic option) async {
    final ok = await controller.reply(item.id, option);
    if (!context.mounted) return;
    final message = ok ? '已提交' : (controller.lastError ?? '提交失败（可能已过期）');
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _statusLabel(Interaction item) {
    if (item.expired) return '已过期';
    return switch (item.status) {
      'pending' => '待处理',
      'answered' => '已答复',
      'expired' => '已过期',
      _ => item.status,
    };
  }

  /// 选项可能是字符串，也可能是 `{"decision": "accept", ...}` 这类对象，
  /// 显示时优先取常见的可读字段。
  String _optionLabel(dynamic option) {
    if (option is String) return option;
    if (option is Map) {
      for (final key in const ['label', 'title', 'name', 'decision', 'value']) {
        final value = option[key];
        if (value is String && value.isNotEmpty) return value;
      }
    }
    return jsonEncode(option);
  }
}
