import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:universal_document_viewer/universal_document_viewer.dart';
import 'package:url_launcher/url_launcher.dart';

import 'window_controls.dart';

/// `universal_document_viewer` 能直接读的扩展名。
const _documentExtensions = <String>{
  'pdf',
  'docx',
  'xlsx',
  'pptx',
  'csv',
  'txt',
  'md',
  'markdown',
};

bool isPreviewableDocument(String name, [String mime = '']) {
  final lower = name.toLowerCase();
  final dot = lower.lastIndexOf('.');
  final extension = dot < 0 ? '' : lower.substring(dot + 1);
  if (_documentExtensions.contains(extension)) return true;
  final type = mime.toLowerCase();
  return type == 'application/pdf' ||
      type.contains('officedocument') ||
      type == 'text/csv' ||
      type == 'text/plain' ||
      type == 'text/markdown';
}

/// 带鉴权的文档预览：先下载到临时文件，再交给 universal_document_viewer。
class DocumentPreviewPage extends StatefulWidget {
  const DocumentPreviewPage({
    super.key,
    required this.url,
    required this.name,
    this.headers = const {},
  });

  final String url;
  final String name;
  final Map<String, String> headers;

  @override
  State<DocumentPreviewPage> createState() => _DocumentPreviewPageState();
}

class _DocumentPreviewPageState extends State<DocumentPreviewPage> {
  File? _file;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final bytes = await _fetch();
      final dir = await Directory.systemTemp.createTemp('gzspace_doc');
      final safeName = _safeName(widget.name);
      final file = File('${dir.path}/$safeName');
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      setState(() {
        _file = file;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = '$error';
        _loading = false;
      });
    }
  }

  Future<Uint8List> _fetch() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client.getUrl(Uri.parse(widget.url));
      widget.headers.forEach(request.headers.set);
      final response = await request.close();
      if (response.statusCode != 200) {
        await response.drain<void>();
        throw 'HTTP ${response.statusCode}';
      }
      return await consolidateHttpClientResponseBytes(response);
    } finally {
      client.close(force: true);
    }
  }

  String _safeName(String raw) {
    final name = raw.trim().isEmpty ? 'document' : raw.trim();
    final cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    return cleaned.isEmpty ? 'document' : cleaned;
  }

  Future<void> _openExternal() async {
    final file = _file;
    if (file == null) return;
    final ok = await launchUrl(
      Uri.file(file.path),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('没有可用的打开方式')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        title: Text(
          widget.name.isEmpty ? '文档预览' : widget.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (_file != null)
            IconButton(
              tooltip: '用系统应用打开',
              onPressed: _openExternal,
              icon: const Icon(Icons.open_in_new, size: 19),
            ),
          if (useCustomWindowControls)
            const WindowControls(padding: EdgeInsets.zero),
          const SizedBox(width: 4),
        ],
      ),
      body: switch ((_loading, _error, _file)) {
        (true, _, _) => const _Loading(),
        (false, final error?, _) => _Failed(error: error, onRetry: _load),
        (false, _, final file?) => DocumentViewer.file(
          file.path,
          showToolbar: true,
          errorBuilder: (context, error) =>
              _Failed(error: '$error', onRetry: _load),
        ),
        _ => _Failed(error: '文档没有下载完成', onRetry: _load),
      },
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox.square(
            dimension: 26,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
          const SizedBox(height: 14),
          Text(
            '正在下载文档…',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.error, required this.onRetry});

  final String error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.description_outlined,
              size: 34,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 10),
            Text(
              '无法预览这份文档',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              error,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton(onPressed: onRetry, child: const Text('重试')),
          ],
        ),
      ),
    );
  }
}
