#!/usr/bin/env bash
# 把 Ru41 的 iOS 静态库放进 GZSpace，并让 Xcode 链接它。
#
#   bash tool/ios_link_ffi.sh /path/to/libru41_ffi.a
#
# 产物来自 Ru41 CI 的 mobile / ios（XCFramework 里的 device slice）或本地：
#   cargo build --release --manifest-path crates/ru41-ffi/Cargo.toml \
#     --lib --crate-type staticlib --target aarch64-apple-ios \
#     --features static-plugins,agent
#
# 链接参数在 ios/Flutter/{Debug,Release}.xcconfig（-L/-l + header 搜索路径）；
# Swift 通过 Runner-Bridging-Header.h 里的 #import "ru41_ffi.h" 使用 C ABI。
set -euo pipefail

src="${1:?用法: $0 <libru41_ffi.a>}"
[[ -f "$src" ]] || { echo "找不到 $src" >&2; exit 1; }

root="$(cd "$(dirname "$0")/.." && pwd)"
dest="$root/ios/ru41_ffi/libru41_ffi.a"
mkdir -p "$(dirname "$dest")"
cp "$src" "$dest"
ls -lh "$dest"
echo "ok：现在 flutter build ios --no-codesign 会链接 Ru41 FFI"
