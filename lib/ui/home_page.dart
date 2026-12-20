import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import 'chat_view.dart';
import 'events_view.dart';
import 'interactions_view.dart';
import 'tasks_view.dart';
import 'todos_view.dart';

/// 主界面。宽屏用 NavigationRail，窄屏用 NavigationBar —— 同一份内容，
/// 只换导航外壳。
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
        final pendingCount = controller.interactions
            .where((item) => item.pending && !item.expired)
            .length;
        final pages = <Widget>[
          ChatView(controller: controller),
          TodosView(controller: controller),
          TasksView(controller: controller),
          InteractionsView(controller: controller),
          EventsView(controller: controller),
        ];

        return LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 720;
            if (wide) {
              return Scaffold(
                body: Row(
                  children: [
                    NavigationRail(
                      selectedIndex: _index,
                      onDestinationSelected: (value) =>
                          setState(() => _index = value),
                      labelType: NavigationRailLabelType.all,
                      leading: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Icon(Icons.hub_outlined, size: 28),
                      ),
                      trailing: _ConnectionStatus(
                        online: controller.eventsOnline,
                        endpoint: controller.endpoint,
                        onRefresh: controller.refreshAll,
                      ),
                      destinations: [
                        const NavigationRailDestination(
                          icon: Icon(Icons.forum_outlined),
                          selectedIcon: Icon(Icons.forum),
                          label: Text('对话'),
                        ),
                        const NavigationRailDestination(
                          icon: Icon(Icons.checklist_outlined),
                          selectedIcon: Icon(Icons.checklist),
                          label: Text('待办'),
                        ),
                        const NavigationRailDestination(
                          icon: Icon(Icons.task_alt_outlined),
                          selectedIcon: Icon(Icons.task_alt),
                          label: Text('任务'),
                        ),
                        NavigationRailDestination(
                          icon: _badged(
                            Icons.pan_tool_alt_outlined,
                            pendingCount,
                          ),
                          selectedIcon: const Icon(Icons.pan_tool_alt),
                          label: const Text('审批'),
                        ),
                        const NavigationRailDestination(
                          icon: Icon(Icons.bolt_outlined),
                          selectedIcon: Icon(Icons.bolt),
                          label: Text('事件'),
                        ),
                      ],
                    ),
                    const VerticalDivider(width: 1),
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
                    icon: _badged(Icons.pan_tool_alt_outlined, pendingCount),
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

  Widget _badged(IconData icon, int count) => Badge(
    isLabelVisible: count > 0,
    label: Text('$count'),
    child: Icon(icon),
  );
}

class _ConnectionStatus extends StatelessWidget {
  const _ConnectionStatus({
    required this.online,
    required this.endpoint,
    required this.onRefresh,
  });

  final bool online;
  final String endpoint;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          Tooltip(
            message: '$endpoint\n${online ? '事件流在线' : '事件流未连接'}',
            child: Icon(
              online ? Icons.circle : Icons.circle_outlined,
              size: 12,
              color: online
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outline,
            ),
          ),
          const SizedBox(height: 8),
          IconButton(
            tooltip: '刷新',
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh, size: 20),
          ),
        ],
      ),
    );
  }
}
