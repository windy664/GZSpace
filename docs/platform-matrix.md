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
| 深链 | `app_links`：`gzspace://calendar|affairs|knowledge|chat|social` | 五端 |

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
| Windows | 需在安装包注册 `gzspace` 协议（安装脚本负责） |
| macOS | 需在 `Info.plist` 加 URL Types（打包时补） |

## 待做

| 能力 | 说明 |
|---|---|
| FFI 动态库 | 五端打包 `.so/.dll/.dylib` + ABI 校验（当前 HTTP 默认） |
| Windows/macOS 深链注册 | 安装包/Info.plist 层级，代码侧已就绪 |
| 通知权限引导 | 首次弹权限的 UI 文案（现在发通知时由系统弹） |

## 验证命令

```bash
flutter analyze
flutter test
flutter build linux --release --dart-define-from-file=dart_defines.json
flutter run -t tool/webview_smoke.dart   # WebView 冒烟
```
