import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/backdrop.dart';

import 'package:url_launcher/url_launcher.dart';
import 'package:webview_all/webview_all.dart';

/// 内嵌网页页：五端统一（Android/iOS/macOS 系统 WebView、Windows WebView2、
/// Linux WebKitGTK）。
///
/// 没装/加载不出来时退化为「复制链接 / 用系统浏览器打开」，不让页面白屏。
class WebPage extends StatefulWidget {
  const WebPage({super.key, required this.uri, this.title = '网页', this.then});

  /// 先加载的 URL（例如后端换好的 CAS 启动 URL）。
  final Uri uri;

  /// 种下会话后再跳到的目标页（表单/业务页）；为空或与 [uri] 相同则只加载一次。
  final Uri? then;

  final String title;

  @override
  State<WebPage> createState() => _WebPageState();
}

class _WebPageState extends State<WebPage> {
  WebViewController? _controller;
  Object? _error;
  double _progress = 0;
  bool _jumped = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      final controller = WebViewController();
      controller
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.transparent)
        ..setNavigationDelegate(
          NavigationDelegate(
            onProgress: (value) {
              if (mounted) setState(() => _progress = value / 100);
            },
            onPageFinished: (_) => _jumpToTarget(),
            onWebResourceError: (error) {
              // 子资源失败很常见，只在主文档失败时提示。
              if (error.isForMainFrame == true && mounted) {
                setState(() => _error = error.description);
              }
            },
          ),
        );
      if (!mounted) return;
      // 先挂上 controller，保证 onPageFinished 里能继续跳 target。
      setState(() => _controller = controller);
      await controller.loadRequest(widget.uri);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    }
  }

  /// launch 的两段式：先 shiro-cas 种会话，再进 target。
  void _jumpToTarget() {
    final target = widget.then;
    if (_jumped || target == null || target == widget.uri) return;
    final controller = _controller;
    if (controller == null) return;
    _jumped = true;
    controller.loadRequest(target);
  }

  Future<void> _openExternal() async {
    final ok = await launchUrl(
      widget.uri,
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('没有可用的浏览器')));
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.uri.toString()));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('链接已复制')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: pageBackground(context),
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _controller == null ? null : () => _controller!.reload(),
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: '复制链接',
            onPressed: _copy,
            icon: const Icon(Icons.link),
          ),
          IconButton(
            tooltip: '在浏览器打开',
            onPressed: _openExternal,
            icon: const Icon(Icons.open_in_new),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          if (_controller != null && _progress > 0 && _progress < 1)
            LinearProgressIndicator(value: _progress, minHeight: 2),
          Expanded(child: _body(theme)),
        ],
      ),
    );
  }

  Widget _body(ThemeData theme) {
    if (_error != null) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.public_off,
                  size: 34,
                  color: theme.colorScheme.outline,
                ),
                const SizedBox(height: 12),
                Text(
                  '网页没能加载',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                SelectableText(
                  widget.uri.toString(),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _copy,
                      icon: const Icon(Icons.link, size: 16),
                      label: const Text('复制链接'),
                    ),
                    FilledButton.icon(
                      onPressed: _openExternal,
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: const Text('浏览器打开'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (_controller == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return WebViewWidget(controller: _controller!);
  }
}
