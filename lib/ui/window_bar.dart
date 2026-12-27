import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

/// Linux 桌面默认没有系统标题栏（Omarchy/Hyprland 去掉了装饰），
/// 所以自己画一条可拖动的细条 + 最小化/最大化/关闭。
///
/// Windows/macOS 保留原生标题栏，手机上不出现。
bool get useCustomWindowBar => !kIsWeb && Platform.isLinux;

class WindowBar extends StatefulWidget {
  const WindowBar({super.key});

  @override
  State<WindowBar> createState() => _WindowBarState();
}

class _WindowBarState extends State<WindowBar> with WindowListener {
  bool _maximized = false;

  @override
  void initState() {
    super.initState();
    if (!useCustomWindowBar) return;
    windowManager.addListener(this);
    unawaited(_sync());
  }

  @override
  void dispose() {
    if (useCustomWindowBar) windowManager.removeListener(this);
    super.dispose();
  }

  Future<void> _sync() async {
    try {
      final value = await windowManager.isMaximized();
      if (mounted && value != _maximized) setState(() => _maximized = value);
    } catch (_) {
      // 测试环境没有窗口插件；保持默认未最大化即可。
    }
  }

  @override
  void onWindowMaximize() {
    if (mounted) setState(() => _maximized = true);
  }

  @override
  void onWindowUnmaximize() {
    if (mounted) setState(() => _maximized = false);
  }

  Future<void> _toggleMaximize() async {
    try {
      if (await windowManager.isMaximized()) {
        await windowManager.unmaximize();
      } else {
        await windowManager.maximize();
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (!useCustomWindowBar) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      child: MouseRegion(
        cursor: SystemMouseCursors.move,
        child: SizedBox(
          height: 30,
          child: DragToMoveArea(
            child: Row(
              children: [
                const SizedBox(width: 14),
                Text(
                  'GZSpace',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.outline,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                _WindowButton(
                  icon: Icons.remove,
                  tooltip: '最小化',
                  onTap: () => unawaited(windowManager.minimize()),
                ),
                _WindowButton(
                  icon: _maximized ? Icons.filter_none : Icons.crop_square,
                  tooltip: _maximized ? '还原' : '最大化',
                  onTap: _toggleMaximize,
                ),
                _WindowButton(
                  icon: Icons.close,
                  tooltip: '关闭',
                  danger: true,
                  onTap: () => unawaited(windowManager.close()),
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WindowButton extends StatefulWidget {
  const _WindowButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool danger;

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final danger = widget.danger;
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            width: 32,
            height: 24,
            decoration: BoxDecoration(
              color: _hover
                  ? (danger
                        ? theme.colorScheme.error
                        : theme.colorScheme.surfaceContainerHigh)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Icon(
              widget.icon,
              size: 14,
              color: _hover && danger
                  ? theme.colorScheme.onError
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
