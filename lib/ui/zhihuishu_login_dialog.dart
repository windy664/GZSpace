import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import '../core/transport.dart';
import '../core/zhihuishu_login.dart';
import '../platform/notifications.dart';

String describeZhihuishuError(Object error) {
  if (error is TransportException) {
    return switch (error.code) {
      'unknown_method' => '后端还没有智慧树登录接口',
      'unauthorized' => 'Token 无效，请检查远程连接',
      'network' => '网络连接失败，请稍后重试',
      _ => error.message.isNotEmpty ? error.message : error.code,
    };
  }
  return '$error';
}

Future<bool> showZhihuishuLoginDialog(
  BuildContext context,
  AppController controller,
) async {
  final transport = controller.transport;
  if (transport == null) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('未连接后端')));
    return false;
  }
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) =>
        _ZhihuishuQrDialog(service: ZhihuishuLoginService(transport)),
  );
  if (confirmed == true) {
    // 本地头像刷新不阻塞弹窗关闭；失败也不影响后端已经写好的 cookies。
    unawaited(controller.refreshZhihuishuIdentity());
  }
  return confirmed == true;
}

class _ZhihuishuQrDialog extends StatefulWidget {
  const _ZhihuishuQrDialog({required this.service});

  final ZhihuishuLoginService service;

  @override
  State<_ZhihuishuQrDialog> createState() => _ZhihuishuQrDialogState();
}

class _ZhihuishuQrDialogState extends State<_ZhihuishuQrDialog> {
  ZhihuishuLoginStatus? _loginStatus;
  ZhihuishuQrSession? _session;
  ZhihuishuQrState? _last;
  String? _error;
  bool _loading = true;
  bool _polling = false;
  bool _finished = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _timer?.cancel();
    final session = _session;
    if (!_finished && session != null) {
      unawaited(widget.service.cancel(session.sessionId).catchError((_) {}));
    }
    super.dispose();
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
      _loginStatus = null;
      _last = null;
    });
    try {
      final status = await widget.service.status();
      if (!mounted) return;
      if (status.loggedIn) {
        _finished = true;
        setState(() {
          _loginStatus = status;
          _loading = false;
        });
        return;
      }
      await _startQr();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = describeZhihuishuError(error);
        _loading = false;
      });
    }
  }

  Future<void> _startQr() async {
    _timer?.cancel();
    final old = _session;
    if (old != null) {
      unawaited(widget.service.cancel(old.sessionId).catchError((_) {}));
    }
    setState(() {
      _loading = true;
      _error = null;
      _loginStatus = null;
      _session = null;
      _last = null;
      _finished = false;
    });
    try {
      final session = await widget.service.start();
      if (!mounted) return;
      setState(() {
        _session = session;
        _loading = false;
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = describeZhihuishuError(error);
        _loading = false;
      });
    }
  }

  void _tick() {
    if (!mounted) return;
    final expires = _session?.expiresAt;
    if (expires != null && DateTime.now().isAfter(expires)) {
      _timer?.cancel();
      setState(() {
        _last = ZhihuishuQrState(
          sessionId: _session?.sessionId ?? '',
          status: ZhihuishuQrStatus.expired,
          message: '二维码已过期',
        );
      });
      return;
    }
    setState(() {});
    unawaited(_poll());
  }

  Future<void> _poll() async {
    final session = _session;
    if (_polling || _finished || session == null) return;
    _polling = true;
    try {
      final state = await widget.service.poll(session.sessionId);
      if (!mounted || _finished) return;
      switch (state.status) {
        case ZhihuishuQrStatus.pending:
        case ZhihuishuQrStatus.scanned:
          setState(() {
            _last = state;
            _error = null;
          });
        case ZhihuishuQrStatus.confirmed:
          _finished = true;
          _timer?.cancel();
          unawaited(
            Notifications.instance.show(
              title: '智慧树已登录',
              body: '扫码确认成功，登录状态已更新',
            ),
          );
          if (mounted) Navigator.of(context).pop(true);
        case ZhihuishuQrStatus.expired:
        case ZhihuishuQrStatus.failed:
        case ZhihuishuQrStatus.cancelled:
          _timer?.cancel();
          setState(() => _last = state);
        case ZhihuishuQrStatus.unknown:
          setState(() => _error = '后端返回了未知的登录状态');
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = describeZhihuishuError(error));
    } finally {
      _polling = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loggedIn = _loginStatus?.loggedIn == true;
    final session = _session;
    final status = _last?.status ?? session?.status;

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.qr_code_2, size: 20),
          const SizedBox(width: 8),
          const Expanded(child: Text('智慧树登录')),
          IconButton(
            tooltip: '关闭',
            visualDensity: VisualDensity.compact,
            onPressed: () => Navigator.of(context).pop(false),
            icon: const Icon(Icons.close, size: 18),
          ),
        ],
      ),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (loggedIn) ...[
                const SizedBox(height: 4),
                Icon(
                  Icons.verified_user_outlined,
                  size: 42,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 10),
                const Center(child: Text('智慧树已登录')),
                const SizedBox(height: 4),
                Center(
                  child: Text(
                    _loginStatus?.checkedAt == null
                        ? '当前 cookies 有效'
                        : '当前 cookies 有效 · ${_formatTime(_loginStatus!.checkedAt!)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ] else if (_loading) ...[
                const SizedBox(height: 26),
                const Center(
                  child: SizedBox.square(
                    dimension: 26,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    session == null ? '正在获取登录状态…' : '正在获取二维码…',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 26),
              ] else if (_error != null && session == null) ...[
                const SizedBox(height: 10),
                Icon(
                  Icons.error_outline,
                  size: 34,
                  color: theme.colorScheme.error,
                ),
                const SizedBox(height: 10),
                Center(
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: OutlinedButton(
                    onPressed: _bootstrap,
                    child: const Text('重试'),
                  ),
                ),
              ] else if (session != null) ...[
                _statusText(theme, status),
                const SizedBox(height: 12),
                Center(child: _qrImage(theme, session.qrImageBase64)),
                const SizedBox(height: 12),
                Center(child: _countdown(theme, session)),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.secondaryContainer.withValues(
                      alpha: 0.55,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '请用「知到」App 扫码。不要用浏览器打开下面的短链：'
                    '实测只会跳首页，而且证书已过期。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSecondaryContainer,
                      height: 1.5,
                    ),
                  ),
                ),
                if (session.qrLink.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: SelectableText(
                          session.qrLink,
                          maxLines: 2,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '复制短链',
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: session.qrLink),
                          );
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              const SnackBar(content: Text('短链已复制')),
                            );
                        },
                        icon: const Icon(Icons.copy, size: 16),
                      ),
                    ],
                  ),
                ],
                if (_last?.message != null &&
                    _last!.message!.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    _last!.message!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('关闭'),
        ),
        if (loggedIn)
          TextButton(onPressed: _startQr, child: const Text('重新扫码')),
        if (!loggedIn && !_loading && session != null)
          FilledButton(onPressed: _startQr, child: const Text('刷新二维码')),
      ],
    );
  }

  Widget _statusText(ThemeData theme, ZhihuishuQrStatus? status) {
    final (text, color) = switch (status) {
      ZhihuishuQrStatus.scanned => ('已扫描，请在手机上确认', theme.colorScheme.primary),
      ZhihuishuQrStatus.expired => ('二维码已失效', theme.colorScheme.error),
      ZhihuishuQrStatus.failed ||
      ZhihuishuQrStatus.unknown => ('登录失败，请刷新二维码重试', theme.colorScheme.error),
      ZhihuishuQrStatus.cancelled => ('登录已取消', theme.colorScheme.error),
      _ => ('请用知到 App 扫码', theme.colorScheme.onSurfaceVariant),
    };
    return Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(color: color),
      ),
    );
  }

  Widget _qrImage(ThemeData theme, String raw) {
    final bytes = _decodeBase64(raw);
    return Container(
      width: 220,
      height: 220,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: bytes == null
          ? Icon(
              Icons.broken_image_outlined,
              color: theme.colorScheme.outline,
              size: 40,
            )
          : Image.memory(
              bytes,
              width: 200,
              height: 200,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.none,
              errorBuilder: (_, _, _) => Icon(
                Icons.broken_image_outlined,
                color: theme.colorScheme.outline,
                size: 40,
              ),
            ),
    );
  }

  Widget _countdown(ThemeData theme, ZhihuishuQrSession session) {
    final expires = session.expiresAt;
    if (expires == null) {
      return Text(
        '有效期由后端控制',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.outline,
        ),
      );
    }
    final left = expires.difference(DateTime.now());
    if (left.isNegative) {
      return Text(
        '二维码已过期',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.error,
        ),
      );
    }
    final seconds = left.inSeconds;
    final text =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    return Text(
      '有效期剩余 $text',
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.outline,
      ),
    );
  }

  Uint8List? _decodeBase64(String raw) {
    var value = raw.trim();
    if (value.isEmpty) return null;
    final comma = value.indexOf(',');
    if (value.startsWith('data:') && comma >= 0) {
      value = value.substring(comma + 1);
    }
    try {
      return base64Decode(value);
    } catch (_) {
      return null;
    }
  }

  String _formatTime(DateTime value) {
    final local = value.toLocal();
    String two(int number) => number.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }
}

