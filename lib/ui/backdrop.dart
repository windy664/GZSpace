import 'package:material_ui/material_ui.dart';

/// 图片主题的背景参数，挂在 ThemeData.extensions 上。
class GzBackdropTheme extends ThemeExtension<GzBackdropTheme> {
  const GzBackdropTheme({
    required this.asset,
    required this.overlay,
    required this.blur,
  });

  final String asset;
  final double overlay;
  final double blur;

  @override
  GzBackdropTheme copyWith({String? asset, double? overlay, double? blur}) =>
      GzBackdropTheme(
        asset: asset ?? this.asset,
        overlay: overlay ?? this.overlay,
        blur: blur ?? this.blur,
      );

  @override
  GzBackdropTheme lerp(GzBackdropTheme? other, double t) {
    if (other == null) return this;
    return GzBackdropTheme(
      asset: t < 0.5 ? asset : other.asset,
      overlay: overlay + (other.overlay - overlay) * t,
      blur: blur + (other.blur - blur) * t,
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

/// 内容区玻璃底板：保证图片主题下正文仍然可读。
class GzContentSheet extends StatelessWidget {
  const GzContentSheet({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!hasImageBackdrop(context)) return child;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: dark ? 0.68 : 0.76),
      ),
      child: child,
    );
  }
}

class GzBackdrop extends StatelessWidget {
  const GzBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final extension = Theme.of(context).extension<GzBackdropTheme>();
    if (extension == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    // 深色模式需要稍强一点的压暗，浅色模式保留更多画面。
    final overlay = dark
        ? extension.overlay.clamp(0.30, 0.85)
        : (extension.overlay * 0.82).clamp(0.30, 0.85);
    final tint = Color.alphaBlend(
      theme.colorScheme.primary.withValues(alpha: dark ? 0.10 : 0.06),
      dark ? Colors.black : Colors.white,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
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
