import 'package:material_ui/material_ui.dart';

import '../core/app_controller.dart';
import '../core/settings_store.dart';

/// 连接设置：服务器地址 + API token。
///
/// token 至少 24 字节是后端的硬校验（`ApiState::new`），这里提前拦住，
/// 免得用户提交后才看到 401。
class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key, required this.controller});

  final AppController controller;

  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  final _formKey = GlobalKey<FormState>();
  final _urlController = TextEditingController();
  final _tokenController = TextEditingController();
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    widget.controller.store.load().then((settings) {
      if (!mounted || settings == null) return;
      _urlController.text = settings.baseUrl;
      _tokenController.text = settings.token;
    });
  }

  @override
  void dispose() {
    _urlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    await widget.controller.connect(
      AppSettings(
        baseUrl: _urlController.text.trim(),
        token: _tokenController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('GZSpace', style: theme.textTheme.headlineMedium),
                  const SizedBox(height: 8),
                  Text(
                    '连接你的 Ru41 后端',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 32),
                  TextFormField(
                    controller: _urlController,
                    keyboardType: TextInputType.url,
                    autofillHints: const [AutofillHints.url],
                    decoration: const InputDecoration(
                      labelText: '服务器地址',
                      hintText: 'http://192.168.1.10:4141',
                      prefixIcon: Icon(Icons.dns_outlined),
                    ),
                    validator: (value) {
                      final text = value?.trim() ?? '';
                      if (text.isEmpty) return '必填';
                      final uri = Uri.tryParse(text);
                      if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
                        return '需要完整地址，含 http:// 或 https://';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _tokenController,
                    obscureText: _obscure,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      labelText: 'API token',
                      helperText: '与 [api].token 或 RU41_API_TOKEN 一致',
                      prefixIcon: const Icon(Icons.key_outlined),
                      suffixIcon: IconButton(
                        onPressed: () => setState(() => _obscure = !_obscure),
                        icon: Icon(
                          _obscure ? Icons.visibility : Icons.visibility_off,
                        ),
                      ),
                    ),
                    validator: (value) {
                      final text = value?.trim() ?? '';
                      if (text.isEmpty) return '必填';
                      if (text.length < 24) return 'token 至少 24 字节';
                      return null;
                    },
                  ),
                  if (widget.controller.lastError != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      widget.controller.lastError!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: widget.controller.busy ? null : _submit,
                    child: widget.controller.busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('连接'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
