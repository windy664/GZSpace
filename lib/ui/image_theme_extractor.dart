import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_color_utilities/material_color_utilities.dart';
import 'package:material_ui/material_ui.dart';
import 'package:palette_generator_plus/palette_generator_plus.dart';

import '../core/image_theme.dart';

class ExtractedImageTheme {
  const ExtractedImageTheme({
    required this.primary,
    required this.secondary,
    required this.tertiary,
    required this.brightness,
    required this.lightOverlay,
    required this.darkOverlay,
    required this.blur,
  });

  final int primary;
  final int secondary;
  final int tertiary;
  final Brightness brightness;
  final double lightOverlay;
  final double darkOverlay;
  final double blur;
}

/// 用 palette_generator_plus 取色，用 WCAG 对比度反推遮罩强度。
class ImageThemeExtractor {
  ImageThemeExtractor._();

  static final _cache = <String, ExtractedImageTheme>{};

  static Future<ExtractedImageTheme> fromAsset(
    String asset, {
    ImageThemeTuning tuning = const ImageThemeTuning(),
  }) async {
    final key = 'asset:$asset:${tuning.toJson()}';
    final cached = _cache[key];
    if (cached != null) return cached;
    final data = await rootBundle.load(asset);
    final palette = await PaletteGenerator.fromImageProvider(
      ResizeImage(AssetImage(asset), width: 240),
      maximumColorCount: 24,
      runInIsolate: false,
      filters: const [],
      timeout: Duration.zero,
    );
    final luma = await _luminanceStats(
      data.buffer.asUint8List(),
      targetWidth: tuning.statsWidth,
    );
    final theme = _fromPalette(palette, luma, tuning);
    _cache[key] = theme;
    return theme;
  }

  static Future<ExtractedImageTheme> fromFile(
    String path, {
    ImageThemeTuning tuning = const ImageThemeTuning(),
  }) async {
    final file = File(path);
    final stamp = await file.lastModified();
    final key = 'file:$path:${stamp.millisecondsSinceEpoch}:${tuning.toJson()}';
    final cached = _cache[key];
    if (cached != null) return cached;
    final bytes = await file.readAsBytes();
    final palette = await PaletteGenerator.fromImageProvider(
      ResizeImage(FileImage(file), width: 240),
      maximumColorCount: 24,
      runInIsolate: false,
      filters: const [],
      timeout: Duration.zero,
    );
    final luma = await _luminanceStats(bytes, targetWidth: tuning.statsWidth);
    final theme = _fromPalette(palette, luma, tuning);
    _cache[key] = theme;
    return theme;
  }

