import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/transport.dart';

/// 表单类办事事项：后端下发字段 schema，前端原生渲染与提交。
///
/// 契约见 `docs/backend-proposal-affairs.md`：
/// `GET /api/v1/affairs/{id}/form` → schema；
/// `POST /api/v1/affairs/{id}/submit` → {ok, instance_id, message, errors}。
class AffairFormPage extends StatefulWidget {
  const AffairFormPage({
    super.key,
    required this.controller,
    required this.cardId,
    required this.schema,
    this.onFallback,
  });

  final AppController controller;
  final String cardId;
  final AffairFormSchema schema;

  /// 表单里有前端暂不支持的控件时，允许退回网页办理。
  final VoidCallback? onFallback;

  @override
  State<AffairFormPage> createState() => _AffairFormPageState();
}

enum AffairFieldType {
  text,
  textarea,
  number,
  select,
  radio,
  checkbox,
  date,
  unsupported,
}

class AffairFieldOption {
  const AffairFieldOption({required this.value, required this.label});

  final String value;
  final String label;

  factory AffairFieldOption.fromJson(Map<String, dynamic> json) =>
      AffairFieldOption(
        value: '${json['value'] ?? json['id'] ?? ''}',
        label: '${json['label'] ?? json['name'] ?? json['value'] ?? ''}',
      );
}

class AffairField {
  const AffairField({
    required this.key,
    required this.label,
    required this.type,
    required this.required,
    this.placeholder,
    this.help,
    this.options = const [],
    this.maxLength,
    this.rawType = '',
  });

  final String key;
  final String label;
  final AffairFieldType type;
  final bool required;
  final String? placeholder;
  final String? help;
  final List<AffairFieldOption> options;
  final int? maxLength;
  final String rawType;

  factory AffairField.fromJson(Map<String, dynamic> json) {
    final raw = '${json['type'] ?? 'text'}'.toLowerCase();
    final type = switch (raw) {
      'text' || 'input' || 'string' => AffairFieldType.text,
      'textarea' || 'multiline' || 'text_area' => AffairFieldType.textarea,
      'number' || 'int' || 'integer' || 'decimal' => AffairFieldType.number,
      'select' || 'dropdown' => AffairFieldType.select,
      'radio' => AffairFieldType.radio,
      'checkbox' || 'switch' => AffairFieldType.checkbox,
      'date' || 'datetime' || 'datetime-local' => AffairFieldType.date,
      _ => AffairFieldType.unsupported,
    };
    return AffairField(
      key: '${json['key'] ?? json['name'] ?? ''}',
      label: '${json['label'] ?? json['title'] ?? json['key'] ?? ''}',
      type: type,
      required: json['required'] == true,
      placeholder: json['placeholder'] as String?,
      help: json['help'] as String?,
      maxLength: (json['maxLength'] as num?)?.toInt(),
      rawType: raw,
      options: [
        for (final option in (json['options'] as List?) ?? const [])
          if (option is Map<String, dynamic>)
            AffairFieldOption.fromJson(option),
      ],
    );
  }
}

class AffairFormSchema {
  const AffairFormSchema({
    required this.title,
    required this.fields,
    this.description,
    this.submitLabel = '提交',
  });

  final String title;
  final String? description;
  final List<AffairField> fields;
  final String submitLabel;

  bool get hasUnsupported =>
      fields.any((field) => field.type == AffairFieldType.unsupported);

  factory AffairFormSchema.fromJson(Map<String, dynamic> json) {
    final data = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;
    return AffairFormSchema(
      title: '${data['title'] ?? '填写表单'}',
      description: data['description'] as String?,
      submitLabel: '${data['submit_label'] ?? data['submitLabel'] ?? '提交'}',
      fields: [
        for (final item in (data['fields'] as List?) ?? const [])
          if (item is Map<String, dynamic>) AffairField.fromJson(item),
      ],
    );
  }
}

class _AffairFormPageState extends State<AffairFormPage> {
  final _controllers = <String, TextEditingController>{};
  final _values = <String, dynamic>{};
  final _errors = <String, String>{};
  bool _submitting = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    for (final field in widget.schema.fields) {
      if (field.type == AffairFieldType.checkbox) {
        _values[field.key] = false;
      } else if (field.type == AffairFieldType.select ||
          field.type == AffairFieldType.radio) {
        if (field.options.isNotEmpty) {
          _values[field.key] = field.options.first.value;
        }
      } else {
        final controller = TextEditingController();
        _controllers[field.key] = controller;
      }
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _collect() {
    final payload = <String, dynamic>{};
    for (final field in widget.schema.fields) {
      if (field.type == AffairFieldType.checkbox ||
          field.type == AffairFieldType.select ||
          field.type == AffairFieldType.radio) {
        payload[field.key] = _values[field.key];
      } else {
        final text = _controllers[field.key]?.text.trim() ?? '';
        if (text.isNotEmpty) payload[field.key] = text;
      }
    }
    return payload;
  }

  Future<void> _submit() async {
    final errors = <String, String>{};
    for (final field in widget.schema.fields) {
      if (!field.required) continue;
      final value = _values[field.key] ?? _controllers[field.key]?.text.trim();
      if (value == null ||
          (value is String && value.trim().isEmpty) ||
          value == false) {
        errors[field.key] = '必填';
      }
    }
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
    });
    if (errors.isNotEmpty) return;

