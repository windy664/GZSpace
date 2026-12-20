import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import 'chat_view.dart';
import 'conversation_list.dart';
import 'icon_rail.dart';
import 'logs_view.dart';
import 'schedule_view.dart';
import 'tasks_view.dart';

/// 外壳：图标栏 +（对话页额外有会话历史）+ 内容。
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.controller});

  final AppController controller;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final today = controller.todos?.today.length ?? 0;
        final pages = <Widget>[
          Row(
            children: [
              ConversationList(controller: controller),
              VerticalDivider(
                width: 1,
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              Expanded(child: ChatView(controller: controller)),
            ],
          ),
          ScheduleView(controller: controller),
          TasksView(controller: controller),
          LogsView(controller: controller),
        ];

        final body = LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 880) {
              return Scaffold(
                body: Row(
                  children: [
                    IconRail(
                      controller: controller,
                      index: _index,
                      onSelect: (value) => setState(() => _index = value),
                    ),
                    Expanded(child: pages[_index]),
                  ],
                ),
              );
            }
            return Scaffold(
              body: pages[_index],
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
                    icon: Icon(Icons.task_alt_outlined),
                    selectedIcon: Icon(Icons.task_alt),
                    label: '任务',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.receipt_long_outlined),
                    selectedIcon: Icon(Icons.receipt_long),
                    label: '日志',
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
          },
          child: Focus(autofocus: true, child: body),
        );
      },
    );
  }
}
