import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../core/app_controller.dart';
import '../core/image_theme.dart';
import 'image_theme_extractor.dart';

/// 外观页的「自定义图片」卡片：导入本地图片并自动取色。
class ImportedImageThemeCard extends StatefulWidget {
  const ImportedImageThemeCard({super.key, required this.controller});

  final AppController controller;

  @override
  State<ImportedImageThemeCard> createState() => _ImportedImageThemeCardState();
}

class _ImportedImageThemeCardState extends State<ImportedImageThemeCard> {
  ExtractedImageTheme? _palette;
  String? _previewPath;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final active = widget.controller.imageTheme;
    if (active?.filePath != null) {
      _previewPath = active!.filePath;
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
    }
  }

  Future<void> _import() async {
    if (_busy) return;
    final picked = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: '图片',
          extensions: ['jpg', 'jpeg', 'png', 'webp', 'bmp', 'gif'],
          mimeTypes: ['image/*'],
        ),
      ],
    );
    if (picked == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final support = await getApplicationSupportDirectory();
      final dir = Directory('${support.path}/themes');
      if (!await dir.exists()) await dir.create(recursive: true);
      final dot = picked.name.lastIndexOf('.');
      final extension = dot < 0 ? '.img' : picked.name.substring(dot);
      final copy = File(
        '${dir.path}/custom_${DateTime.now().millisecondsSinceEpoch}$extension',
      );
      await File(picked.path).copy(copy.path);
      final palette = await ImageThemeExtractor.fromFile(
        copy.path,
        tuning: widget.controller.imageTuning,
      );
      if (!mounted) return;
      widget.controller.applyImageTheme(
        ImageThemeSelection(
          id: 'custom',
          name: picked.name,
          asset: '',
          filePath: copy.path,
          primary: palette.primary,
          secondary: palette.secondary,
          tertiary: palette.tertiary,
          brightness: palette.brightness == Brightness.dark ? 'dark' : 'light',
          lightOverlay: palette.lightOverlay,
          darkOverlay: palette.darkOverlay,
          blur: palette.blur,
        ),
      );
      setState(() {
        _previewPath = copy.path;
        _palette = palette;
        _busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '导入失败：$error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = widget.controller.imageTheme;
    final isActive = active?.filePath != null;
    final palette = _palette;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isActive
              ? theme.colorScheme.primary.withValues(alpha: 0.7)
              : theme.colorScheme.outlineVariant,
          width: isActive ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 170,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_previewPath != null)
                  Image.file(
                    File(_previewPath!),
                    fit: BoxFit.cover,
                    cacheWidth: 1200,
                    errorBuilder: (_, _, _) => _placeholder(theme),
                  )
                else
                  _placeholder(theme),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.15),
                        Colors.black.withValues(alpha: 0.68),
                      ],
                      stops: const [0.3, 0.6, 1],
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
                      '自定义图片',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                if (isActive)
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
                        active?.name ?? '选择一张本地图片',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isActive ? '已按图片亮度自动适配明暗遮罩' : '导入后自动取色，并生成明暗主题',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 12,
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
                    _error ?? '还没有导入图片',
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
                if (isActive)
                  TextButton(
                    onPressed: () => widget.controller.applyImageTheme(null),
                    child: const Text('关闭'),
                  ),
                const SizedBox(width: 4),
                FilledButton(
                  onPressed: _busy ? null : _import,
                  child: Text(
                    _busy
                        ? '取色中…'
                        : isActive
                        ? '更换图片'
                        : '导入图片',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _placeholder(ThemeData theme) {
    final dark = theme.brightness == Brightness.dark;
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [const Color(0xFF232733), const Color(0xFF3A4152)]
              : [const Color(0xFFE9EDF7), const Color(0xFFD4DDF0)],
        ),
      ),
      child: Icon(
        Icons.add_photo_alternate_outlined,
        size: 42,
        color: theme.colorScheme.outline,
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