    final transport = widget.controller.transport;
    if (transport == null) {
      setState(() => _errors['_'] = '未连接后端');
      return;
    }
    setState(() => _submitting = true);
    try {
      final result = await transport.call('affairs.submit', {
        'id': widget.cardId,
        'values': _collect(),
      });
      if (!mounted) return;
      final map = result is Map<String, dynamic> ? result : const {};
      final ok = map['ok'] != false;
      final fieldErrors = map['errors'];
      if (!ok) {
        if (fieldErrors is Map) {
          setState(() {
            for (final entry in fieldErrors.entries) {
              _errors['${entry.key}'] = '${entry.value}';
            }
          });
        } else {
          setState(() => _errors['_'] = '${map['message'] ?? '提交失败'}');
        }
        return;
      }
      setState(() => _done = true);
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('已提交'),
          content: Text('${map['message'] ?? '申请已提交，可在办事大厅查看进度。'}'),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('好'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (_done) Navigator.of(context).maybePop();
    } on TransportException catch (error) {
      if (!mounted) return;
      setState(() {
        _errors['_'] = error.code == 'unknown_method'
            ? '后端还没有 affairs.submit'
            : '提交失败：${error.code}';
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final schema = widget.schema;

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(title: Text(schema.title)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
            children: [
              if ((schema.description ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Text(
                    schema.description!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.6,
                    ),
                  ),
                ),
              if (schema.hasUnsupported)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline, size: 16),
                      const SizedBox(width: 8),
                      const Expanded(child: Text('这张表单含前端暂不支持的控件，建议用网页办理。')),
                      if (widget.onFallback != null)
                        TextButton(
                          onPressed: widget.onFallback,
                          child: const Text('网页办理'),
                        ),
                    ],
                  ),
                ),
              for (final field in schema.fields) _field(context, field),
              if (_errors['_'] != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    _errors['_']!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('affair-submit'),
                      onPressed: _submitting ? null : _submit,
                      child: Text(_submitting ? '提交中…' : schema.submitLabel),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(BuildContext context, AffairField field) {
    final theme = Theme.of(context);
    final error = _errors[field.key];
    final label = Row(
      children: [
        Text(
          field.label,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        if (field.required)
          Text(' *', style: TextStyle(color: theme.colorScheme.error)),
      ],
    );

    Widget inner;
    switch (field.type) {
      case AffairFieldType.textarea:
        inner = TextField(
          key: ValueKey('affair-${field.key}'),
          controller: _controllers[field.key],
          minLines: 3,
          maxLines: 8,
          maxLength: field.maxLength,
          decoration: InputDecoration(
            hintText: field.placeholder,
            border: const OutlineInputBorder(),
            errorText: error,
          ),
        );
      case AffairFieldType.select:
      case AffairFieldType.radio:
        inner = Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final option in field.options)
              ChoiceChip(
                key: ValueKey('affair-${field.key}-${option.value}'),
                label: Text(option.label),
                selected: _values[field.key] == option.value,
                onSelected: (_) =>
                    setState(() => _values[field.key] = option.value),
              ),
          ],
        );
      case AffairFieldType.checkbox:
        inner = CheckboxListTile(
          key: ValueKey('affair-${field.key}'),
          value: _values[field.key] == true,
          onChanged: (value) =>
              setState(() => _values[field.key] = value ?? false),
          title: Text(field.help ?? '我已确认以上信息真实有效'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
        );
      case AffairFieldType.date:
        inner = TextField(
          key: ValueKey('affair-${field.key}'),
          controller: _controllers[field.key],
          decoration: InputDecoration(
            hintText: field.placeholder ?? 'YYYY-MM-DD',
            border: const OutlineInputBorder(),
            errorText: error,
          ),
        );
      case AffairFieldType.unsupported:
        inner = Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            '控件 ${field.rawType} 暂不支持原生渲染',
            style: theme.textTheme.bodySmall,
          ),
        );
      case AffairFieldType.number:
      case AffairFieldType.text:
        inner = TextField(
          key: ValueKey('affair-${field.key}'),
          controller: _controllers[field.key],
          keyboardType: field.type == AffairFieldType.number
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text,
          maxLength: field.maxLength,
          decoration: InputDecoration(
            hintText: field.placeholder,
            border: const OutlineInputBorder(),
            errorText: error,
          ),
        );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          label,
          const SizedBox(height: 6),
          inner,
          if ((field.help ?? '').isNotEmpty &&
              field.type != AffairFieldType.checkbox)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                field.help!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.outline,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
