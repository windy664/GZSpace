import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/ui/model_icons.dart';

String? _assetOf(WidgetTester tester, String model) {
  final image = tester
      .widgetList<Image>(find.byType(Image))
      .firstWhere(
        (widget) =>
            (widget.image as AssetImage).assetName.contains('model_icons'),
      );
  return (image.image as AssetImage).assetName;
}

void main() {
  testWidgets('模型 id 映射到品牌图标', (tester) async {
    final models = {
      'polymas/deepseek-v4.1-flash': 'deepseek-color.png',
      'polymas/qwen3.8-max': 'qwen-color.png',
      'polymas/Doubao-Seed-2.1-pro': 'doubao-color.png',
      'polymas/glm-5.3': 'chatglm-color.png',
      'polymas/kimi-k3.1-pro': 'kimi-color.png',
      'polymas/kg-wenxin': 'wenxin-color.png',
      'intern/Sage-S2.1-Flash': 'internlm-color.png',
      'codex': 'codex-color.png',
      'pi': 'pi.png',
    };
    for (final entry in models.entries) {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(child: ModelBrandIcon(model: entry.key)),
        ),
      );
      await tester.pump();
      expect(
        _assetOf(tester, entry.key),
        endsWith(entry.value),
        reason: entry.key,
      );
    }
  });

  testWidgets('认不出的模型回退到通用图标', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: ModelBrandIcon(model: 'polymas/cxsjjc')),
      ),
    );
    await tester.pump();
    expect(find.byIcon(Icons.auto_awesome_outlined), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });
}
