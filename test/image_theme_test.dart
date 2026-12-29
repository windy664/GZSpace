import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/image_theme.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/image_theme_card.dart';
import 'package:gzspace/ui/image_theme_extractor.dart';

class _Noop implements Ru41Transport {
  @override
  String get label => 'noop';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async =>
      null;
  @override
  Stream<TransportEvent> events({int? after}) => const Stream.empty();
  @override
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) =>
      const Stream.empty();
  @override
  Future<void> dispose() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('从海雾少女背景自动提取三个色', () async {
    final palette = await ImageThemeExtractor.fromAsset(aquaMaidTheme.asset);
    expect(palette.primary & 0xFF000000, 0xFF000000);
    expect(palette.secondary & 0xFF000000, 0xFF000000);
    expect(palette.tertiary & 0xFF000000, 0xFF000000);
    expect(palette.lightOverlay, inInclusiveRange(0.05, 0.85));
    expect(palette.darkOverlay, inInclusiveRange(0.3, 0.85));
    expect(palette.brightness, Brightness.dark);
    expect(palette.blur, greaterThan(0));
    expect({palette.primary, palette.secondary, palette.tertiary}.length, 3);
  });

  test('春日校园也能自动提取三色', () async {
    final palette = await ImageThemeExtractor.fromAsset(
      springCampusTheme.asset,
    );
    expect({palette.primary, palette.secondary, palette.tertiary}.length, 3);
    expect(palette.lightOverlay, inInclusiveRange(0.05, 0.85));
    expect(palette.darkOverlay, inInclusiveRange(0.3, 0.85));
  });

  test('从本地图片文件取色', () async {
    final dir = await Directory.systemTemp.createTemp('gzspace_theme');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/custom.webp');
    await File(aquaMaidTheme.asset).copy(file.path);
    final palette = await ImageThemeExtractor.fromFile(file.path);
    expect({palette.primary, palette.secondary, palette.tertiary}.length, 3);
    expect(palette.lightOverlay, inInclusiveRange(0.05, 0.85));
  });

  test('遮罩微调参数会影响结果', () async {
    final base = await ImageThemeExtractor.fromAsset(springCampusTheme.asset);
    final stricter = await ImageThemeExtractor.fromAsset(
      springCampusTheme.asset,
      tuning: const ImageThemeTuning(contrastTarget: 7, extraOverlay: 0.05),
    );
    expect(stricter.darkOverlay, greaterThan(base.darkOverlay));
  });

  test('ImageThemeTuning JSON 往返', () {
    const tuning = ImageThemeTuning(
      contrastTarget: 7,
      brightnessThreshold: 0.42,
      extraOverlay: -0.08,
      lightFloor: 0.6,
    );
    final restored = ImageThemeTuning.fromJson(tuning.toJson());
    expect(restored.contrastTarget, 7);
    expect(restored.brightnessThreshold, 0.42);
    expect(restored.extraOverlay, -0.08);
    expect(restored.lightFloor, 0.6);
  });

  test('ImageThemeSelection JSON 往返', () {
    const theme = ImageThemeSelection(
      id: 'aqua_maid',
      name: '海雾少女',
      asset: 'assets/themes/aqua_maid/background.webp',
      primary: 0xFF4573B5,
      secondary: 0xFF9F7894,
      tertiary: 0xFF209AA0,
      lightOverlay: 0.45,
      darkOverlay: 0.65,
      blur: 24,
    );
    final restored = ImageThemeSelection.fromJson(theme.toJson());
    expect(restored.id, theme.id);
    expect(restored.primary, theme.primary);
    expect(restored.lightOverlay, theme.lightOverlay);
  });

  testWidgets('外观卡片可关闭当前图片主题', (tester) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = AppController(_Noop());
    addTearDown(controller.dispose);
    controller.imageTheme = const ImageThemeSelection(
      id: 'aqua_maid',
      name: '海雾少女',
      asset: 'assets/themes/aqua_maid/background.webp',
      primary: 0xFF4573B5,
      secondary: 0xFF9F7894,
      tertiary: 0xFF209AA0,
      lightOverlay: 0.45,
      darkOverlay: 0.65,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 700,
            child: ImageThemeCard(
              controller: controller,
              preset: aquaMaidTheme,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('海雾少女'), findsOneWidget);
    expect(find.text('使用中'), findsOneWidget);
    expect(find.text('关闭图片主题'), findsOneWidget);

    await tester.tap(find.text('关闭图片主题'));
    await tester.pumpAndSettle();
    expect(controller.imageTheme, isNull);
  });
}
