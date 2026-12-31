# GZSpace

Ru41 个人助理的多平台客户端（Flutter：Android / iOS / macOS / Windows / Linux）。

前端只做渲染和输入，所有状态来自 Ru41 的 HTTP API 与 SSE 事件流。

## 开发

开发阶段直连生产机，**没有登录流程**。地址和 token 走编译期注入：

```bash
flutter pub get
cp dart_defines.example.json dart_defines.json   # 填 token，已 gitignore
flutter run -d linux --dart-define-from-file=dart_defines.json

flutter analyze
flutter test
flutter build apk         # 安卓
```

不传 `--dart-define` 时默认连 `http://192.168.1.223:4141`，不带 token；
后端要求认证的话，界面会直接显示 401，不会假装连上。

### 两种传输

同一份 `Transport` 接口有两种实现，方法名和 JSON 完全一致：

| 模式 | 配置 | 说明 |
|---|---|---|
| HTTP + SSE（默认） | `RU41_BASE_URL` / `RU41_TOKEN` | 连远端或本机的 `ru41 serve` |
| 本机（FFI + 回环 HTTP） | `RU41_TRANSPORT=ffi`、`RU41_FFI_LIB`、`RU41_FFI_DB` | FFI 起进程内 `ru41`（127.0.0.1 随机端口），数据面仍走完整 `/api/v1`：聊天/消息/办事/SSE 全可用；`RU41_LOCAL_ENGINE=false` 只读不抓取 |
| C ABI 瘦核心 | （内部实现） | 仅 `todos/calendar/tasks/interactions`，已被本机模式取代 |

```bash
# 先构建后端瘦核心
cargo build --release --manifest-path ~/Projects/Ru41/crates/ru41-ffi/Cargo.toml

flutter run -d linux \
  --dart-define=RU41_TRANSPORT=ffi \
  --dart-define=RU41_FFI_LIB=$HOME/Projects/Ru41/crates/ru41-ffi/target/release/libru41_ffi.so \
  --dart-define=RU41_FFI_DB=$HOME/.local/share/gzspace/state.db
```

FFI 的句柄由专用 worker isolate 持有（Dart 的 `Pointer` 不能跨 isolate），
UI 与它之间只传 JSON 字符串。

五端构建由 GitHub Actions 完成（`.github/workflows/ci.yml`）。

## 设计文档

- [前端设计（布局/交互/数据层/决策记录）](docs/frontend-design.md)

## 结构

```
lib/            应用代码
android/ ios/ macos/ windows/ linux/   各平台工程（Flutter 生成，尽量不改）
test/           测试
```

## 约定

- token 不写进仓库，构建时用 `--dart-define` 注入。
- 界面渲染以 Ru41 的 `Interaction.summary` 为准，`detail` 只在无 summary 时回退展示。
