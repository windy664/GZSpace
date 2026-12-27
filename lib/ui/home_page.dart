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
import 'window_controls.dart';

/// 外壳：图标栏 +（对话页额外有会话历史）+ 内容。
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.controller});

  final AppController controller;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _index = 0;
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
    super.dispose();
  }

  void _handleLink(Uri uri) {
    if (uri.scheme != 'gzspace') return;
    final target = uri.host.isNotEmpty
        ? uri.host
        : (uri.pathSegments.isEmpty ? '' : uri.pathSegments.first);
    final index = _deepLinkPages[target];
    if (index == null) return;
    setState(() => _index = index);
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
                      onSelect: (value) => setState(() => _index = value),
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
                      child: IndexedStack(index: _index, children: pages),
                    ),
                  ],
                ),
              );
            }
            return Scaffold(
              body: IndexedStack(index: _index, children: pages),
              bottomNavigationBar: NavigationBar(
                selectedIndex: _index,
                onDestinationSelected: (value) =>
                    setState(() => _index = value),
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

        final shell = Stack(
          children: [
            body,
            if (useCustomWindowControls && _index != 0)
              const Positioned(top: 0, right: 0, child: WindowControls()),
          ],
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
                setState(() => _index = 0),
            const SingleActivator(
              LogicalKeyboardKey.digit2,
              control: true,
            ): () =>
                setState(() => _index = 1),
            const SingleActivator(
              LogicalKeyboardKey.digit3,
              control: true,
            ): () =>
                setState(() => _index = 2),
            const SingleActivator(
              LogicalKeyboardKey.digit4,
              control: true,
            ): () =>
                setState(() => _index = 3),
            const SingleActivator(
              LogicalKeyboardKey.digit5,
              control: true,
            ): () =>
                setState(() => _index = 4),
            const SingleActivator(LogicalKeyboardKey.digit1, meta: true): () =>
                setState(() => _index = 0),
            const SingleActivator(LogicalKeyboardKey.digit2, meta: true): () =>
                setState(() => _index = 1),
            const SingleActivator(LogicalKeyboardKey.digit3, meta: true): () =>
                setState(() => _index = 2),
            const SingleActivator(LogicalKeyboardKey.digit4, meta: true): () =>
                setState(() => _index = 3),
            const SingleActivator(LogicalKeyboardKey.digit5, meta: true): () =>
                setState(() => _index = 4),
          },
          child: Focus(autofocus: true, child: shell),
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
