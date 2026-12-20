import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';

/// 左侧导航栏（Codex 风格：窄、静、靠间距分层）。
class SideBar extends StatelessWidget {
  const SideBar({
    super.key,
    required this.controller,
    required this.index,
    required this.onSelect,
  });

  final AppController controller;
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pending = controller.interactions
        .where((item) => item.pending && !item.expired)
        .length;
    final overdue = controller.todos?.overdue.length ?? 0;

    return Container(
      width: 236,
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
            padding: const EdgeInsets.fromLTRB(18, 18, 14, 10),
            child: Row(
              children: [
                Icon(
                  Icons.hub_outlined,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'GZSpace',
                  style: theme.textTheme.titleSmall?.copyWith(
                    letterSpacing: 0.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: OutlinedButton.icon(
              onPressed: () {
                controller.clearChat();
                onSelect(0);
              },
              icon: const Icon(Icons.add, size: 16),
              label: const Text('新对话'),
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                side: BorderSide(color: theme.colorScheme.outlineVariant),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                _Item(
                  icon: Icons.forum_outlined,
                  label: '对话',
                  selected: index == 0,
                  onTap: () => onSelect(0),
                ),
                _Item(
                  icon: Icons.checklist_outlined,
                  label: '待办',
                  badge: overdue > 0 ? '$overdue' : null,
                  badgeDanger: true,
                  selected: index == 1,
                  onTap: () => onSelect(1),
                ),
                _Item(
                  icon: Icons.task_alt_outlined,
                  label: '任务',
                  selected: index == 2,
                  onTap: () => onSelect(2),
                ),
                _Item(
                  icon: Icons.pan_tool_alt_outlined,
                  label: '审批',
                  badge: pending > 0 ? '$pending' : null,
                  selected: index == 3,
                  onTap: () => onSelect(3),
                ),
                _Item(
                  icon: Icons.bolt_outlined,
                  label: '事件',
                  selected: index == 4,
                  onTap: () => onSelect(4),
                ),
              ],
            ),
          ),
          _Footer(controller: controller),
        ],
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge,
    this.badgeDanger = false,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;
  final bool badgeDanger;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = selected
        ? theme.colorScheme.onSurface
        : theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected
            ? theme.colorScheme.surfaceContainerHigh
            : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              children: [
                Icon(icon, size: 17, color: fg),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: fg,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
                if (badge != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: badgeDanger
                          ? theme.colorScheme.errorContainer
                          : theme.colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      badge!,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: badgeDanger
                            ? theme.colorScheme.onErrorContainer
                            : theme.colorScheme.onSecondaryContainer,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final online = controller.eventsOnline;
    final profile = controller.profile;

    return Container(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Column(
        children: [
          // 身份区：像 Codex 的账号行一样常驻左下角。
          InkWell(
            onTap: () => _editProfile(context, controller),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Text(
                      profile?.initial ?? '?',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (profile?.name.isNotEmpty ?? false)
                              ? profile!.name
                              : '未设置身份',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          (profile?.studentId.isNotEmpty ?? false)
                              ? profile!.studentId
                              : '点此填写姓名 / 学号',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.unfold_more,
                    size: 14,
                    color: theme.colorScheme.outline,
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
            child: Row(
              children: [
                Icon(
                  online ? Icons.circle : Icons.circle_outlined,
                  size: 7,
                  color: online
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outline,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    controller.endpoint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: '刷新',
                  onPressed: controller.refreshAll,
                  icon: const Icon(Icons.refresh, size: 14),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _editProfile(
  BuildContext context,
  AppController controller,
) async {
  final name = TextEditingController(text: controller.profile?.name ?? '');
  final studentId = TextEditingController(
    text: controller.profile?.studentId ?? '',
  );
  final saved = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('本机身份'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: '姓名',
                hintText: '显示在左下角',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: studentId,
              decoration: const InputDecoration(
                labelText: '学号',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            const Text('只存在本机，用于界面显示，不做鉴权。', style: TextStyle(fontSize: 12)),
          ],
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
  if (saved == true) {
    await controller.saveProfile(
      name: name.text.trim(),
      studentId: studentId.text.trim(),
    );
  }
  name.dispose();
  studentId.dispose();
}
