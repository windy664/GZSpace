import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';

/// 连接设置：服务器地址与 token，存进系统钥匙串后立刻重连。
Future<void> showConnectionDialog(
  BuildContext context,
  AppController controller,
) async {
  final base = TextEditingController(text: controller.baseUrl);
  final token = TextEditingController(text: controller.token);
  var obscure = true;
  var busy = false;
  String? error;

  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final theme = Theme.of(context);
        return AlertDialog(
          title: const Text('连接设置'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: base,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Ru41 地址',
                    hintText: 'http://192.168.1.223:4141',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: token,
                  obscureText: obscure,
                  decoration: InputDecoration(
                    labelText: 'API Token',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: obscure ? '显示' : '隐藏',
                      onPressed: () => setState(() => obscure = !obscure),
                      icon: Icon(
                        obscure ? Icons.visibility_off : Icons.visibility,
                        size: 18,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '保存后写入系统钥匙串（Android Keystore / iOS Keychain / '
                  'Windows DPAPI / Linux libsecret），下次启动自动读取。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.outline,
                    height: 1.5,
                  ),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: busy
                  ? null
                  : () async {
                      await controller.clearSavedConnection();
                      if (context.mounted) {
                        Navigator.of(context).pop();
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            const SnackBar(content: Text('已清除保存的地址与 token')),
                          );
                      }
                    },
              child: const Text('清除'),
            ),
            TextButton(
              onPressed: busy ? null : () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      final url = base.text.trim();
                      final uri = Uri.tryParse(url);
                      if (uri == null ||
                          !(uri.scheme == 'http' || uri.scheme == 'https') ||
                          uri.host.isEmpty) {
                        setState(() => error = '地址要形如 http://host:port');
                        return;
                      }
                      setState(() {
                        busy = true;
                        error = null;
                      });
                      final result = await controller.reconnect(
                        baseUrl: url,
                        token: token.text,
                      );
                      if (!context.mounted) return;
                      setState(() => busy = false);
                      Navigator.of(context).pop();
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(
                            content: Text(
                              result.stored
                                  ? '已保存到钥匙串并重连'
                                  : '已重连（钥匙串不可用，仅本次生效）',
                            ),
                          ),
                        );
                    },
              child: Text(busy ? '连接中…' : '保存并重连'),
            ),
          ],
        );
      },
    ),
  );

  base.dispose();
  token.dispose();
}
