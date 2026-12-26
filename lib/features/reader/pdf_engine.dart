// Syncfusion PDF Viewer 封装
//
// API 依据 syncfusion_flutter_pdfviewer 36.1.30 官方源码核实：
//   · SfPdfViewer（widget 名）
//   · PdfViewerController.searchText(String) → PdfTextSearchResult（方法，非字段）
//   · PdfViewerController.jumpToPage(int)（页码从 1 开始）
//   · PdfViewerController.pageNumber / zoomLevel
//   · SfPdfViewerState.getSelectedTextLines() → List<PdfTextLine>
//   · PdfViewerController.addAnnotation / getAnnotations / removeAllAnnotations
//   · HighlightAnnotation(textBoundsCollection: lines)
//   · PdfScrollDirection / PdfPageLayoutMode（枚举）
//
// 注意：Syncfusion 也导出 Annotation 类，与本项目的 models.Annotation 同名，
// 因此用前缀别名导入。

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart' as sf;

import '../../core/data/models.dart';

/// 引擎门面
class PdfEngine {
  PdfEngine();

  final sf.PdfViewerController _controller = sf.PdfViewerController();
  final GlobalKey<sf.SfPdfViewerState> viewerKey =
      GlobalKey<sf.SfPdfViewerState>();

  sf.PdfViewerController get controller => _controller;
  GlobalKey<sf.SfPdfViewerState> get stateKey => viewerKey;

  /// 引擎原生搜索结果对象
  sf.PdfTextSearchResult? _searchResult;

  bool _loaded = false;
  int _pageCount = 0;
  Uint8List? _bytes;
  final Completer<int> _ready = Completer<int>();

  bool get isLoaded => _loaded;
  int get pageCount => _pageCount;
  Uint8List? get bytes => _bytes;

  /// 文档就绪（拿到页数）
  Future<int> get ready => _ready.future;

  /// 由 _load 读取字节后调用
  void setBytes(Uint8List bytes) {
    _bytes = bytes;
  }

  /// 当前页（0-based）
  int get currentPage => ((_controller.pageNumber ?? 1) - 1).clamp(0, 99999);

  /// 由 onDocumentLoaded 回调调用，记录页数
  void notifyDocumentLoaded(int pageCount) {
    _pageCount = pageCount;
    _loaded = true;
    if (!_ready.isCompleted) _ready.complete(pageCount);
  }

  /// 跳到指定页（0-based）
  Future<void> goToPage(int pageIndex) async {
    if (!_loaded) return;
    await _controller.jumpToPage(pageIndex + 1);
  }

  // ---------------- 搜索 ----------------

  /// 开始搜索（返回 PdfTextSearchResult，通过 addListener 监听进度）
  sf.PdfTextSearchResult search(String text) {
    _searchResult = _controller.searchText(text);
    return _searchResult!;
  }

  /// 下一个命中
  void nextHit() => _searchResult?.nextInstance();

  /// 上一个命中
  void previousHit() => _searchResult?.previousInstance();

  /// 清除搜索
  void clearSearch() {
    _searchResult?.clear();
    _searchResult = null;
  }

  // ---------------- 文本选择 ----------------

  /// 取当前选中的文本行（通过 SfPdfViewerState）
  List<sf.PdfTextLine> get selectedLines {
    final state = viewerKey.currentState;
    if (state == null) return const [];
    return state.getSelectedTextLines();
  }

  /// 取当前选中的文字
  String get selectedText => selectedLines.map((l) => l.text).join('\n');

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
  bool addHighlightOnSelection(Color color) {
    final lines = selectedLines;
    if (lines.isEmpty) return false;
    final ann = sf.HighlightAnnotation(textBoundsCollection: lines);
    ann.color = sf.PdfColor.fromArgb(
      (color.a * 255).round().clamp(0, 255),
      (color.r * 255).round().clamp(0, 255),
      (color.g * 255).round().clamp(0, 255),
      (color.b * 255).round().clamp(0, 255),
    );
    ann.opacity = 0.4;
    _controller.addAnnotation(ann);
    return true;
  }

  /// 当前文档的所有批注（引擎原生）
  List<sf.Annotation> get annotations => _controller.getAnnotations();

  /// 移除全部批注
  void removeAllAnnotations() => _controller.removeAllAnnotations();

  void dispose() {
    _controller.dispose();
  }
}
