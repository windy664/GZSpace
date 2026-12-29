import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

class ExtractedImageTheme {
  const ExtractedImageTheme({
    required this.primary,
    required this.secondary,
    required this.tertiary,
    required this.overlay,
    required this.blur,
  });

  final int primary;
  final int secondary;
  final int tertiary;
  final double overlay;
  final double blur;
}

/// 从背景图提取主色，再用 HCT 做适合 UI 的色调映射。
///
/// 取色在缩小到 160px 的图上做，避免 4800×2700 原图卡住主线程。
class ImageThemeExtractor {
  ImageThemeExtractor._();

  static final _cache = <String, ExtractedImageTheme>{};

  static Future<ExtractedImageTheme> fromAsset(String asset) async {
    final cached = _cache[asset];
    if (cached != null) return cached;
    final data = await rootBundle.load(asset);
    final theme = await extractImageThemeFromBytes(data.buffer.asUint8List());
    _cache[asset] = theme;
    return theme;
  }

  static double hueDelta(double a, double b) {
    final delta = (a - b).abs() % 360;
    return delta > 180 ? 360 - delta : delta;
  }

  static int toneColor(
    int argb, {
    required double tone,
    required double minChroma,
    required double maxChroma,
  }) {
    final hct = Hct.fromInt(argb);
    final chroma = hct.chroma.clamp(minChroma, maxChroma);
    return Hct.from(hct.hue, chroma, tone).toInt();
  }
}

/// 实际解码 + 量化入口；分离出来方便以后改成 isolate。
Future<ExtractedImageTheme> extractImageThemeFromBytes(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes, targetWidth: 160);
  final frame = await codec.getNextFrame();
  final image = frame.image;
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  if (data == null) {
    return const ExtractedImageTheme(
      primary: 0xFF4F7FD1,
      secondary: 0xFFC77FA6,
      tertiary: 0xFF36A9D8,
      overlay: 0.74,
      blur: 4,
    );
  }
  final pixels = <int>[];
  var lumaTotal = 0.0;
  var lumaCount = 0;
  for (var i = 0; i + 3 < data.lengthInBytes; i += 4) {
    final r = data.getUint8(i);
    final g = data.getUint8(i + 1);
    final b = data.getUint8(i + 2);
    final a = data.getUint8(i + 3);
    if (a < 128) continue;
    final argb = (a << 24) | (r << 16) | (g << 8) | b;
    pixels.add(argb);
    lumaTotal += (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255;
    lumaCount++;
  }
  if (pixels.isEmpty) {
    return const ExtractedImageTheme(
      primary: 0xFF4F7FD1,
      secondary: 0xFFC77FA6,
      tertiary: 0xFF36A9D8,
      overlay: 0.74,
      blur: 4,
    );
  }

  final quantized = await QuantizerCelebi().quantize(pixels, 28);
  final ranked = Score.score(quantized.colorToCount, desired: 16);
  final candidates = <({int argb, double hue, double chroma, double tone})>[];
  for (final argb in ranked) {
    final hct = Hct.fromInt(argb);
    if (hct.chroma < 8 || hct.tone < 12 || hct.tone > 92) continue;
    candidates.add((
      argb: argb,
      hue: hct.hue,
      chroma: hct.chroma,
      tone: hct.tone,
    ));
  }
  if (candidates.isEmpty) {
    return ExtractedImageTheme(
      primary: 0xFF4F7FD1,
      secondary: 0xFFC77FA6,
      tertiary: 0xFF36A9D8,
      overlay: (lumaTotal / lumaCount) > 0.6 ? 0.58 : 0.50,
      blur: 4,
    );
  }

  // Score 只保留“适合当主色”的少数颜色，容易漏掉画面里的点缀色。
  // 第三色从全部量化色里挑：色相离主/次足够远，且有一定像素占比。
  final allCandidates =
      <({int argb, double hue, double chroma, double tone, int population})>[];
  for (final entry in quantized.colorToCount.entries) {
    if (entry.value < 20) continue;
    final hct = Hct.fromInt(entry.key);
    if (hct.chroma < 12 || hct.tone < 20 || hct.tone > 95) continue;
    allCandidates.add((
      argb: entry.key,
      hue: hct.hue,
      chroma: hct.chroma,
      tone: hct.tone,
      population: entry.value,
    ));
  }

  final primary = candidates.first;
  var secondary = candidates
      .skip(1)
      .where((item) => ImageThemeExtractor.hueDelta(item.hue, primary.hue) > 28)
      .firstOrNull;
  secondary ??= candidates.skip(1).firstOrNull;
  final secondaryColor =
      secondary ?? (argb: 0xFFC77FA6, hue: 330.0, chroma: 30.0, tone: 55.0);
  final tertiaryPool =
      allCandidates
          .where(
            (item) =>
                ImageThemeExtractor.hueDelta(item.hue, primary.hue) > 35 &&
                ImageThemeExtractor.hueDelta(item.hue, secondaryColor.hue) > 35,
          )
          .toList()
        ..sort((a, b) => b.chroma.compareTo(a.chroma));
  final tertiaryColor =
      tertiaryPool.firstOrNull ??
      (
        argb: Hct.from((primary.hue + 120) % 360, 40, 55).toInt(),
        hue: (primary.hue + 120) % 360,
        chroma: 40.0,
        tone: 55.0,
        population: 0,
      );

  final averageLuma = lumaTotal / lumaCount;
  return ExtractedImageTheme(
    primary: ImageThemeExtractor.toneColor(
      primary.argb,
      tone: 48,
      minChroma: 24,
      maxChroma: 64,
    ),
    secondary: ImageThemeExtractor.toneColor(
      secondaryColor.argb,
      tone: 55,
      minChroma: 16,
      maxChroma: 44,
    ),
    tertiary: ImageThemeExtractor.toneColor(
      tertiaryColor.argb,
      tone: 58,
      minChroma: 22,
      maxChroma: 52,
    ),
    overlay: averageLuma > 0.62
        ? 0.58
        : averageLuma > 0.4
        ? 0.54
        : 0.50,
    blur: 4,
  );
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    if (!iterator.moveNext()) return null;
    return iterator.current;
  }
}
