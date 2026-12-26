import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:gzspace/core/http_transport.dart';

void main() {
  test('消息接口路径/参数映射（platform、conversation、message）', () async {
    final seen = <String>[];
    final bodies = <String>[];
    final client = MockClient((request) async {
      seen.add('${request.method} ${request.url.path}?${request.url.query}');
      bodies.add(request.body);
      return http.Response(
        '[]',
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final transport = HttpTransport(
      baseUrl: 'http://127.0.0.1:4141',
      token: 'x' * 24,
      client: client,
    );
    addTearDown(transport.dispose);

    await transport.call('messages.platforms');
    await transport.call('messages.people', {
      'q': '何 毅',
      'platform': 'zhihuishu',
    });
    await transport.call('messages.conversations', {'platform': 'chaoxing'});
    await transport.call('messages.members', {
      'platform': 'chaoxing',
      'conversation_id': 'c 1',
    });
    await transport.call('messages.history', {
      'platform': 'chaoxing',
      'conversation_id': 'c1',
      'limit': 50,
    });
    await transport.call('messages.history', {
      'platform': 'chaoxing',
      'conversation_id': 'c1',
      'before_id': 'h1',
      'limit': 50,
    });
    await transport.call('messages.history', {
      'platform': 'chaoxing',
      'conversation_id': 'c1',
      'days': 1,
      'limit': 50,
    });
    await transport.call('messages.send', {
      'platform': 'chaoxing',
      'conversation_id': 'c1',
      'text': '你好',
    });
    await transport.call('messages.recall', {
      'platform': 'chaoxing',
      'conversation_id': 'c1',
      'message_id': 'm/1',
    });
    await transport.call('messages.create', {
      'platform': 'chaoxing',
      'name': '自建测试群',
    });
    await transport.call('messages.rename', {
      'platform': 'chaoxing',
      'conversation_id': 'c1',
      'name': '新名字',
    });
    await transport.call('messages.dissolve', {
      'platform': 'chaoxing',
      'conversation_id': 'c1',
    });
    await transport.call('messages.addMembers', {
      'platform': 'zhihuishu',
      'conversation_id': 'z1',
      'member_ids': ['a', 'b'],
    });
    await transport.call('messages.removeMember', {
      'platform': 'zhihuishu',
      'conversation_id': 'z1',
      'member_id': 'a',
    });

    expect(seen.any((s) => s.contains('/api/v1/messages/platforms')), isTrue);
    expect(
      seen.any(
        (s) =>
            s.contains('/api/v1/messages/people') &&
            s.contains('q=%E4%BD%95+%E6%AF%85') &&
            s.contains('platform=zhihuishu'),
      ),
      isTrue,
    );
    expect(
      seen.any((s) => s.contains('/api/v1/messages/chaoxing/conversations')),
      isTrue,
    );
    expect(seen.any((s) => s.contains('/conversations/c%201/members')), isTrue);
    expect(seen.any((s) => s.contains('limit=50')), isTrue);
    expect(seen.any((s) => s.contains('before_id=h1')), isTrue);
    expect(seen.any((s) => s.contains('/conversations/c1/messages')), isTrue);
    expect(bodies.any((b) => b.contains('你好')), isTrue);
    expect(seen.any((s) => s.contains('/messages/m%2F1/recall')), isTrue);
  });
}
