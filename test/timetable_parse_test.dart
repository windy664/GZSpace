import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:gzspace/core/app_controller.dart';
import 'package:gzspace/core/transport.dart';
import 'package:gzspace/ui/schedule_view.dart';

class _TimetableTransport implements Ru41Transport {
  @override
  String get label => 'timetable';
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? params]) async {
    if (method == 'timetable.week') {
      return {
        'week': 17,
        'semester_start': '2026-08-31',
        'days': [
          {
            'date': '2026-12-21',
            'meetings': [
              {
                'course': '网络空间安全导论',
                'weekday': 1,
                'start_section': 9,
                'end_section': 10,
                'classroom': 'G703',
                'teacher': '高东发',
              },
            ],
          },
        ],
      };
    }
    return null;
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
  testWidgets('解析 /timetable 的 days 结构并显示周次', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = AppController(_TimetableTransport());
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(home: ScheduleView(controller: controller)),
    );
    await tester.pumpAndSettle();

    expect(find.text('第 17 周'), findsOneWidget);
    expect(find.text('网络空间安全导论'), findsOneWidget);
    expect(find.text('G703'), findsOneWidget);
  });
}
