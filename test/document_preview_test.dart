import 'package:flutter_test/flutter_test.dart';

import 'package:gzspace/ui/document_preview_page.dart';

void main() {
  test('Office / PDF / 文本按扩展名进入应用内预览', () {
    for (final name in [
      '通知.pdf',
      '报告.docx',
      '成绩.xlsx',
      '答辩.pptx',
      '名单.csv',
      '说明.txt',
      '笔记.md',
    ]) {
      expect(isPreviewableDocument(name), isTrue, reason: name);
    }
  });

  test('MIME 也能识别', () {
    expect(isPreviewableDocument('无扩展名', 'application/pdf'), isTrue);
    expect(
      isPreviewableDocument(
        '无扩展名',
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      ),
      isTrue,
    );
  });

  test('压缩包、旧二进制 Office、图片不进入文档预览', () {
    for (final name in ['资料.zip', '旧文档.doc', '旧表格.xls', '照片.jpg']) {
      expect(isPreviewableDocument(name), isFalse, reason: name);
    }
  });
}
