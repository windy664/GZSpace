/// 传输抽象：HTTP 与 C ABI 是同一份接口的两种实现。
///
/// 契约见 Ru41 `docs/ffi-api.md` §0：**成功响应的 JSON 与 HTTP 逐字段相同**，
/// 所以上层只认方法名和 JSON，不关心底层走 socket 还是 FFI。
library;

/// 统一错误：`code` 是稳定的字符串（`not_found` / `busy` …），
/// `retryable` 表示「同一请求稍后重试可能成功」。
class TransportException implements Exception {
  const TransportException(
    this.code,
    this.message, {
    this.retryable = false,
    this.statusCode,
  });

  final String code;
  final String message;
  final bool retryable;

  /// 只有 HTTP 有；FFI 为 null。
  final int? statusCode;

  bool get unauthorized => code == 'unauthorized';

  @override
  String toString() => 'TransportException($code, $message)';
}

/// 变更信号。两种来源归一到同一个形状：
/// - HTTP：SSE 的 `DomainEvent`（`type` = `kind`，`data` 为完整事件）
/// - FFI：`todos.changed` 这类通知（`data` 为 null）
///
/// 界面收到后**重新拉数据**，不要拿它当数据源。
class TransportEvent {
  const TransportEvent({required this.type, this.at, this.data});

  final String type;
  final int? at;
  final Map<String, dynamic>? data;
}

/// 附件上传能力：multipart 只有 HTTP 传输实现（FFI 瘦核心暂无此接口）。
///
/// 契约见 `docs/backend-proposal-affairs.md`：
/// `POST /api/v1/affairs/{id}/attachments`（field=file, field_key=...）。
abstract interface class AttachmentUploader {
  Future<Map<String, dynamic>> uploadAffairAttachment({
    required String affairId,
    required String fieldKey,
    required String filePath,
    required String fileName,
  });
}

/// 传输层接口。
abstract class Ru41Transport {
  /// 展示用标识，例如 `http://192.168.1.223:4141` 或 `ffi:/data/state.db`。
  String get label;

  /// 调用一个方法。`params` 省略等价于 `{}`。
  ///
  /// 返回值是解码后的 JSON（`List` 或 `Map`）。
  Future<dynamic> call(String method, [Map<String, dynamic>? params]);

  /// 变更事件流。HTTP 是 SSE（带断线续传），FFI 只有同 handle 的写操作。
  /// [after] 是事件游标起点（SSE 用，避免重放历史）；FFI 忽略。
  Stream<TransportEvent> events({int? after});

  /// 单次运行的流式事件（`GET /api/v1/tasks/{id}/stream`）。
  ///
  /// 默认空实现：后端运行流尚未上线，FFI 瘦核心也没有这个概念。
  Stream<TransportEvent> taskStream(int taskId, {int after = 0}) =>
      const Stream.empty();

  Future<void> dispose();
}

/// 把后端返回的错误体解析成 [TransportException]。
///
/// 文档 §7.2 定的是 `{"error":{"code","message","retryable"}}`；为了让前后端
/// 灰度期不互相卡住，这里同时兼容旧的 `{"error":"string"}` 形态。
TransportException parseErrorBody(int statusCode, dynamic body) {
  final error = body is Map ? body['error'] : null;
  if (error is Map) {
    return TransportException(
      error['code'] as String? ?? 'http_$statusCode',
      error['message'] as String? ?? '',
      retryable: error['retryable'] as bool? ?? false,
      statusCode: statusCode,
    );
  }
  if (error is String) {
    return TransportException(error, error, statusCode: statusCode);
  }
  return TransportException('http_$statusCode', '', statusCode: statusCode);
}
