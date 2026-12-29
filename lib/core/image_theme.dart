/// 图片主题：背景图 + 从图片里提取的三色 + 遮罩参数。
///
/// 这里只存整数 ARGB，不依赖 Flutter；主题生成在 UI 层完成。
class ImageThemeSelection {
  const ImageThemeSelection({
    required this.id,
    required this.name,
    required this.asset,
    this.filePath,
    required this.primary,
    required this.secondary,
    required this.tertiary,
    this.brightness = 'light',
    required this.lightOverlay,
    required this.darkOverlay,
    this.blur = 4,
  });

  final String id;
  final String name;
  final String asset;

  /// 用户导入的本地图片；为空时使用 [asset]。
  final String? filePath;
  final int primary;
  final int secondary;
  final int tertiary;

  /// 图片自动决定：light | dark。
  final String brightness;

  /// 浅色模式遮罩强度（白）。
  final double lightOverlay;

  /// 深色模式遮罩强度（黑）。
  final double darkOverlay;
  final double blur;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'asset': asset,
    if (filePath != null) 'file_path': filePath,
    'primary': primary,
    'secondary': secondary,
    'tertiary': tertiary,
    'brightness': brightness,
    'light_overlay': lightOverlay,
    'dark_overlay': darkOverlay,
    'blur': blur,
  };

  factory ImageThemeSelection.fromJson(Map<String, dynamic> json) =>
      ImageThemeSelection(
        id: '${json['id'] ?? ''}',
        name: '${json['name'] ?? ''}',
        asset: '${json['asset'] ?? ''}',
        filePath: (json['file_path'] as String?)?.trim().isEmpty == true
            ? null
            : json['file_path'] as String?,
        primary: (json['primary'] as num?)?.toInt() ?? 0xFF4F7FD1,
        secondary: (json['secondary'] as num?)?.toInt() ?? 0xFFC77FA6,
        tertiary: (json['tertiary'] as num?)?.toInt() ?? 0xFF36A9D8,
        brightness: json['brightness'] == 'dark' ? 'dark' : 'light',
        lightOverlay:
            ((json['light_overlay'] as num?)?.toDouble() ??
                    ((json['overlay'] as num?)?.toDouble() ?? 0.58) * 0.82)
                .clamp(0.12, 0.85),
        darkOverlay:
            ((json['dark_overlay'] as num?)?.toDouble() ??
                    (json['overlay'] as num?)?.toDouble() ??
                    0.58)
                .clamp(0.3, 0.85),
        blur: ((json['blur'] as num?)?.toDouble() ?? 4).clamp(0, 8),
      );
}

/// 一张内置图片主题的元数据。
class ImageThemePreset {
  const ImageThemePreset({
    required this.id,
    required this.name,
    required this.description,
    required this.asset,
    required this.preview,
  });

  final String id;
  final String name;
  final String description;
  final String asset;
  final String preview;
}

const aquaMaidTheme = ImageThemePreset(
  id: 'aqua_maid',
  name: '海雾少女',
  description: '粉蓝海雾与猫耳少女，自动从背景提取主题色。',
  asset: 'assets/themes/aqua_maid/background.webp',
  preview: 'assets/themes/aqua_maid/preview.webp',
);

const springCampusTheme = ImageThemePreset(
  id: 'spring_campus',
  name: '春日校园',
  description: '粉花、白楼与远山，自动从背景提取春日配色。',
  asset: 'assets/themes/spring_campus/background.webp',
  preview: 'assets/themes/spring_campus/preview.webp',
);
