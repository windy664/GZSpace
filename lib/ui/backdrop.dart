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

class GzBackdrop extends StatelessWidget {
  const GzBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final extension = Theme.of(context).extension<GzBackdropTheme>();
    if (extension == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final base = dark
        ? extension.overlay.clamp(0.30, 0.85)
        : (extension.overlay * 0.82).clamp(0.30, 0.85);
    // 左 → 右：导航更实，内容更透。
    final start = (base + 0.22).clamp(0.30, 0.92);
    final middle = base;
    final end = (base - 0.13).clamp(0.18, 0.85);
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
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              stops: const [0, 0.55, 1],
              colors: [
                tint.withValues(alpha: start),
                tint.withValues(alpha: middle),
                tint.withValues(alpha: end),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
