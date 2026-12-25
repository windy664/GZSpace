# 平台适配矩阵（2026-12-25）

一套 Flutter 代码，五个目标平台；差异集中在这一层，业务 UI 不写平台分支。

## 内嵌网页（WebView）

统一用 `webview_all`（API 兼容 `webview_flutter`），五端同一套 `lib/platform/web_page.dart`：

| 平台 | 引擎 | 运行前置 | 构建前置 |
|---|---|---|---|
| Android | Android WebView | 系统组件 | — |
| iOS | WKWebView | iOS 14+ | Xcode |
| macOS | WKWebView | macOS 11+ | Xcode |
| Windows | WebView2 | 装 WebView2 Runtime（Win10 1809+） | VS2019+ / Win11 SDK |
| Linux | WebKitGTK 4.1 | `webkit2gtk-4.1` 运行时 | `webkit2gtk-4.1` 开发包（Arch: `webkit2gtk-4.1`） |

- 页面加载失败或引擎缺失时自动退化为「复制链接 / 系统浏览器打开」，不白屏。
- 冒烟入口：`flutter run -t tool/webview_smoke.dart`（Linux 实测可渲染 ehall 登录页）。

## 布局

| 宽度 | 导航 |
|---|---|
| ≥ 880 | 左侧图标栏 + 内容（对话页额外显示会话列表） |
| < 880 | 底部 NavigationBar |

快捷键仅桌面：Ctrl/Cmd+1..5、Ctrl/Cmd+N、Ctrl/Cmd+R。

## 其他能力（待接）

| 能力 | 计划 |
|---|---|
| 本地通知 | 五端各一套（Android/iOS/desktop） |
| 文件选择/保存 | `file_picker` |
| 窗口管理 | 桌面三端 `window_manager`（最小尺寸/位置记忆） |
| 安全存储 | `flutter_secure_storage`（Linux 走 libsecret） |
| FFI 动态库 | 五端打包 + 校验 |
| 深链 | 手机端 scheme |
