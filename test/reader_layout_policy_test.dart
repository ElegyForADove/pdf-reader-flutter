import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_reader/core/data/models.dart';
import 'package:pdf_reader/features/reader/reader_layout_policy.dart';

void main() {
  group('resolveReaderLayout 大页数阅读模式策略', () {
    test('小页数且全局纵向时保持连续滚动', () {
      expect(
        resolveReaderLayout(
          global: ReaderLayout.scroll,
          pageCount: 50,
        ),
        ReaderLayout.scroll,
      );
    });

    test('大页数（>=120 页）且未单独设置时自动用单页翻页，避免一次性挂载全部页', () {
      expect(
        resolveReaderLayout(
          global: ReaderLayout.scroll,
          pageCount: kContinuousPageThreshold,
        ),
        ReaderLayout.pager,
      );
      expect(
        resolveReaderLayout(
          global: ReaderLayout.scroll,
          pageCount: 1500,
        ),
        ReaderLayout.pager,
      );
    });

    test('页数为 0（页数尚未解析出来）时不误判为大书', () {
      expect(
        resolveReaderLayout(
          global: ReaderLayout.scroll,
          pageCount: 0,
        ),
        ReaderLayout.scroll,
      );
    });

    test('按书覆盖优先级最高：大书也能强制切回纵向连续', () {
      expect(
        resolveReaderLayout(
          global: ReaderLayout.scroll,
          pageCount: 800,
          docOverride: ReaderLayout.scroll,
        ),
        ReaderLayout.scroll,
      );
      expect(
        resolveReaderLayout(
          global: ReaderLayout.scroll,
          pageCount: 20,
          docOverride: ReaderLayout.pager,
        ),
        ReaderLayout.pager,
      );
    });
  });
}
