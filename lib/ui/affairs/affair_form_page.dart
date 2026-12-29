import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../backdrop.dart';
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
    this.pickFiles,
  });

  final AppController controller;
  final String cardId;
  final AffairFormSchema schema;

  /// 测试可注入的文件选择器；默认走系统文件对话框。
  final Future<List<AffairPickedFile>> Function(AffairField field)? pickFiles;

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
  upload,
  unsupported,
}

/// 已选文件的轻量描述（真实路径 + 大小由选择器给出）。
class AffairPickedFile {
  const AffairPickedFile({
    required this.name,
    required this.path,
    required this.size,
  });

  final String name;
  final String path;
  final int size;
}

/// 上传成功后的附件引用；提交时只把 id 交给后端。
class AffairAttachment {
  const AffairAttachment({required this.id, required this.name, this.size = 0});

  final String id;
  final String name;
  final int size;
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
    this.accept = const [],
    this.maxSize,
    this.multiple = true,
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

  /// 附件允许的扩展名（不含点，小写）；空表示不限。
  final List<String> accept;

  /// 单个附件大小上限（字节）；null 表示后端没限制。
  final int? maxSize;

  /// 是否允许多个附件。
  final bool multiple;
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
      'upload' || 'file' || 'attachment' => AffairFieldType.upload,
      _ => AffairFieldType.unsupported,
    };
    final acceptRaw = json['accept'];
    final accept = acceptRaw is List
        ? [
            for (final item in acceptRaw)
              if (item is String)
                item.trim().replaceFirst('.', '').toLowerCase(),
          ].where((item) => item.isNotEmpty).toList()
        : acceptRaw is String
        ? acceptRaw
              .split(',')
              .map((item) => item.trim().replaceFirst('.', '').toLowerCase())
              .where((item) => item.isNotEmpty)
              .toList()
        : const <String>[];
    final maxSize =
        (json['max_size'] as num?)?.toInt() ??
        (json['maxSize'] as num?)?.toInt();
    return AffairField(
      key: '${json['key'] ?? json['name'] ?? ''}',
      label: '${json['label'] ?? json['title'] ?? json['key'] ?? ''}',
      type: type,
      required: json['required'] == true,
      placeholder: json['placeholder'] as String?,
      help: json['help'] as String?,
      maxLength: (json['maxLength'] as num?)?.toInt(),
      accept: accept,
      maxSize: maxSize,
      multiple: json['multiple'] as bool? ?? true,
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
  final _attachments = <String, List<AffairAttachment>>{};
  final _uploading = <String>{};
  final _uploadErrors = <String, String>{};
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
      } else if (field.type != AffairFieldType.upload) {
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
      if (field.type == AffairFieldType.upload) {
        final ids = [
          for (final item in _attachments[field.key] ?? const []) item.id,
        ];
        if (ids.isNotEmpty) payload[field.key] = ids;
      } else if (field.type == AffairFieldType.checkbox ||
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
    if (_uploading.isNotEmpty) return;
    final errors = <String, String>{};
    for (final field in widget.schema.fields) {
      if (!field.required) continue;
      if (field.type == AffairFieldType.upload) {
        if ((_attachments[field.key] ?? const []).isEmpty) {
          errors[field.key] = '请上传附件';
        }
        continue;
      }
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
      backgroundColor: pageBackground(context),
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
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline, size: 16),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '这张表单含前端暂不支持的控件，暂时无法提交；'
                          '需要后端把这些控件也映射成字段。',
                        ),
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
                      onPressed:
                          _submitting ||
                              schema.hasUnsupported ||
                              _uploading.isNotEmpty
                          ? null
                          : _submit,
                      child: Text(
                        _submitting
                            ? '提交中…'
                            : _uploading.isNotEmpty
                            ? '附件上传中…'
                            : schema.submitLabel,
                      ),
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

  Widget _uploadField(BuildContext context, AffairField field, String? error) {
    final theme = Theme.of(context);
    final items = _attachments[field.key] ?? const <AffairAttachment>[];
    final uploading = _uploading.contains(field.key);
    final uploadError = _uploadErrors[field.key];
    final hint = _uploadHint(field);
    final canPick = field.multiple || items.isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in items)
          Container(
            key: ValueKey('affair-${field.key}-file-${item.id}'),
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.insert_drive_file_outlined,
                  size: 18,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                if (item.size > 0)
                  Text(
                    _formatSize(item.size),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                IconButton(
                  tooltip: '移除',
                  onPressed: uploading
                      ? null
                      : () => setState(() {
                          _attachments[field.key]?.remove(item);
                          if ((_attachments[field.key] ?? const []).isEmpty) {
                            _attachments.remove(field.key);
                          }
                        }),
                  icon: const Icon(Icons.close, size: 16),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 28,
                    height: 28,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 6),
        Row(
          children: [
            OutlinedButton.icon(
              key: ValueKey('affair-${field.key}-pick'),
              onPressed: uploading || !canPick
                  ? null
                  : () => _pickAndUpload(field),
              icon: uploading
                  ? const SizedBox.square(
                      dimension: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.attach_file, size: 18),
              label: Text(
                uploading
                    ? '上传中…'
                    : field.multiple
                    ? (items.isEmpty ? '选择文件' : '继续添加')
                    : '选择文件',
              ),
            ),
            if (hint.isNotEmpty) ...[
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  hint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
              ),
            ],
          ],
        ),
        if (uploadError != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              uploadError,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          )
        else if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              error,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
      ],
    );
  }

  String _uploadHint(AffairField field) {
    final parts = <String>[];
    if (field.accept.isNotEmpty) {
      parts.add(field.accept.map((item) => item.toUpperCase()).join(' / '));
    }
    if (field.maxSize != null) {
      parts.add('单个不超过 ${_formatSize(field.maxSize!)}');
    }
    if (field.multiple) parts.add('可多选');
    return parts.join(' · ');
  }

  Future<void> _pickAndUpload(AffairField field) async {
    if (_uploading.contains(field.key)) return;
    final transport = widget.controller.transport;
    if (transport is! AttachmentUploader) {
      setState(() => _uploadErrors[field.key] = '当前连接方式不支持附件上传');
      return;
    }
    final uploader = transport as AttachmentUploader;

    List<AffairPickedFile> picked;
    try {
      picked = await (widget.pickFiles ?? _pickWithFileSelector)(field);
    } catch (error) {
      if (!mounted) return;
      setState(() => _uploadErrors[field.key] = '选择文件失败：$error');
      return;
    }
    if (picked.isEmpty || !mounted) return;

    for (final file in picked) {
      final invalid = _validatePicked(field, file);
      if (invalid != null) {
        setState(() => _uploadErrors[field.key] = invalid);
        return;
      }
    }

    setState(() {
      _uploading.add(field.key);
      _uploadErrors.remove(field.key);
    });
    try {
      for (final file in picked) {
        try {
          final result = await uploader.uploadAffairAttachment(
            affairId: widget.cardId,
            fieldKey: field.key,
            filePath: file.path,
            fileName: file.name,
          );
          if (!mounted) return;
          if (result['ok'] == false) {
            throw TransportException(
              'upload_failed',
              '${result['message'] ?? result['error'] ?? '上传失败'}',
            );
          }
          final id = '${result['attachment_id'] ?? result['id'] ?? ''}';
          if (id.isEmpty) {
            throw const TransportException('upload_failed', '后端没有返回附件 id');
          }
          final name = '${result['name'] ?? file.name}';
          final size = (result['size'] as num?)?.toInt() ?? file.size;
          setState(() {
            final list = field.multiple
                ? _attachments.putIfAbsent(field.key, () => [])
                : (_attachments[field.key] = []);
            if (!list.any((item) => item.id == id)) {
              list.add(AffairAttachment(id: id, name: name, size: size));
            }
            _errors.remove(field.key);
          });
        } on TransportException catch (error) {
          if (!mounted) return;
          setState(() {
            _uploadErrors[field.key] = switch (error.code) {
              'unknown_method' ||
              'not_found' ||
              'http_404' ||
              'http_405' => '后端还没有附件上传接口',
              'network' => '网络中断，上传失败',
              _ =>
                error.message.isNotEmpty ? error.message : '上传失败：${error.code}',
            };
          });
        } catch (error) {
          if (!mounted) return;
          setState(() => _uploadErrors[field.key] = '上传失败：$error');
        }
      }
    } finally {
      if (mounted) setState(() => _uploading.remove(field.key));
    }
  }

  /// 常见扩展名 → MIME，移动端文件选择器主要认 MIME。
  static const _mimeByExtension = <String, String>{
    'pdf': 'application/pdf',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'gif': 'image/gif',
    'webp': 'image/webp',
    'txt': 'text/plain',
    'doc': 'application/msword',
    'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls': 'application/vnd.ms-excel',
    'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'ppt': 'application/vnd.ms-powerpoint',
    'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'zip': 'application/zip',
    'mp3': 'audio/mpeg',
    'mp4': 'video/mp4',
  };

  Future<List<AffairPickedFile>> _pickWithFileSelector(
    AffairField field,
  ) async {
    final mimeTypes = [
      for (final extension in field.accept)
        if (_mimeByExtension[extension] != null) _mimeByExtension[extension]!,
    ];
    final groups = field.accept.isEmpty
        ? const <XTypeGroup>[]
        : [
            XTypeGroup(
              label: field.label,
              extensions: field.accept,
              mimeTypes: mimeTypes.isEmpty ? null : mimeTypes,
            ),
          ];
    final files = <XFile>[];
    if (field.multiple) {
      try {
        files.addAll(await openFiles(acceptedTypeGroups: groups));
      } on UnimplementedError {
        // 某些移动端只实现了单选，退回到一次选一个。
        final file = await openFile(acceptedTypeGroups: groups);
        if (file != null) files.add(file);
      }
    } else {
      final file = await openFile(acceptedTypeGroups: groups);
      if (file != null) files.add(file);
    }
    return [
      for (final file in files)
        AffairPickedFile(
          name: file.name,
          path: file.path,
          size: await file.length(),
        ),
    ];
  }

  String? _validatePicked(AffairField field, AffairPickedFile file) {
    if (field.maxSize != null && file.size > field.maxSize!) {
      return '${file.name} 超过 ${_formatSize(field.maxSize!)}';
    }
    if (field.accept.isNotEmpty) {
      final name = file.name.toLowerCase();
      final dot = name.lastIndexOf('.');
      final extension = dot < 0 ? '' : name.substring(dot + 1);
      if (!field.accept.contains(extension)) {
        return '${file.name} 类型不支持';
      }
    }
    return null;
  }

  static String _formatSize(int bytes) {
    if (bytes >= 1024 * 1024) {
      final value = bytes / (1024 * 1024);
      return '${value.toStringAsFixed(value >= 10 ? 0 : 1)} MB';
    }
    if (bytes >= 1024) {
      final value = bytes / 1024;
      return '${value.toStringAsFixed(value >= 10 ? 0 : 1)} KB';
    }
    return '$bytes B';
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

    // 后端旧字段会带「附件暂不支持」的说明；前端已经支持，不再展示。
    final help =
        field.type == AffairFieldType.upload &&
            (field.help ?? '').contains('暂不支持')
        ? null
        : field.help;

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
      case AffairFieldType.upload:
        inner = _uploadField(context, field, error);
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
          if ((help ?? '').isNotEmpty && field.type != AffairFieldType.checkbox)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                help!,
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
