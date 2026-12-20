import 'package:material_ui/material_ui.dart';

import 'core/app_controller.dart';
import 'ui/home_page.dart';

void main() {
  runApp(GzSpaceApp(controller: AppController()));
}

class GzSpaceApp extends StatefulWidget {
  const GzSpaceApp({super.key, required this.controller});

  final AppController controller;

  @override
  State<GzSpaceApp> createState() => _GzSpaceAppState();
}

class _GzSpaceAppState extends State<GzSpaceApp> {
  @override
  void initState() {
    super.initState();
    widget.controller.bootstrap();
  }

  @override
  void dispose() {
    widget.controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF4C6FFF);
    return MaterialApp(
      title: 'GZSpace',
      debugShowCheckedModeBanner: false,
      // 默认白天模式（不跟随系统），夜间主题留着备用。
      theme: _buildTheme(seed, Brightness.light),
      darkTheme: _buildTheme(seed, Brightness.dark),
      themeMode: ThemeMode.light,
      home: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          if (widget.controller.booting) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          return HomePage(controller: widget.controller);
        },
      ),
    );
  }
}

/// 统一的视觉语言：AppBar 无阴影、分隔线很浅、标题偏小 —— 让内容本身吸引注意。
ThemeData _buildTheme(Color seed, Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 52,
      centerTitle: false,
      titleTextStyle: base.textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      thickness: 1,
      space: 1,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: TextStyle(color: scheme.onInverseSurface),
    ),
  );
}
