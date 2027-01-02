import 'dart:async';
import 'dart:io';

import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:gpt_markdown/gpt_markdown.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import 'core/app_controller.dart';
import 'core/image_theme.dart';
import 'platform/notifications.dart';
import 'platform/single_instance.dart';
import 'platform/tray.dart';
import 'ui/backdrop.dart';
import 'ui/image_theme_extractor.dart';
import 'ui/home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // OHOS 上 Platform.isLinux 可能为真，但 window_manager/tray 插件不可用。
  final ohos = Platform.operatingSystem == 'ohos';
  final desktop =
      !ohos && (Platform.isLinux || Platform.isWindows || Platform.isMacOS);
  // 桌面单实例：第二次启动只唤醒已有窗口（linux/windows/macos 一致）。
  SingleInstance? single;
  if (desktop) {
    single = SingleInstance();
    if (!await single.acquire()) {
      // 已通知主实例显示窗口，本进程直接退出。
      exit(0);
    }
  }
  // 桌面三端：统一初始窗口尺寸与最小尺寸，避免内容被压扁。
  if (desktop) {
    await windowManager.ensureInitialized();
    final options = WindowOptions(
      size: const Size(1280, 820),
      minimumSize: const Size(720, 560),
      center: true,
      title: 'GZSpace',
      // Linux 桌面由我们自己画窗口按钮；Windows/macOS 保留原生标题栏。
      titleBarStyle: Platform.isLinux
          ? TitleBarStyle.hidden
          : TitleBarStyle.normal,
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }
  // 窗口 ready 之后再挂激活监听（事件在 SingleInstance 里缓冲，不会丢）。
  Future<void> showWindow() async {
    try {
      await windowManager.show();
      await windowManager.focus();
    } catch (_) {
      // 窗口已销毁等情况：忽略。
    }
  }

  Future<void> quitApp() async {
    await AppTray.instance.dispose();
    try {
      await windowManager.destroy();
    } catch (_) {
      // 忽略：进程直接退出。
    }
    exit(0);
  }

  single?.activations.listen((_) => showWindow());
  // 桌面托盘：关窗口收进托盘，菜单可显示/退出（不可用时静默降级）。
  if (desktop) {
    await AppTray.instance.init(onShow: showWindow, onQuit: quitApp);
  }
  await Notifications.instance.init();
  // 首次启动申请通知权限（Android 13+ / iOS / macOS），被拒也不影响使用。
  // ⚠️ 不能 await：iOS 上这个 Future 要等用户点“允许/不允许”才完成，
  // 会把 runApp 和 AppController.bootstrap（FFI/local.start）一起卡住。
  unawaited(Notifications.instance.requestPermission());
  runApp(GzSpaceApp(controller: AppController()));
}

class GzSpaceApp extends StatefulWidget {
  const GzSpaceApp({super.key, required this.controller});

  final AppController controller;

  @override
  State<GzSpaceApp> createState() => _GzSpaceAppState();
}

class _GzSpaceAppState extends State<GzSpaceApp> {
  bool _themeRefreshStarted = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    widget.controller.bootstrap();
  }

  /// 恢复出图片主题后立刻重算，不等网络 refreshAll 跑完。
  void _onControllerChanged() {
    if (_themeRefreshStarted) return;
    if (widget.controller.imageTheme == null) return;
    _themeRefreshStarted = true;
    _refreshImageTheme();
  }

  /// 图片主题的参数升级后，启动时自动按新算法重算一次，老配置不用手动重选。
  Future<void> _refreshImageTheme() async {
    final active = widget.controller.imageTheme;
    if (active == null) return;
    try {
      final tuning = widget.controller.imageTuning;
      final palette = active.filePath != null
          ? await ImageThemeExtractor.fromFile(active.filePath!, tuning: tuning)
          : await ImageThemeExtractor.fromAsset(active.asset, tuning: tuning);
      final next = ImageThemeSelection(
        id: active.id,
        name: active.name,
        asset: active.asset,
        filePath: active.filePath,
        primary: palette.primary,
        secondary: palette.secondary,
        tertiary: palette.tertiary,
        brightness: palette.brightness == Brightness.dark ? 'dark' : 'light',
        lightOverlay: palette.lightOverlay,
        darkOverlay: palette.darkOverlay,
        blur: palette.blur,
      );
      if (next.brightness != active.brightness ||
          next.lightOverlay != active.lightOverlay ||
          next.darkOverlay != active.darkOverlay ||
          next.primary != active.primary ||
          next.secondary != active.secondary ||
          next.tertiary != active.tertiary) {
        widget.controller.applyImageTheme(next);
      }
    } catch (_) {
      // 重算失败就用已存配置，不影响启动。
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    widget.controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF4C6FFF);
    return ValueListenableBuilder<AppThemeMode>(
      valueListenable: widget.controller.themeModeNotifier,
      builder: (context, mode, _) =>
          ValueListenableBuilder<ImageThemeSelection?>(
            valueListenable: widget.controller.imageThemeNotifier,
            builder: (context, imageTheme, _) => MaterialApp(
              title: 'GZSpace',
              debugShowCheckedModeBanner: false,
              // 默认白天模式（不跟随系统），夜间主题留着备用。
              theme: _buildTheme(
                seed,
                Brightness.light,
                imageTheme,
                widget.controller.imageTuning,
              ),
              darkTheme: _buildTheme(
                seed,
                Brightness.dark,
                imageTheme,
                widget.controller.imageTuning,
              ),
              themeMode: imageTheme == null
                  ? switch (mode) {
                      AppThemeMode.light => ThemeMode.light,
                      AppThemeMode.dark => ThemeMode.dark,
                      AppThemeMode.system => ThemeMode.system,
                    }
                  : imageTheme.brightness == 'dark'
                  ? ThemeMode.dark
                  : ThemeMode.light,
              builder: (context, child) => Stack(
                fit: StackFit.expand,
                children: [
                  // 背景图单独缓存成一层，内容刷新时不要反复重绘整张图。
                  const RepaintBoundary(child: GzBackdrop()),
                  Positioned.fill(child: child ?? const SizedBox.shrink()),
                ],
              ),
              home: ListenableBuilder(
                listenable: widget.controller,
                builder: (context, _) => widget.controller.booting
                    ? const Scaffold(
                        body: Center(child: CircularProgressIndicator()),
                      )
                    : HomePage(controller: widget.controller),
              ),
            ),
          ),
    );
  }
}

