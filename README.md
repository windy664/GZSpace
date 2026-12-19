# GZSpace

Ru41 个人助理的多平台客户端（Flutter：Android / iOS / macOS / Windows / Linux）。

前端只做渲染和输入，所有状态来自 Ru41 的 HTTP API 与 SSE 事件流。

## 开发

```bash
flutter pub get
flutter analyze
flutter test
flutter run -d linux      # 本机桌面
flutter build apk         # 安卓
```

五端构建由 GitHub Actions 完成（`.github/workflows/ci.yml`）。

## 结构

```
lib/            应用代码
android/ ios/ macos/ windows/ linux/   各平台工程（Flutter 生成，尽量不改）
test/           测试
```

## 约定

- 不把服务器地址、token 等写入仓库；由 App 内设置页或构建时注入。
- 界面渲染以 Ru41 的 `Interaction.summary` 为准，`detail` 只在无 summary 时回退展示。
