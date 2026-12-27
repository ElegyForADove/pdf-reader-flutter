// 阅读模式选择策略（纯函数，便于单元测试）
//
// 依据 Syncfusion 36.1.30 源码：
// continuous 模式会一次性把全部 pageCount 个 PdfPageView 生成到 Column / Row 里
// （List.generate(pageCount)），页数很大时挂载开销和帧耗时都急剧上升。
// 而 single 模式只围绕当前页渲染图片，适合大部头文档。

import '../../core/data/models.dart';

/// 超过该页数时，若用户未指定按书模式，默认用单页翻页代替纵向连续滚动。
const int kContinuousPageThreshold = 120;

/// 计算某本书实际使用的阅读模式。
///
/// 优先级：按书覆盖 [docOverride] > 大页数保护（大书 + 全局纵向 → 单页） > 全局偏好。
ReaderLayout resolveReaderLayout({
  required ReaderLayout global,
  required int pageCount,
  ReaderLayout? docOverride,
  int threshold = kContinuousPageThreshold,
}) {
  if (docOverride != null) return docOverride;
  if (pageCount >= threshold && global == ReaderLayout.scroll) {
    return ReaderLayout.pager;
  }
  return global;
}
