// Syncfusion PDF Viewer 封装
//
// 把第三方引擎的 API 收敛到一个门面里，
// 上层（阅读器界面）不直接依赖 syncfusion 的类型。
//
// 引擎：PDFium（与 Chromium 同款引擎）
// 文字层完整 → 搜索、选择复制、高亮批注都能做
//
// API 依据 syncfusion_flutter_pdfviewer 36.1.30 源码核实：
//   PdfViewerController
//     · jumpToPage(int) / previousPage() / nextPage()
//     · searchText (String 字段) → 触发 PdfTextSearchResult
//     · getSelectedTextLines() → List<PdfTextLine>
//     · addAnnotation / getAnnotations / removeAnnotation / removeAllAnnotations
//     · clearSelection()
//   PdfTextSearchResult
//     · addListener / nextInstance() / previousInstance() / clear()
//     · hasResult / isSearchCompleted / currentInstanceIndex / totalInstanceCount
//   批注类型
//     · HighlightAnnotation / UnderlineAnnotation / StrikethroughAnnotation
//       / SquigglyAnnotation — 构造参数 {required List<PdfTextLine> textBoundsCollection}

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import '../../core/data/models.dart';

/// 引擎门面
class PdfEngine {
  PdfEngine();

  final PdfViewerController _controller = PdfViewerController();
  final PdfDocumentViewerController _docController =
      PdfDocumentViewerController();

  PdfViewerController get controller => _controller;
  PdfDocumentViewerController get documentController => _docController;

  /// 引擎原生搜索结果对象
  PdfTextSearchResult? _searchResult;

  bool _loaded = false;
  int _pageCount = 0;
  final Completer<int> _ready = Completer<int>();

  bool get isLoaded => _loaded;
  int get pageCount => _pageCount;

  /// 文档就绪（拿到页数）
  Future<int> get ready => _ready.future;

  /// 当前页（0-based）
  int get currentPage => (_controller.pageNumber ?? 1) - 1;

  /// 加载文档
  void load(Uint8List bytes) {
    _docController.openDocument(bytes);
  }

  /// 由 Syncfusion 的 onDocumentLoaded 回调调用，记录页数
  void notifyDocumentLoaded(int pageCount) {
    _pageCount = pageCount;
    _loaded = true;
    if (!_ready.isCompleted) _ready.complete(pageCount);
  }

  /// 跳到指定页（0-based）
  Future<void> goToPage(int pageIndex) async {
    if (!_loaded) return;
    await _controller.jumpToPage(pageIndex + 1); // Syncfusion 页码从 1 开始
  }

  // ---------------- 搜索 ----------------

  /// 开始搜索
  ///
  /// 引擎是「设置字段 + 监听结果」的模式，不是回调。
  void search(String text) {
    if (_controller.searchText == text) return;
    _controller.searchText = text;
  }

  /// 绑定搜索结果监听（返回命中总数的变化流）
  ///
  /// [onUpdate] 收到 (当前序号, 总数, 是否完成)
  void bindSearchResult(
    void Function(int current, int total, bool completed) onUpdate,
  ) {
    final result = _controller.searchResult;
    _searchResult = result;
    result.addListener(() {
      onUpdate(
        result.currentInstanceIndex,
        result.totalInstanceCount,
        result.isSearchCompleted,
      );
    });
  }

  /// 下一个命中
  void nextHit() => _searchResult?.nextInstance();

  /// 上一个命中
  void previousHit() => _searchResult?.previousInstance();

  /// 清除搜索
  void clearSearch() {
    _controller.searchText = '';
    _searchResult?.clear();
  }

  // ---------------- 文本选择 ----------------

  /// 取当前选中的文本行
  List<PdfTextLine> get selectedLines => _controller.getSelectedTextLines();

  /// 取当前选中的文字
  String get selectedText =>
      selectedLines.map((l) => l.text).join('\n');

  /// 清除选择
  void clearSelection() => _controller.clearSelection();

  /// 复制到剪贴板
  Future<void> copySelection() async {
    final text = selectedText;
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
  }

  // ---------------- 批注 ----------------

  /// 给当前选中的文字加高亮
  ///
  /// 用引擎原生的 [HighlightAnnotation] —— 直接写进 PDF 文档对象，
  /// 渲染时由引擎绘制，比自己用矩形叠加可靠得多。
  bool addHighlightOnSelection(Color color) {
    final lines = selectedLines;
    if (lines.isEmpty) return false;
    final ann = HighlightAnnotation(textBoundsCollection: lines);
    ann.color = PdfColor.fromArgb(color.alpha, color.red, color.green, color.blue);
    ann.opacity = 0.4;
    _controller.addAnnotation(ann);
    return true;
  }

  /// 给当前选中的文字加下划线
  bool addUnderlineOnSelection(Color color) {
    final lines = selectedLines;
    if (lines.isEmpty) return false;
    final ann = UnderlineAnnotation(textBoundsCollection: lines);
    ann.color = PdfColor.fromArgb(255, color.red, color.green, color.blue);
    _controller.addAnnotation(ann);
    return true;
  }

  /// 当前文档的所有批注
  List<Annotation> get annotations => _controller.getAnnotations();

  /// 移除全部批注
  void removeAllAnnotations() => _controller.removeAllAnnotations();

  void dispose() {
    _controller.dispose();
    _docController.dispose();
  }
}

/// 把引擎的文本行转成我们自己的 SearchHit
SearchHit toSearchHit(PdfTextLine line, int index) => SearchHit(
      pageIndex: line.pageNumber,
      charStart: index,
      charEnd: index + line.text.length,
      snippet: line.text,
    );
