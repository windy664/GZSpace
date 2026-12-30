import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import 'affairs/affairs_page.dart';
import 'chat_view.dart';
import 'conversation_list.dart';
import 'icon_rail.dart';
import 'knowledge/knowledge_page.dart';
import 'schedule_view.dart';
import 'social/messages_page.dart';

/// 外壳：图标栏 +（对话页额外有会话历史）+ 内容。
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.controller});

  final AppController controller;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  int _index = 0;
  int _previous = 0;

  /// X / iOS 式推入：新页从导航方向整屏滑入，旧页反向退 32% 做视差。
  late final AnimationController _pageAnim =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 320),
        value: 1,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          // 动画结束把旧页移出画面，省一次全页绘制。
          setState(() => _previous = _index);
        }
      });
  StreamSubscription<Uri>? _links;
  final _appLinks = AppLinks();

  /// 深链：`gzspace://calendar` / `gzspace://affairs` / `gzspace://knowledge` …
  static const _deepLinkPages = {
    'chat': 0,
    'social': 1,
    'calendar': 2,
    'affairs': 3,
    'knowledge': 4,
  };

  @override
  void initState() {
    super.initState();
    _links = _appLinks.uriLinkStream.listen(_handleLink);
    _appLinks
        .getInitialLink()
        .then((uri) {
          if (uri != null) _handleLink(uri);
        })
        .catchError((Object _) {
          // 桌面端没有深链注册时忽略。
        });
  }

  @override
  void dispose() {
    _links?.cancel();
    _pageAnim.dispose();
    super.dispose();
  }

  /// 页面切换：旧页退到旁边做视差，新页从导航方向滑进来。
  /// 五个页面始终挂在树上（只在离屏时 Offstage），切走不丢滚动位置和 State。
  void _selectPage(int next) {
    if (next == _index && !_pageAnim.isAnimating) return;
    if (_pageAnim.isAnimating) {
      // 连点：先把上一次落位，再从当前页起步，避免两页叠在一起。
      _pageAnim.value = 1;
      _previous = _index;
    }
    if (next == _index) return;
    setState(() {
      _previous = _index;
      _index = next;
    });
    _pageAnim.forward(from: 0);
  }

  Widget _pageStack(List<Widget> pages) {
    return AnimatedBuilder(
      animation: _pageAnim,
      builder: (context, _) {
        final t = _pageAnim.isAnimating
            ? Curves.easeOutCubic.transform(_pageAnim.value)
            : 1.0;
        final dir = _index >= _previous ? 1.0 : -1.0;
        final transitioning = _previous != _index && t < 1;
        return Stack(
          fit: StackFit.expand,
          children: [
            for (var i = 0; i < pages.length; i++)
              _pageSlot(
                pages[i],
                visible: i == _index || (i == _previous && transitioning),
                current: i == _index,
                // 进入中的页从 ±1.0 屏宽滑到 0；退出的页反向退 32%。
                offset: i == _index
                    ? Offset(dir * (1 - t), 0)
                    : i == _previous
                    ? Offset(-dir * 0.32 * t, 0)
                    : Offset.zero,
              ),
          ],
        );
      },
    );
  }

  /// 每个页面都套同一层壳，只改参数：换壳类型会让页面 State 重建。
  Widget _pageSlot(
    Widget page, {
    required bool visible,
    required bool current,
    required Offset offset,
  }) {
    return Offstage(
      offstage: !visible,
      child: TickerMode(
        enabled: visible,
        child: IgnorePointer(
          ignoring: !current,
          child: FractionalTranslation(translation: offset, child: page),
        ),
      ),
    );
  }

  void _handleLink(Uri uri) {
    if (uri.scheme != 'gzspace') return;
    final target = uri.host.isNotEmpty
        ? uri.host
        : (uri.pathSegments.isEmpty ? '' : uri.pathSegments.first);
    final index = _deepLinkPages[target];
    if (index == null) return;
    _selectPage(index);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final today = controller.todos?.today.length ?? 0;
        final pages = <Widget>[
          ChatView(key: const ValueKey('page-chat'), controller: controller),
          MessagesPage(
            key: const ValueKey('page-messages'),
            controller: controller,
          ),
          ScheduleView(
            key: const ValueKey('page-schedule'),
            controller: controller,
          ),
          AffairsPage(
            key: const ValueKey('page-affairs'),
            controller: controller,
          ),
          const KnowledgePage(key: ValueKey('page-knowledge')),
        ];

        final body = LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 880) {
              final showSidebar = _index == 0 && !controller.sidebarCollapsed;
              return Scaffold(
                body: Row(
                  children: [
                    IconRail(
                      controller: controller,
                      index: _index,
                      onSelect: _selectPage,
                    ),
                    if (showSidebar) ...[
                      SizedBox(
                        width: controller.sidebarWidth,
                        child: RepaintBoundary(
                          child: ConversationList(controller: controller),
                        ),
                      ),
                      _SidebarHandle(controller: controller),
                    ],
                    Expanded(
                      // 保住各页 State：切走聊天不再丢内存缓存。
                      child: _pageStack(pages),
                    ),
                  ],
                ),
              );
            }
            return Scaffold(
              body: _pageStack(pages),
              bottomNavigationBar: NavigationBar(
                selectedIndex: _index,
                onDestinationSelected: _selectPage,
                destinations: [
                  const NavigationDestination(
                    icon: Icon(Icons.forum_outlined),
                    selectedIcon: Icon(Icons.forum),
                    label: '对话',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.chat_bubble_outline),
                    selectedIcon: Icon(Icons.chat_bubble),
                    label: '聊天',
                  ),
                  NavigationDestination(
                    icon: Badge(
                      isLabelVisible: today > 0,
                      label: Text('$today'),
                      child: const Icon(Icons.calendar_month_outlined),
                    ),
                    selectedIcon: const Icon(Icons.calendar_month),
                    label: '日程',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.grid_view_outlined),
                    selectedIcon: Icon(Icons.grid_view_rounded),
                    label: '办事',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.menu_book_outlined),
                    selectedIcon: Icon(Icons.menu_book),
                    label: '知识',
                  ),
                ],
              ),
            );
          },
        );

        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.keyN, control: true):
                controller.newConversation,
            const SingleActivator(LogicalKeyboardKey.keyN, meta: true):
                controller.newConversation,
            const SingleActivator(LogicalKeyboardKey.keyR, control: true):
                controller.refreshAll,
            const SingleActivator(LogicalKeyboardKey.keyR, meta: true):
                controller.refreshAll,
            // Ctrl/Cmd+1..5 切换页面（和浏览器一致）。
            const SingleActivator(
              LogicalKeyboardKey.digit1,
              control: true,
            ): () =>
                _selectPage(0),
            const SingleActivator(
              LogicalKeyboardKey.digit2,
              control: true,
            ): () =>
                _selectPage(1),
            const SingleActivator(
              LogicalKeyboardKey.digit3,
              control: true,
            ): () =>
                _selectPage(2),
            const SingleActivator(
              LogicalKeyboardKey.digit4,
              control: true,
            ): () =>
                _selectPage(3),
            const SingleActivator(
              LogicalKeyboardKey.digit5,
              control: true,
            ): () =>
                _selectPage(4),
            const SingleActivator(LogicalKeyboardKey.digit1, meta: true): () =>
                _selectPage(0),
            const SingleActivator(LogicalKeyboardKey.digit2, meta: true): () =>
                _selectPage(1),
            const SingleActivator(LogicalKeyboardKey.digit3, meta: true): () =>
                _selectPage(2),
            const SingleActivator(LogicalKeyboardKey.digit4, meta: true): () =>
                _selectPage(3),
            const SingleActivator(LogicalKeyboardKey.digit5, meta: true): () =>
                _selectPage(4),
          },
          child: Focus(autofocus: true, child: body),
        );
      },
    );
  }
}

/// 侧栏拖拽手柄：横向拖动改宽度，双击复位。
class _SidebarHandle extends StatefulWidget {
  const _SidebarHandle({required this.controller});

  final AppController controller;

  @override
  State<_SidebarHandle> createState() => _SidebarHandleState();
}

class _SidebarHandleState extends State<_SidebarHandle> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: (details) => widget.controller.setSidebarWidth(
          widget.controller.sidebarWidth + details.delta.dx,
        ),
        onDoubleTap: () => widget.controller.setSidebarWidth(260),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 7,
          color: _hover
              ? theme.colorScheme.primary.withValues(alpha: 0.18)
              : theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
    );
  }
}
