# 平台适配矩阵（2026-12-25）

一套 Flutter 代码，五个目标平台。差异集中在这一层，业务 UI 不写平台分支。

## 已完成

| 能力 | 实现 | 覆盖 |
|---|---|---|
| 布局 | ≥880 三栏 / 窄屏底部导航 | 五端 |
| 快捷键 | Ctrl/Cmd+1..5、N、R | 桌面三端 |
| 内嵌网页 | `webview_all`（API 兼容 webview_flutter） | 五端 |
| 窗口管理 | `window_manager` 1280×820，最小 720×560 | 桌面三端 |
| 安全存储 | `flutter_secure_storage`（Keystore/Keychain/DPAPI/libsecret） | 五端 |
| 文件导入/导出 | `file_selector`：知识库 .md 导入、导出 | 五端 |
| 本地通知 | `flutter_local_notifications`（任务终态） | 五端 |
| 深链 | `app_links`：`gzspace://calendar|affairs|knowledge|chat|social` | 五端（Windows 启动时写 HKCU 协议） |
| FFI 打包 | `tool/bundle_ffi.sh` + 自动发现 + ABI v2 校验 | 五端 |

### WebView 引擎

| 平台 | 引擎 | 运行前置 | 构建前置 |
|---|---|---|---|
| Android | Android WebView | 系统组件 | — |
| iOS | WKWebView | iOS 14+ | Xcode |
| macOS | WKWebView | macOS 11+ | Xcode |
| Windows | WebView2 | WebView2 Runtime（Win10 1809+） | VS2019+ / Win11 SDK |
| Linux | WebKitGTK 4.1 | `webkit2gtk-4.1` | 同左（开发包） |

加载失败自动退化为「复制链接 / 系统浏览器打开」。

### 连接配置

图标栏「齿轮」→ 连接设置：地址 + Token，保存写入系统钥匙串并立即重连；
钥匙串不可用时仅本次生效。Linux 需要 libsecret（GNOME Keyring / KWallet）。

### 深链

| 平台 | 注册方式 |
|---|---|
| Android | `AndroidManifest.xml` intent-filter（scheme `gzspace`） |
| iOS | `Info.plist` → `CFBundleURLTypes`（scheme `gzspace`） |
| Linux | `linux/gzspace.desktop` → `MimeType=x-scheme-handler/gzspace` |
| Windows | Runner 启动写 `HKCU\Software\Classes\gzspace`（免管理员）；安装包可改写 HKLM |
| macOS | `Info.plist` → `CFBundleURLTypes`（`gzspace`） |

### FFI 动态库

| 平台 | 放置位置 | 加载方式 |
|---|---|---|
| Linux | 可执行文件同目录 `libru41_ffi.so` | 自动发现 → `DynamicLibrary.open` |
| Windows | `Release/ru41_ffi.dll` | 同上 |
| macOS | `gzspace.app/Contents/Frameworks/libru41_ffi.dylib` | 同上（需重签名） |
| Android | `android/app/src/main/jniLibs/<abi>/libru41_ffi.so` | 按库名加载 |
| iOS | 静态库链进 Runner | `DynamicLibrary.process()` |

- 打包：`tool/bundle_ffi.sh <libru41_ffi.(so|dylib|dll)>`
- 校验：打开时调 `ru41_abi_version()`，期望 ABI v2；不匹配报 `abi_mismatch`（含实际版本）
- 冒烟（Linux 实测通过）：
  ```bash
  tool/bundle_ffi.sh ~/Projects/Ru41/crates/ru41-ffi/target/release/libru41_ffi.so
  dart run tool/check_abi.dart
  dart run tool/ffi_smoke.dart   # → status={abi_version: 2, …}
  flutter test test/ffi_abi_test.dart
  ```
- 显式路径仍然优先：`RU41_FFI_LIB=/abs/path`
- 默认传输仍是 HTTP；`RU41_TRANSPORT=ffi` 才走本地库

## 待做

| 能力 | 说明 |
|---|---|
| Windows 单实例 | 深链唤起第二个进程会开新窗口（待加单实例锁转发） |
| FFI 产物来源 | 需 Ru41 侧产出五端 lib；本仓库只负责放置与校验 |

## 验证命令

```bash
flutter analyze
flutter test
flutter build linux --release --dart-define-from-file=dart_defines.json
flutter run -t tool/webview_smoke.dart   # WebView 冒烟
```
