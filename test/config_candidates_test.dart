import 'package:flutter_test/flutter_test.dart';

import 'package:gzspace/core/config.dart';

void main() {
  test('探测顺序：保存的 → 编译期 → 已知地址，去重且去尾斜杠', () {
    final list = AppConfig.candidateBaseUrls(
      'http://192.168.50.1:4141/',
      'http://192.168.1.223:4141',
    );
    expect(list, ['http://192.168.50.1:4141', 'http://192.168.1.223:4141']);
  });
}
