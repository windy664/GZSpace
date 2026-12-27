import 'package:material_ui/material_ui.dart';

/// 模型品牌图标（来自 Lobe Icons，MIT；见 `assets/model_icons/LICENSE`）。
///
/// 模型 id 只有路由名，所以按子串猜品牌；认不出来的用通用图标兜底。
class ModelBrandIcon extends StatelessWidget {
  const ModelBrandIcon({super.key, required this.model, this.size = 16});

  final String model;
  final double size;

  @override
  Widget build(BuildContext context) {
    final brand = _brandFor(model);
    final theme = Theme.of(context);
    if (brand == null) {
      return Icon(
        Icons.auto_awesome_outlined,
        size: size,
        color: theme.colorScheme.outline,
      );
    }
    final image = Image.asset(
      'assets/model_icons/${brand.asset}.png',
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
    );
    if (!brand.mono) {
      return SizedBox.square(dimension: size, child: image);
    }
    // 单色图标（OpenAI / pi）跟随主题；彩色品牌图标保持原色。
    return ColorFiltered(
      colorFilter: ColorFilter.mode(
        theme.colorScheme.onSurfaceVariant,
        BlendMode.srcIn,
      ),
      child: SizedBox.square(dimension: size, child: image),
    );
  }

  static _ModelBrand? _brandFor(String raw) {
    final value = raw.toLowerCase();
    if (value.contains('deepseek')) {
      return const _ModelBrand('deepseek-color');
    }
    if (value.contains('qwen') || value.contains('tongyi')) {
      return const _ModelBrand('qwen-color');
    }
    if (value.contains('doubao')) {
      return const _ModelBrand('doubao-color');
    }
    if (value.contains('glm')) {
      return const _ModelBrand('chatglm-color');
    }
    if (value.contains('kimi') || value.contains('moonshot')) {
      return const _ModelBrand('kimi-color');
    }
    if (value.contains('wenxin')) {
      return const _ModelBrand('wenxin-color');
    }
    if (value.contains('intern') || value.contains('sage')) {
      return const _ModelBrand('internlm-color');
    }
    if (value.contains('codex')) {
      return const _ModelBrand('codex-color');
    }
    if (value == 'pi' || value.startsWith('pi/') || value.endsWith('/pi')) {
      return const _ModelBrand('pi', mono: true);
    }
    if (value.contains('gpt') || value.contains('openai')) {
      return const _ModelBrand('openai', mono: true);
    }
    return null;
  }
}

class _ModelBrand {
  const _ModelBrand(this.asset, {this.mono = false});

  final String asset;
  final bool mono;
}
