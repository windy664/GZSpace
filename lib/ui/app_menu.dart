import 'package:material_ui/material_ui.dart';

/// 统一菜单样式：Codex 观感 —— 12 圆角、细边框、轻阴影、无滚动条装饰。
ShapeBorder appMenuShape(BuildContext context) => RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(12),
  side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
);

/// 一条菜单项。
class AppMenuEntry {
  const AppMenuEntry({
    required this.label,
    this.icon,
    this.shortcut,
    this.danger = false,
    this.onSelected,
    this.separatorAfter = false,
  });

  final String label;
  final IconData? icon;
  final String? shortcut;
  final bool danger;
  final VoidCallback? onSelected;

  /// 在这一项之后画分隔线。
  final bool separatorAfter;

  PopupMenuEntry<String> build(BuildContext context) {
    final theme = Theme.of(context);
    final color = danger
        ? theme.colorScheme.error
        : theme.colorScheme.onSurface;
    return PopupMenuItem<String>(
      value: label,
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 16,
              color: danger
                  ? theme.colorScheme.error
                  : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(color: color),
            ),
          ),
          if (shortcut != null)
            Text(
              shortcut!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
        ],
      ),
    );
  }
}

/// 在 [position]（全局坐标）弹出一组菜单项。
Future<void> showAppMenu(
  BuildContext context,
  Offset position,
  List<AppMenuEntry> entries,
) async {
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
  final size = overlay?.size ?? MediaQuery.of(context).size;
  final selected = await showMenu<String>(
    context: context,
    color: Theme.of(context).colorScheme.surface,
    elevation: 8,
    shape: appMenuShape(context),
    menuPadding: const EdgeInsets.symmetric(vertical: 6),
    position: RelativeRect.fromLTRB(
      position.dx,
      position.dy,
      size.width - position.dx,
      size.height - position.dy,
    ),
    items: [
      for (final entry in entries) ...[
        entry.build(context),
        if (entry.separatorAfter) const PopupMenuDivider(height: 9),
      ],
    ],
  );
  if (selected == null) return;
  for (final entry in entries) {
    if (entry.label == selected) entry.onSelected?.call();
  }
}
