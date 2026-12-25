import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 本地有产物时才跑：验证动态库能加载且 ABI 与前端约定一致（v2）。
void main() {
  const candidate = 'build/linux/x64/release/bundle/lib/libru41_ffi.so';
  final available = File(candidate).existsSync();

  test('libru41_ffi 能加载且 ABI = 2', () {
    final library = DynamicLibrary.open(candidate);
    final abi = library.lookupFunction<Uint32 Function(), int Function()>(
      'ru41_abi_version',
    )();
    expect(abi, 2);
  }, skip: available ? false : '没有本地 libru41_ffi.so（先跑 tool/bundle_ffi.sh）');
}
