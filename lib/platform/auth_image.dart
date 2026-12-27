import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

/// 带鉴权头的图片：内存缓存（Flutter ImageCache）+ 磁盘缓存。
///
/// 后端媒体/头像都要求 `Authorization: Bearer`，Flutter 自带的
/// `Image.network` 只有内存缓存，重启后会重新下载。这里把字节落到
/// 应用支持目录 `image_cache/`，重启后直接读盘。
class AuthImage extends StatefulWidget {
  const AuthImage({
    super.key,
    required this.url,
    this.headers,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.cacheWidth,
    this.cacheHeight,
    this.placeholder,
    this.errorBuilder,
  });

  final String url;
  final Map<String, String>? headers;
  final double? width;
  final double? height;
  final BoxFit fit;
  final int? cacheWidth;
  final int? cacheHeight;
  final Widget? placeholder;
  final Widget Function(BuildContext context)? errorBuilder;

  /// 清空磁盘图片缓存（下次会重新下载）。
  static Future<void> clearDiskCache() async {
    try {
      final dir = await _cacheDir();
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {
      // 清理失败不影响使用。
    }
  }

  static Future<Directory> _cacheDir() async {
    final base = await getApplicationSupportDirectory();
    return Directory('${base.path}/image_cache');
  }

  @override
  State<AuthImage> createState() => _AuthImageState();
}

class _AuthImageState extends State<AuthImage> {
  Future<Uint8List?>? _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didUpdateWidget(covariant AuthImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _future = _load();
    }
  }

  Future<Uint8List?> _load() async {
    if (widget.url.isEmpty) return null;
    try {
      final dir = await AuthImage._cacheDir();
      await dir.create(recursive: true);
      final file = File('${dir.path}/${_hash(widget.url)}.img');
      if (await file.exists()) {
        final cached = await file.readAsBytes();
        if (cached.isNotEmpty) return cached;
      }
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15);
      try {
        final request = await client.getUrl(Uri.parse(widget.url));
        for (final entry in (widget.headers ?? const {}).entries) {
          request.headers.set(entry.key, entry.value);
        }
        final response = await request.close();
        if (response.statusCode != 200) {
          await response.drain<void>();
          return null;
        }
        final bytes = await consolidateHttpClientResponseBytes(response);
        if (bytes.isEmpty) return null;
        await file.writeAsBytes(bytes, flush: true);
        return bytes;
      } finally {
        client.close(force: true);
      }
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return widget.placeholder ?? const SizedBox.shrink();
        }
        final bytes = snapshot.data;
        if (bytes == null) {
          return widget.errorBuilder?.call(context) ??
              widget.placeholder ??
              const SizedBox.shrink();
        }
        return Image.memory(
          bytes,
          width: widget.width,
          height: widget.height,
          fit: widget.fit,
          cacheWidth: widget.cacheWidth,
          cacheHeight: widget.cacheHeight,
          gaplessPlayback: true,
          filterQuality: FilterQuality.low,
          errorBuilder: (context, _, _) =>
              widget.errorBuilder?.call(context) ?? const SizedBox.shrink(),
        );
      },
    );
  }

  /// FNV-1a 64 位：稳定、无依赖，用作缓存文件名。
  static String _hash(String value) {
    var hash = 0xcbf29ce484222325;
    for (final unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }
}
