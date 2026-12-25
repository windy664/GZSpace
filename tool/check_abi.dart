import 'dart:ffi';
import 'dart:io';

/// 校验 libru41_ffi 的 ABI 版本（与前端 `_expectedAbi = 2` 对齐）。
///
///   dart run tool/check_abi.dart build/linux/x64/release/bundle/lib/libru41_ffi.so
void main(List<String> args) {
  final path = args.isNotEmpty
      ? args.first
      : 'build/linux/x64/release/bundle/lib/libru41_ffi.so';
  if (!File(path).existsSync()) {
    stderr.writeln('找不到 $path');
    exit(2);
  }
  final library = DynamicLibrary.open(path);
  final abi = library.lookupFunction<Uint32 Function(), int Function()>(
    'ru41_abi_version',
  )();
  stdout.writeln('$path → ABI $abi');
  if (abi != 2) {
    stderr.writeln('ABI 不匹配：期望 2');
    exit(1);
  }
  stdout.writeln('OK');
}
