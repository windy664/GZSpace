import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import '../platform/auth_image.dart';
import '../core/local_store.dart';
import 'backdrop.dart';
import 'preferences_page.dart';
import 'zhihuishu_login_dialog.dart';

/// 最左侧图标栏：只放图标，最小化视觉噪音（Codex 风格）。
class IconRail extends StatelessWidget {
  const IconRail({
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
    final today = controller.todos?.today.length ?? 0;

    return Container(
      width: 64,
      decoration: BoxDecoration(
        color: glassBackground(context, theme.colorScheme.surface, alpha: 0),
        border: Border(
          right: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
      ),
      child: Column(
        children: [
          const SizedBox(height: 18),
          Icon(Icons.hub_outlined, size: 20, color: theme.colorScheme.primary),
          const SizedBox(height: 20),
          _RailButton(
            icon: Icons.forum_outlined,
            selectedIcon: Icons.forum,
            tooltip: '对话',
            selected: index == 0,
            onTap: () => onSelect(0),
          ),
          _RailButton(
            icon: Icons.chat_bubble_outline,
            selectedIcon: Icons.chat_bubble,
            tooltip: '聊天',
            selected: index == 1,
            onTap: () => onSelect(1),
          ),
          _RailButton(
            icon: Icons.calendar_month_outlined,
            selectedIcon: Icons.calendar_month,
            tooltip: '日程',
            selected: index == 2,
            badge: today > 0 ? '$today' : null,
            onTap: () => onSelect(2),
          ),
          _RailButton(
            icon: Icons.grid_view_outlined,
            selectedIcon: Icons.grid_view_rounded,
            tooltip: '办事',
            selected: index == 3,
            onTap: () => onSelect(3),
          ),
          _RailButton(
            icon: Icons.menu_book_outlined,
            selectedIcon: Icons.menu_book,
            tooltip: '知识',
            selected: index == 4,
            onTap: () => onSelect(4),
          ),
          const Spacer(),
          if (controller.imageTheme == null)
            _RailButton(
              icon: switch (controller.themeMode) {
                AppThemeMode.dark => Icons.dark_mode_outlined,
                AppThemeMode.light => Icons.light_mode_outlined,
                AppThemeMode.system => Icons.brightness_auto_outlined,
              },
              selectedIcon: switch (controller.themeMode) {
                AppThemeMode.dark => Icons.dark_mode,
                AppThemeMode.light => Icons.light_mode,
                AppThemeMode.system => Icons.brightness_auto,
              },
              tooltip: switch (controller.themeMode) {
                AppThemeMode.system => '主题：跟随系统',
                AppThemeMode.light => '主题：浅色',
                AppThemeMode.dark => '主题：深色',
              },
              selected: false,
              onTap: controller.cycleTheme,
            ),
          _RailButton(
            icon: Icons.settings_outlined,
            selectedIcon: Icons.settings,
            tooltip: '首选项',
            selected: false,
            onTap: () => openPreferences(context, controller),
          ),
          _AccountButton(controller: controller),
          const SizedBox(height: 10),
        ],
      ),
    );
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({
    required this.icon,
    required this.selectedIcon,
    required this.tooltip,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 10),
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected
                  ? theme.colorScheme.surfaceContainerHigh
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: badge == null
                ? Icon(
                    selected ? selectedIcon : icon,
                    size: 20,
                    color: selected
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.onSurfaceVariant,
                  )
                : Badge(
                    label: Text(badge!),
                    child: Icon(
                      selected ? selectedIcon : icon,
                      size: 20,
                      color: selected
                          ? theme.colorScheme.onSurface
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _AccountButton extends StatelessWidget {
  const _AccountButton({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final profile = controller.profile;
    return Tooltip(
      message: (profile?.name.isNotEmpty ?? false)
          ? '${profile!.name}${profile.studentId.isEmpty ? '' : ' · ${profile.studentId}'}'
          : '设置本机身份',
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => showProfileDialog(context, controller),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: _SelfAvatar(profile: profile, radius: 16),
        ),
      ),
    );
  }
}

class _SelfAvatar extends StatelessWidget {
  const _SelfAvatar({required this.profile, this.radius = 16});

  final UserProfile? profile;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = theme.colorScheme.primaryContainer;
    final fg = theme.colorScheme.onPrimaryContainer;
    final initial = Text(
      profile?.initial ?? '?',
      style: theme.textTheme.labelLarge?.copyWith(color: fg),
    );
    final url = profile?.avatarUrl?.trim() ?? '';
    if (url.isEmpty) {
      return CircleAvatar(radius: radius, backgroundColor: bg, child: initial);
    }
    return ClipOval(
      child: AuthImage(
        url: url,
        width: radius * 2,
        height: radius * 2,
        fit: BoxFit.cover,
        cacheWidth: (radius * 4).round().clamp(32, 128),
        cacheHeight: (radius * 4).round().clamp(32, 128),
        placeholder: CircleAvatar(
          radius: radius,
          backgroundColor: bg,
          child: initial,
        ),
        errorBuilder: (_) =>
            CircleAvatar(radius: radius, backgroundColor: bg, child: initial),
      ),
    );
  }
}

/// 身份弹窗：只存在本机，仅用于展示。
Future<void> showProfileDialog(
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
            Center(child: _SelfAvatar(profile: controller.profile, radius: 28)),
            const SizedBox(height: 8),
            Text(
              (controller.profile?.avatarUrl?.isNotEmpty ?? false)
                  ? '头像默认取智慧树账号'
                  : '未读到智慧树头像，显示首字母',
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: name,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: '姓名',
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
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 8),
            ZhihuishuLoginTile(controller: controller),
            const SizedBox(height: 8),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('只存在本机，用于界面显示，不做鉴权。', style: TextStyle(fontSize: 12)),
            ),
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
