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

/// 图片主题的遮罩微调参数。
class ImageThemeTuning {
  const ImageThemeTuning({
    this.contrastTarget = 4.5,
    this.brightnessThreshold = 0.5,
    this.extraOverlay = -0.15,
    this.lightFloor = 0.5,
    this.surfaceOpacity = 0.62,
    this.autoSurfaceOpacity = true,
    this.autoShowThrough = 0.15,
    this.primaryTone = 48,
    this.primaryMinChroma = 24,
    this.primaryMaxChroma = 64,
    this.secondaryTone = 55,
    this.secondaryMinChroma = 16,
    this.secondaryMaxChroma = 44,
    this.tertiaryTone = 58,
    this.tertiaryMinChroma = 20,
    this.tertiaryMaxChroma = 52,
    this.lightMaxOverlay = 0.85,
    this.darkMinOverlay = 0.30,
    this.darkMaxOverlay = 0.90,
    this.overlayMin = 0.05,
    this.overlayMax = 0.95,
    this.lightTextColor = 0xFF1C1B1F,
    this.darkTextColor = 0xFFE6E1E5,
    this.darkTint = 0.10,
    this.lightTint = 0.06,
    this.statsWidth = 160,
    this.cacheWidth = 1280,
    this.binaryIterations = 24,
    this.surfaceMin = 0.25,
    this.surfaceMax = 0.95,
  });

  /// WCAG 目标：3.0 / 4.5 / 7.0。
  final double contrastTarget;

  /// 感知亮度 >= 这个值算亮图（反衬用黑雾）。
  final double brightnessThreshold;

  /// 在所有计算结果上整体加减的遮罩量（-0.15 ~ +0.15）。
  final double extraOverlay;

  /// 浅色模式最低遮罩，防止数学够但视觉仍花。
  final double lightFloor;

  /// 所有界面表面（卡片、菜单、选中行）的统一不透明度。
  final double surfaceOpacity;

  /// 按遮罩强度自动计算表面不透明度。
  final bool autoSurfaceOpacity;

  /// 自动计算的基准：卡片下最多透出多少图片。
  final double autoShowThrough;

  final double primaryTone, primaryMinChroma, primaryMaxChroma;
  final double secondaryTone, secondaryMinChroma, secondaryMaxChroma;
  final double tertiaryTone, tertiaryMinChroma, tertiaryMaxChroma;
  final double lightMaxOverlay, darkMinOverlay, darkMaxOverlay;
  final double overlayMin, overlayMax;
  final int lightTextColor, darkTextColor;
  final double darkTint, lightTint;
  final int statsWidth, cacheWidth, binaryIterations;
  final double surfaceMin, surfaceMax;

  static double autoSurfaceAlpha(
    double scrimAlpha, {
    double showThrough = 0.15,
  }) {
    final scrim = scrimAlpha.clamp(0.0, 0.9);
    final target = showThrough.clamp(0.02, 0.4);
    return (1 - target / (1 - scrim)).clamp(0.0, 1.0);
  }

  ImageThemeTuning copyWith({
    double? contrastTarget,
    double? brightnessThreshold,
    double? extraOverlay,
    double? lightFloor,
    double? surfaceOpacity,
    bool? autoSurfaceOpacity,
    double? autoShowThrough,
    double? primaryTone,
    double? primaryMinChroma,
    double? primaryMaxChroma,
    double? secondaryTone,
    double? secondaryMinChroma,
    double? secondaryMaxChroma,
    double? tertiaryTone,
    double? tertiaryMinChroma,
    double? tertiaryMaxChroma,
    double? lightMaxOverlay,
    double? darkMinOverlay,
    double? darkMaxOverlay,
    double? overlayMin,
    double? overlayMax,
    int? lightTextColor,
    int? darkTextColor,
    double? darkTint,
    double? lightTint,
    int? statsWidth,
    int? cacheWidth,
    int? binaryIterations,
    double? surfaceMin,
    double? surfaceMax,
  }) => ImageThemeTuning(
    contrastTarget: contrastTarget ?? this.contrastTarget,
    brightnessThreshold: brightnessThreshold ?? this.brightnessThreshold,
    extraOverlay: extraOverlay ?? this.extraOverlay,
    lightFloor: lightFloor ?? this.lightFloor,
    surfaceOpacity: surfaceOpacity ?? this.surfaceOpacity,
    autoSurfaceOpacity: autoSurfaceOpacity ?? this.autoSurfaceOpacity,
  );

  Map<String, dynamic> toJson() => {
    'contrast_target': contrastTarget,
    'brightness_threshold': brightnessThreshold,
    'extra_overlay': extraOverlay,
    'light_floor': lightFloor,
    'surface_opacity': surfaceOpacity,
    'auto_surface_opacity': autoSurfaceOpacity,
    'auto_show_through': autoShowThrough,
    'primary_tone': primaryTone,
    'primary_min_chroma': primaryMinChroma,
    'primary_max_chroma': primaryMaxChroma,
    'secondary_tone': secondaryTone,
    'secondary_min_chroma': secondaryMinChroma,
    'secondary_max_chroma': secondaryMaxChroma,
    'tertiary_tone': tertiaryTone,
    'tertiary_min_chroma': tertiaryMinChroma,
    'tertiary_max_chroma': tertiaryMaxChroma,
    'light_max_overlay': lightMaxOverlay,
    'dark_min_overlay': darkMinOverlay,
    'dark_max_overlay': darkMaxOverlay,
    'overlay_min': overlayMin,
    'overlay_max': overlayMax,
    'light_text_color': lightTextColor,
    'dark_text_color': darkTextColor,
    'dark_tint': darkTint,
    'light_tint': lightTint,
    'stats_width': statsWidth,
    'cache_width': cacheWidth,
    'binary_iterations': binaryIterations,
    'surface_min': surfaceMin,
    'surface_max': surfaceMax,
  };

  factory ImageThemeTuning.fromJson(Map<String, dynamic> json) =>
      ImageThemeTuning(
        contrastTarget: (json['contrast_target'] as num?)?.toDouble() ?? 4.5,
        brightnessThreshold:
            (json['brightness_threshold'] as num?)?.toDouble() ?? 0.5,
        extraOverlay: (json['extra_overlay'] as num?)?.toDouble() ?? -0.15,
        lightFloor: (json['light_floor'] as num?)?.toDouble() ?? 0.5,
        surfaceOpacity: (json['surface_opacity'] as num?)?.toDouble() ?? 0.62,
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