  static Future<({double p05, double p95, double mean})> _luminanceStats(
    Uint8List data, {
    int targetWidth = 160,
  }) async {
    final codec = await ui.instantiateImageCodec(data, targetWidth: 160);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    if (bytes == null) return (p05: 0.5, p95: 0.5, mean: 0.5);
    final values = <double>[];
    var perceivedTotal = 0.0;
    for (var i = 0; i + 3 < bytes.lengthInBytes; i += 4) {
      if (bytes.getUint8(i + 3) < 128) continue;
      final r = bytes.getUint8(i);
      final g = bytes.getUint8(i + 1);
      final b = bytes.getUint8(i + 2);
      values.add(relativeLuminance(Color.fromARGB(255, r, g, b)));
      perceivedTotal += (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255;
    }
    if (values.isEmpty) return (p05: 0.5, p95: 0.5, mean: 0.5);
    values.sort();
    double at(double p) =>
        values[((values.length - 1) * p).round().clamp(0, values.length - 1)];
    // 用 gamma 编码后的感知亮度判断“亮图/暗图”，不用线性 WCAG 亮度。
    final mean = perceivedTotal / values.length;
    return (p05: at(0.05), p95: at(0.95), mean: mean);
  }

  static ExtractedImageTheme _fromPalette(
    PaletteGenerator palette,
    ({double p05, double p95, double mean}) luma,
    ImageThemeTuning tuning,
  ) {
    final colors = [
      for (final item in palette.paletteColors)
        if (item.color.a > 0.5) item.color,
    ];
    if (colors.isEmpty) return _fallback();

    final primary =
        palette.vibrantColor?.color ??
        palette.dominantColor?.color ??
        colors.first;
    final secondary =
        palette.mutedColor?.color ??
        palette.darkMutedColor?.color ??
        _deriveHue(primary, 120);
    final tertiary =
        palette.lightVibrantColor?.color ??
        palette.lightMutedColor?.color ??
        _deriveHue(primary, 240);

    // 用图片真实亮度分位数 + WCAG 4.5:1 反推遮罩，而不是手调目标值。
    final lightOverlay = _minimumScrim(
      imageLuminance: luma.p05,
      whiteScrim: true,
      textLuminance: relativeLuminance(const Color(0xFF1C1B1F)),
      target: tuning.contrastTarget,
      iterations: tuning.binaryIterations,
    ).clamp(tuning.lightFloor, tuning.lightMaxOverlay);
    final darkOverlay = _minimumScrim(
      imageLuminance: luma.p95,
      whiteScrim: false,
      textLuminance: relativeLuminance(const Color(0xFFE6E1E5)),
      target: tuning.contrastTarget,
      iterations: tuning.binaryIterations,
    ).clamp(tuning.darkMinOverlay, tuning.darkMaxOverlay);

    return ExtractedImageTheme(
      primary: _tone(
        primary,
        tone: tuning.primaryTone,
        minChroma: tuning.primaryMinChroma,
        maxChroma: tuning.primaryMaxChroma,
      ),
      secondary: _tone(
        secondary,
        tone: tuning.secondaryTone,
        minChroma: tuning.secondaryMinChroma,
        maxChroma: tuning.secondaryMaxChroma,
      ),
      tertiary: _tone(
        tertiary,
        tone: tuning.tertiaryTone,
        minChroma: tuning.tertiaryMinChroma,
        maxChroma: tuning.tertiaryMaxChroma,
      ),
      // 反衬：亮图用黑雾 + 浅色字，暗图用白雾 + 深色字。
      brightness: luma.mean >= tuning.brightnessThreshold
          ? Brightness.dark
          : Brightness.light,
      lightOverlay: (lightOverlay + tuning.extraOverlay).clamp(
        tuning.overlayMin,
        tuning.overlayMax,
      ),
      darkOverlay: (darkOverlay + tuning.extraOverlay).clamp(
        tuning.overlayMin,
        tuning.overlayMax,
      ),
      blur: 4,
    );
  }

  static Color _deriveHue(Color base, double delta) {
    final hct = Hct.fromInt(base.toARGB32());
    return Color(
      Hct.from((hct.hue + delta) % 360, hct.chroma.clamp(20, 60), 55).toInt(),
    );
  }

  static int _tone(
    Color color, {
    required double tone,
    required double minChroma,
    required double maxChroma,
  }) {
    final hct = Hct.fromInt(color.toARGB32());
    return Hct.from(
      hct.hue,
      hct.chroma.clamp(minChroma, maxChroma),
      tone,
    ).toInt();
  }

  /// 二分找最低遮罩 alpha，使合成背景与文字的对比度达到 WCAG 目标。
  ///
  /// 遮罩是纯白/纯黑，因此只依赖亮度，不需要把颜色重新合成。
  static double _minimumScrim({
    required double imageLuminance,
    required bool whiteScrim,
    required double textLuminance,
    required double target,
    int iterations = 24,
  }) {
    var low = 0.0;
    var high = 1.0;
    for (var i = 0; i < iterations; i++) {
      final mid = (low + high) / 2;
      final background = whiteScrim
          ? mid + (1 - mid) * imageLuminance
          : (1 - mid) * imageLuminance;
      final a = textLuminance + 0.05;
      final b = background + 0.05;
      final ratio = a > b ? a / b : b / a;
      if (ratio >= target) {
        high = mid;
      } else {
        low = mid;
      }
    }
    return high.clamp(0.0, 1.0);
  }

  static ExtractedImageTheme _fallback() => const ExtractedImageTheme(
    primary: 0xFF4F7FD1,
    secondary: 0xFFC77FA6,
    tertiary: 0xFF36A9D8,
    brightness: Brightness.light,
    lightOverlay: 0.50,
    darkOverlay: 0.65,
    blur: 4,
  );
}