ThemeData _imageThemeData(
  ImageThemeSelection theme,
  Brightness brightness,
  ImageThemeTuning tuning,
) {
  final colors = FlexSchemeColor.from(
    primary: Color(theme.primary),
    secondary: Color(theme.secondary),
    tertiary: Color(theme.tertiary),
    brightness: brightness,
  );
  final flex = brightness == Brightness.light
      ? FlexThemeData.light(
          colors: colors,
          surfaceMode: FlexSurfaceMode.levelSurfacesLowScaffold,
          blendLevel: 10,
        )
      : FlexThemeData.dark(
          colors: colors,
          surfaceMode: FlexSurfaceMode.levelSurfacesLowScaffold,
          blendLevel: 10,
        );
  final base = flex.colorScheme;
  final scrim = brightness == Brightness.dark
      ? theme.darkOverlay
      : theme.lightOverlay;
  final rawAlpha = tuning.autoSurfaceOpacity
      ? ImageThemeTuning.autoSurfaceAlpha(
          scrim,
          showThrough: tuning.autoShowThrough,
        )
      : tuning.surfaceOpacity;
  final alpha = rawAlpha.clamp(tuning.surfaceMin, tuning.surfaceMax);
  Color glass(Color color) => color.withValues(alpha: alpha);
  final scheme = base.copyWith(
    surface: glass(base.surface),
    surfaceDim: glass(base.surfaceDim),
    surfaceBright: glass(base.surfaceBright),
    surfaceContainerLowest: glass(base.surfaceContainerLowest),
    surfaceContainerLow: glass(base.surfaceContainerLow),
    surfaceContainer: glass(base.surfaceContainer),
    surfaceContainerHigh: glass(base.surfaceContainerHigh),
    surfaceContainerHighest: glass(base.surfaceContainerHighest),
  );
  return flex.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
    appBarTheme: flex.appBarTheme.copyWith(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
    ),
  );
}

/// 统一的视觉语言：AppBar 无阴影、分隔线很浅、标题偏小 —— 让内容本身吸引注意。
ThemeData _buildTheme(
  Color seed,
  Brightness brightness, [
  ImageThemeSelection? imageTheme,
  ImageThemeTuning tuning = const ImageThemeTuning(),
]) {
  final imageBase = imageTheme == null
      ? null
      : _imageThemeData(imageTheme, brightness, tuning);
  final scheme =
      imageBase?.colorScheme ??
      ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
  final base = imageBase ?? ThemeData(colorScheme: scheme, useMaterial3: true);
  // Codex：Markdown 标题与正文同字号，只靠字重区分。
  final heading = TextStyle(
    fontSize: 16,
    height: 1.25,
    fontWeight: FontWeight.w600,
    color: scheme.onSurface,
  );
  final markdownTheme = GptMarkdownThemeData(
    brightness: brightness,
    h1: heading,
    h2: heading,
    h3: heading,
    h4: heading,
    h5: heading,
    h6: heading,
    linkColor: scheme.primary,
  );
  return base.copyWith(
    extensions: [
      markdownTheme,
      if (imageTheme != null)
        GzBackdropTheme(
          asset: imageTheme.asset,
          filePath: imageTheme.filePath,
          lightOverlay: imageTheme.lightOverlay,
          darkOverlay: imageTheme.darkOverlay,
          darkTint: tuning.darkTint,
          lightTint: tuning.lightTint,
          cacheWidth: tuning.cacheWidth,
        ),
    ],
    scaffoldBackgroundColor: imageTheme == null
        ? scheme.surface
        : Colors.transparent,
    appBarTheme: AppBarTheme(
      backgroundColor: imageTheme == null ? scheme.surface : Colors.transparent,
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
