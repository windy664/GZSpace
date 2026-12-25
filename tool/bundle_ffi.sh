#!/usr/bin/env bash
# 把 Ru41 的 FFI 动态库放进对应平台的构建产物。
#
#   tool/bundle_ffi.sh /path/to/libru41_ffi.so      # Linux
#   tool/bundle_ffi.sh /path/to/libru41_ffi.dylib   # macOS
#   tool/bundle_ffi.sh /path/to/ru41_ffi.dll        # Windows
#
# Android：把 libru41_ffi.so 放到 android/app/src/main/jniLibs/<abi>/，
#          运行时按库名加载（AppConfig.resolvedFfiLibrary 已处理）。
# iOS：Ru41 以静态库链接进 Runner，运行时用 DynamicLibrary.process()。
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "用法: $0 <libru41_ffi.(so|dylib|dll)>" >&2
  exit 2
fi

lib="$1"
[[ -f "$lib" ]] || { echo "找不到: $lib" >&2; exit 1; }
name="$(basename "$lib")"

case "$name" in
  libru41_ffi.so)
    dest="build/linux/x64/release/bundle/lib"
    ;;
  libru41_ffi.dylib)
    dest="build/macos/Build/Products/Release/gzspace.app/Contents/Frameworks"
    ;;
  ru41_ffi.dll)
    dest="build/windows/x64/runner/Release"
    ;;
  *)
    echo "不认识的库名: $name（应为 libru41_ffi.so / .dylib / ru41_ffi.dll）" >&2
    exit 1
    ;;
esac

mkdir -p "$dest"
cp -f "$lib" "$dest/"
echo "已复制到 $dest/$name"
echo "提示：桌面端直接放到可执行文件同目录即可被自动发现；macOS 需重新签名。"
