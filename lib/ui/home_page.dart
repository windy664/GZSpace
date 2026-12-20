import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import 'chat_view.dart';
import 'events_view.dart';
import 'interactions_view.dart';
import 'side_bar.dart';
import 'tasks_view.dart';
import 'todos_view.dart';

/// 外壳：宽屏左侧导航栏，窄屏底部导航。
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
        final pages = <Widget>[
          ChatView(controller: controller),
          TodosView(controller: controller),
          TasksView(controller: controller),
          InteractionsView(controller: controller),
          EventsView(controller: controller),
        ];
        final pending = controller.interactions
            .where((item) => item.pending && !item.expired)
            .length;

        return LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 880) {
              return Scaffold(
                body: Row(
                  children: [
                    SideBar(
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
                  const NavigationDestination(
                    icon: Icon(Icons.checklist_outlined),
                    selectedIcon: Icon(Icons.checklist),
                    label: '待办',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.task_alt_outlined),
                    selectedIcon: Icon(Icons.task_alt),
                    label: '任务',
                  ),
                  NavigationDestination(
                    icon: Badge(
                      isLabelVisible: pending > 0,
                      label: Text('$pending'),
                      child: const Icon(Icons.pan_tool_alt_outlined),
                    ),
                    selectedIcon: const Icon(Icons.pan_tool_alt),
                    label: '审批',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.bolt_outlined),
                    selectedIcon: Icon(Icons.bolt),
                    label: '事件',
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

/// 供其他页面复用的空态图标（保持视觉一致）。
class EmptyMark extends StatelessWidget {
  const EmptyMark({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 28, color: theme.colorScheme.outline),
          const SizedBox(height: 10),
          Text(
            text,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
