import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import '../core/image_theme.dart';
import 'image_theme_extractor.dart';

class ImageThemeCard extends StatefulWidget {
  const ImageThemeCard({
    super.key,
    required this.controller,
    required this.preset,
  });

  final AppController controller;
  final ImageThemePreset preset;

  @override
  State<ImageThemeCard> createState() => _ImageThemeCardState();
}

class _ImageThemeCardState extends State<ImageThemeCard> {
  ExtractedImageTheme? _palette;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final active = widget.controller.imageTheme;
    if (active != null && active.id == widget.preset.id) {
      setState(() {
        _palette = ExtractedImageTheme(
          primary: active.primary,
          secondary: active.secondary,
          tertiary: active.tertiary,
          brightness: active.brightness == 'dark'
              ? Brightness.dark
              : Brightness.light,
          lightOverlay: active.lightOverlay,
          darkOverlay: active.darkOverlay,
          blur: active.blur,
        );
      });
      return;
    }
    try {
      final palette = await ImageThemeExtractor.fromAsset(
        widget.preset.asset,
        tuning: widget.controller.imageTuning,
      );
      if (!mounted) return;
      setState(() => _palette = palette);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error');
    }
  }

  Future<void> _apply() async {
    final palette = await ImageThemeExtractor.fromAsset(
      widget.preset.asset,
      tuning: widget.controller.imageTuning,
    );
    if (!mounted) return;
    widget.controller.applyImageTheme(
      ImageThemeSelection(
        id: widget.preset.id,
        name: widget.preset.name,
        asset: widget.preset.asset,
        primary: palette.primary,
        secondary: palette.secondary,
        tertiary: palette.tertiary,
        brightness: palette.brightness == Brightness.dark ? 'dark' : 'light',
        lightOverlay: palette.lightOverlay,
        darkOverlay: palette.darkOverlay,
        blur: palette.blur,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = widget.controller.imageTheme?.id == widget.preset.id;
    final palette = _palette;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: active
              ? theme.colorScheme.primary.withValues(alpha: 0.7)
              : theme.colorScheme.outlineVariant,
          width: active ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 190,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(widget.preset.preview, fit: BoxFit.cover),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.15),
                        Colors.black.withValues(alpha: 0.72),
                      ],
                      stops: const [0.25, 0.55, 1],
                    ),
                  ),
                ),
                Positioned(
                  top: 12,
                  left: 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      '自动取色',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                if (active)
                  Positioned(
                    top: 12,
                    right: 14,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '使用中',
                        style: TextStyle(
                          color: theme.colorScheme.onPrimary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 14,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.preset.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.preset.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Row(
              children: [
                if (palette == null)
                  Text(
                    _error == null ? '正在从图片提取颜色…' : '取色失败',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: _error == null
                          ? theme.colorScheme.outline
                          : theme.colorScheme.error,
                    ),
                  )
                else ...[
                  _Swatch(color: Color(palette.primary), label: '主色'),
                  const SizedBox(width: 8),
                  _Swatch(color: Color(palette.secondary), label: '次色'),
                  const SizedBox(width: 8),
                  _Swatch(color: Color(palette.tertiary), label: '点缀'),
                ],
                const Spacer(),
                if (active)
                  OutlinedButton(
                    onPressed: () => widget.controller.applyImageTheme(null),
                    child: const Text('关闭图片主题'),
                  )
                else
                  FilledButton(
                    onPressed: _palette == null ? null : _apply,
                    child: const Text('应用'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
        ),
        const SizedBox(width: 4),
        Text(label, style: theme.textTheme.labelSmall),
      ],
    );
  }
}
