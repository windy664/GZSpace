import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 统一菜单：淡入 + 轻微放大（0.96 → 1），而不是系统默认的「向下展开」。
///
/// 位置以点击点为准，自动夹在屏幕内；点空白处或按 Esc 关闭。
class AppMenuEntry {
  const AppMenuEntry({
    required this.label,
    this.icon,
    this.leading,
    this.shortcut,
    this.danger = false,
    this.onSelected,
    this.separatorAfter = false,
    this.selected = false,
    this.enabled = true,
  });

  final String label;
  final IconData? icon;

  /// 自定义前置图标（例如模型品牌图标）；优先于 [icon]。
  final Widget? leading;
  final String? shortcut;
  final bool danger;
  final VoidCallback? onSelected;

  /// 在这一项之后画分隔线。
  final bool separatorAfter;

  /// 选中态：右侧打勾。
  final bool selected;

  /// 是否可点（false 用作说明行）。
  final bool enabled;
}

const double _itemHeight = 32;

Future<void> showAppMenu(
  BuildContext context,
  Offset position,
  List<AppMenuEntry> entries,
) async {
  if (entries.isEmpty) return;
  final media = MediaQuery.of(context);
  final screen = media.size;
  // 宽度按最长条目算，不再固定 264（短菜单会留一大片空白）。
  final menuWidth = _measureWidth(context, entries);

  var height = 8.0;
  for (final entry in entries) {
    height += _itemHeight;
    if (entry.separatorAfter) height += 8;
  }
  // 菜单过高时限制在屏幕的 70%，内部滚动（模型列表可能有上百项）。
  final maxHeight = (screen.height * 0.7).clamp(120.0, screen.height - 16);
  final shownHeight = height < maxHeight ? height : maxHeight;

  final left = position.dx.clamp(8.0, screen.width - menuWidth - 8);
  // 点击点偏下时向上展开，避免菜单被裁掉。
  final openUp = position.dy + shownHeight > screen.height - 8;
  final top = openUp
      ? (position.dy - shownHeight).clamp(8.0, screen.height - shownHeight - 8)
      : position.dy.clamp(8.0, screen.height - shownHeight - 8);

  final selected = await showGeneralDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭菜单',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 140),
    pageBuilder: (context, animation, secondary) {
      return Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            width: menuWidth,
            child: _MenuSurface(
              key: const ValueKey('app-menu'),
              entries: entries,
              openUp: openUp,
              maxHeight: maxHeight,
            ),
          ),
        ],
      );
    },
    transitionBuilder: (context, animation, secondary, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
          alignment: openUp ? Alignment.bottomLeft : Alignment.topLeft,
          child: child,
        ),
      );
    },
  );

  if (selected == null) return;
  for (final entry in entries) {
    if (entry.label == selected) {
      entry.onSelected?.call();
      return;
    }
  }
}

double _measureWidth(BuildContext context, List<AppMenuEntry> entries) {
  final base =
      Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 13) ??
      const TextStyle(fontSize: 13);
  final small =
      Theme.of(context).textTheme.bodySmall ?? const TextStyle(fontSize: 12);
  var widest = 0.0;
  for (final entry in entries) {
    final label = _textWidth(entry.label, base);
    var width = label;
    if (entry.icon != null || entry.leading != null) width += 15 + 10;
    if (entry.selected) width += 16 + 4;
    if (entry.shortcut != null) {
      width += 8 + _textWidth(entry.shortcut!, small);
    }
    if (width > widest) widest = width;
  }
  // 行内左右 padding 各 10；再留一点视觉余量。
  return (widest + 20 + 4).clamp(92.0, 300.0);
}

double _textWidth(String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    maxLines: 1,
    textDirection: TextDirection.ltr,
  )..layout();
  return painter.width;
}

class _MenuSurface extends StatelessWidget {
  const _MenuSurface({
    super.key,
    required this.entries,
    required this.openUp,
    required this.maxHeight,
  });

  final List<AppMenuEntry> entries;
  final bool openUp;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
      },
      child: Actions(
        actions: {
          DismissIntent: CallbackAction<DismissIntent>(
            onInvoke: (_) {
              Navigator.of(context).maybePop();
              return null;
            },
          ),
        },
        child: Focus(
          autofocus: true,
          child: Material(
            color: theme.colorScheme.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 8,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHeight - 8),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final entry in entries) ...[
                        _MenuRow(entry: entry),
                        if (entry.separatorAfter)
                          Divider(
                            height: 8,
                            thickness: 0.6,
                            color: theme.colorScheme.outlineVariant,
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuRow extends StatefulWidget {
  const _MenuRow({required this.entry});

  final AppMenuEntry entry;

  @override
  State<_MenuRow> createState() => _MenuRowState();
}

class _MenuRowState extends State<_MenuRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entry = widget.entry;
    final color = !entry.enabled
        ? theme.colorScheme.outline
        : entry.danger
        ? theme.colorScheme.error
        : theme.colorScheme.onSurface;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: entry.enabled
            ? () => Navigator.of(context).pop(entry.label)
            : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          height: _itemHeight,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          color: _hover
              ? (entry.danger
                    ? theme.colorScheme.errorContainer.withValues(alpha: 0.5)
                    : theme.colorScheme.surfaceContainerHigh)
              : Colors.transparent,
          child: Row(
            children: [
              if (entry.leading != null) ...[
                entry.leading!,
                const SizedBox(width: 10),
              ] else if (entry.icon != null) ...[
                Icon(
                  entry.icon,
                  size: 15,
                  color: entry.danger
                      ? theme.colorScheme.error
                      : theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  entry.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: color,
                    fontSize: 13,
                  ),
                ),
              ),
              if (entry.selected)
                Icon(Icons.check, size: 16, color: theme.colorScheme.primary),
              if (entry.shortcut != null)
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text(
                      entry.shortcut!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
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
