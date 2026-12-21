import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/schedule_view.dart';

class _FakeTransport implements Ru41Transport {
  @override
  String get label => 'fake';

  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) {
    throw TransportException('unknown_method', 'unknown method: $method');
  }

  @override
  Stream<TransportEvent> events({int? after}) => const Stream.empty();
  @override
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) =>
      const Stream.empty();

  @override
  Future<void> dispose() async {}
}

void main() {
  testWidgets('后端没有课表接口时，页面显示缺口而不是空白', (tester) async {
    final controller = AppController(_FakeTransport());
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(home: ScheduleView(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('日程'), findsOneWidget);
    expect(find.textContaining('后端还没有课表接口'), findsOneWidget);
    // 空网格仍然渲染出 6 个节次分组。
    expect(find.text('1-2'), findsOneWidget);
    expect(find.text('11-12'), findsOneWidget);
  });
}
