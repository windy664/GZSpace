import 'dart:io';

import 'package:material_ui/material_ui.dart';

/// 图片主题的背景参数，挂在 ThemeData.extensions 上。
class GzBackdropTheme extends ThemeExtension<GzBackdropTheme> {
  const GzBackdropTheme({
    required this.asset,
    this.filePath,
    required this.lightOverlay,
    required this.darkOverlay,
  });

  final String asset;
  final String? filePath;
  final double lightOverlay;
  final double darkOverlay;

  @override
  GzBackdropTheme copyWith({
    String? asset,
    String? filePath,
    double? lightOverlay,
    double? darkOverlay,
  }) => GzBackdropTheme(
    asset: asset ?? this.asset,
    filePath: filePath ?? this.filePath,
    lightOverlay: lightOverlay ?? this.lightOverlay,
    darkOverlay: darkOverlay ?? this.darkOverlay,
  );

  @override
  GzBackdropTheme lerp(GzBackdropTheme? other, double t) {
    if (other == null) return this;
    return GzBackdropTheme(
      asset: t < 0.5 ? asset : other.asset,
      filePath: t < 0.5 ? filePath : other.filePath,
      lightOverlay: lightOverlay + (other.lightOverlay - lightOverlay) * t,
      darkOverlay: darkOverlay + (other.darkOverlay - darkOverlay) * t,
    );
  }
}

bool hasImageBackdrop(BuildContext context) =>
    Theme.of(context).extension<GzBackdropTheme>() != null;

/// 页面 Scaffold 的背景：图片主题启用时透明，让全局背景透出来。
Color pageBackground(BuildContext context) => hasImageBackdrop(context)
    ? Colors.transparent
    : Theme.of(context).colorScheme.surface;

/// 侧栏/图标栏的玻璃底色。
Color glassBackground(
  BuildContext context,
  Color base, {
  double alpha = 0.78,
}) => hasImageBackdrop(context) ? base.withValues(alpha: alpha) : base;

class GzBackdrop extends StatelessWidget {
  const GzBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final extension = Theme.of(context).extension<GzBackdropTheme>();
    if (extension == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    // 全窗口统一遮罩：不再做左右渐变，竖屏也一致。
    final overlay = dark
        ? extension.darkOverlay.clamp(0.30, 0.85)
        : extension.lightOverlay.clamp(0.10, 0.85);
    final tint = Color.alphaBlend(
      theme.colorScheme.primary.withValues(alpha: dark ? 0.10 : 0.06),
      dark ? Colors.black : Colors.white,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        if (extension.filePath != null)
          Image.file(
            File(extension.filePath!),
            fit: BoxFit.cover,
            cacheWidth: 1920,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) =>
                ColoredBox(color: theme.colorScheme.surface),
          )
        else
          Image.asset(
            extension.asset,
            fit: BoxFit.cover,
            cacheWidth: 1920,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) =>
                ColoredBox(color: theme.colorScheme.surface),
          ),
        ColoredBox(color: tint.withValues(alpha: overlay)),
      ],
    );
  }
}
