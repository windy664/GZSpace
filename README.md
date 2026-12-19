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

五端构建由 GitHub Actions 完成（`.github/workflows/ci.yml`）。

## 结构

```
lib/            应用代码
android/ ios/ macos/ windows/ linux/   各平台工程（Flutter 生成，尽量不改）
test/           测试
```

## 约定

- token 不写进仓库，构建时用 `--dart-define` 注入。
- 界面渲染以 Ru41 的 `Interaction.summary` 为准，`detail` 只在无 summary 时回退展示。
