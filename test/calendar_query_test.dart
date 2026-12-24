import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:gzspace/core/http_transport.dart';

void main() {
  test('calendar.list 的 from/to 会原样进 query（区间查询）', () async {
    late Uri seen;
    final client = MockClient((request) async {
      seen = request.url;
      return http.Response('[]', 200);
    });
    final transport = HttpTransport(
      baseUrl: 'http://127.0.0.1:4141',
      token: 'x' * 24,
      client: client,
    );
    addTearDown(transport.dispose);

    const from = 1797955200;
    const to = 1798560000;
    await transport.call('calendar.list', {
      'from': from,
      'to': to,
      'limit': 500,
    });

    expect(seen.path, '/api/v1/calendar');
    expect(seen.queryParameters['from'], '$from');
    expect(seen.queryParameters['to'], '$to');
    expect(seen.queryParameters['limit'], '500');
    expect(seen.queryParameters.containsKey('days'), isFalse);
  });

  test('老参数 days 仍然能用', () async {
    late Uri seen;
    final client = MockClient((request) async {
      seen = request.url;
      return http.Response('[]', 200);
    });
    final transport = HttpTransport(
      baseUrl: 'http://127.0.0.1:4141',
      token: 'x' * 24,
      client: client,
    );
    addTearDown(transport.dispose);

    await transport.call('calendar.list', {'days': 7});
    expect(seen.queryParameters['days'], '7');
    expect(seen.queryParameters.containsKey('from'), isFalse);
  });
}