/// 账号弹窗 / 首选项里的一行：显示登录态并提供扫码入口。
class ZhihuishuLoginTile extends StatefulWidget {
  const ZhihuishuLoginTile({super.key, required this.controller});

  final AppController controller;

  @override
  State<ZhihuishuLoginTile> createState() => _ZhihuishuLoginTileState();
}

class _ZhihuishuLoginTileState extends State<ZhihuishuLoginTile> {
  ZhihuishuLoginStatus? _status;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final transport = widget.controller.transport;
    if (transport == null) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '未连接后端';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final status = await ZhihuishuLoginService(transport).status();
      if (!mounted) return;
      setState(() {
        _status = status;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = describeZhihuishuError(error);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loggedIn = _status?.loggedIn == true;
    final subtitle = _loading
        ? '正在检查登录状态…'
        : _error != null
        ? _error!
        : loggedIn
        ? '已登录 · ${_status?.method ?? 'cookies'}'
        : '未登录 · cookies 需要续期';
    return Row(
      children: [
        Icon(
          loggedIn ? Icons.check_circle_outline : Icons.qr_code_2,
          size: 18,
          color: loggedIn
              ? theme.colorScheme.primary
              : theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('智慧树账号', style: theme.textTheme.bodyMedium),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: _error != null
                      ? theme.colorScheme.error
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        TextButton(
          onPressed: _loading
              ? null
              : () async {
                  final ok = await showZhihuishuLoginDialog(
                    context,
                    widget.controller,
                  );
                  await _load();
                  if (ok && context.mounted) {
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(const SnackBar(content: Text('智慧树已登录')));
                  }
                },
          child: Text(loggedIn ? '查看状态' : '登录/续期'),
        ),
      ],
    );
  }
}
