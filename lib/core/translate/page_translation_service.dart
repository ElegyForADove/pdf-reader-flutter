// 页面翻译服务
//
// 流程（一页一页做）：
//   1. 从 PDF 提取该页文字行 + 每行坐标；
//   2. 把行按视觉段落分组（保证译文语句通顺）；
//   3. 逐段翻译（走原生通道）；
//   4. 把段落译文按行回填到各行；
//   5. 渲染页面位图，抹掉原文矩形，再按原坐标画上译文。
//
// 结果是一张「译文页」图片：图片、表格线、页眉页脚都保持原样，只有文字变成译文。


import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../translate/translate_service.dart';
import 'page_renderer.dart';
import 'page_text_layout.dart';
import 'translated_page.dart';

/// 一页的翻译产物
class PageTranslationResult {
  const PageTranslationResult({
    required this.pageIndex,
    required this.lines,
    required this.translatedLines,
    required this.pageWidth,
    required this.pageHeight,
    required this.providerLabel,
  });

  final int pageIndex;
  final List<TextLineBox> lines;
  final List<String> translatedLines;
  final double pageWidth;
  final double pageHeight;
  final String providerLabel;

  TranslatedPage toTranslatedPage() => TranslatedPage(
        lines: lines,
        translatedLines: translatedLines,
        pageWidth: pageWidth,
        pageHeight: pageHeight,
      );
}

/// 页面翻译服务：负责缓存与调度
class PageTranslationService {
  PageTranslationService._();

  static final PageTranslationService instance = PageTranslationService._();

  /// 已翻译页面的缓存（页索引 → 结果）
  final Map<int, PageTranslationResult> _pageCache = {};

  /// 正在进行的翻译（避免同一页重复请求）
  final Map<int, Future<PageTranslationResult>> _inFlight = {};

  /// 页面位图缓存（页索引 → 位图）
  final Map<int, RenderedPageBitmap> _bitmapCache = {};

  PageRenderer? _renderer;
  Uint8List? _rendererBytes;

  /// 切换文档时清空缓存
  void reset(Uint8List? bytes) {
    _pageCache.clear();
    _inFlight.clear();
    _bitmapCache.clear();
    _renderer?.close();
    _renderer = null;
    _rendererBytes = null;
    if (bytes != null) _rendererBytes = bytes;
  }

  bool hasCached(int pageIndex) => _pageCache.containsKey(pageIndex);

  PageTranslationResult? cached(int pageIndex) => _pageCache[pageIndex];

  /// 翻译一页（带缓存）
  Future<PageTranslationResult> translatePage(
    int pageIndex,
    TranslationConfig config, {
    bool force = false,
  }) {
    if (!force) {
      final hit = _pageCache[pageIndex];
      if (hit != null) return Future.value(hit);
      final running = _inFlight[pageIndex];
      if (running != null) return running;
    }

    final fut = _doTranslatePage(pageIndex, config);
    _inFlight[pageIndex] = fut;
    return fut.whenComplete(() {
      if (identical(_inFlight[pageIndex], fut)) _inFlight.remove(pageIndex);
    });
  }

  Future<PageTranslationResult> _doTranslatePage(
    int pageIndex,
    TranslationConfig config,
  ) async {
    final bytes = _rendererBytes;
    if (bytes == null) {
      throw const TranslationFailure('文档尚未加载');
    }

    // 1. 提取文字行（后台 isolate，避免卡界面）
    final extracted = await compute(
      _extractLinesEntry,
      (bytes, pageIndex),
    );
    final lines = extracted.lines
        .map((d) => PageTextLine.fromTransferable(d))
        .map((l) => TextLineBox(
              text: l.text,
              left: l.left,
              top: l.top,
              width: l.width,
              height: l.height,
              fontSize: l.fontSize,
            ))
        .toList();

    if (lines.isEmpty) {
      final empty = PageTranslationResult(
        pageIndex: pageIndex,
        lines: const [],
        translatedLines: const [],
        pageWidth: extracted.pageWidth,
        pageHeight: extracted.pageHeight,
        providerLabel: '本页没有文字',
      );
      _pageCache[pageIndex] = empty;
      return empty;
    }

    // 2. 分段
    final paragraphs = groupIntoParagraphs(lines);

    // 3. 逐段翻译，再按行回填
    final translatedPerLine = List<String>.filled(lines.length, '');
    var providerLabel = '';
    for (final para in paragraphs) {
      if (para.text.trim().isEmpty) continue;
      final outcome = await TranslationService.instance.translate(
        para.text,
        config,
      );
      providerLabel = outcome.providerLabel;
      final reflowed = reflowTranslationToLines(outcome.translatedText, para.lines);
      for (var li = 0; li < para.lines.length; li++) {
        final idx = _indexOfLine(lines, para.lines[li]);
        if (idx >= 0 && li < reflowed.length) {
          translatedPerLine[idx] = reflowed[li];
        }
      }
    }

    final result = PageTranslationResult(
      pageIndex: pageIndex,
      lines: lines,
      translatedLines: translatedPerLine,
      pageWidth: extracted.pageWidth,
      pageHeight: extracted.pageHeight,
      providerLabel: providerLabel,
    );
    _pageCache[pageIndex] = result;
    return result;
  }

  int _indexOfLine(List<TextLineBox> all, TextLineBox target) {
    for (var i = 0; i < all.length; i++) {
      if (identical(all[i], target)) return i;
      if (all[i].left == target.left &&
          all[i].top == target.top &&
          all[i].text == target.text) {
        return i;
      }
    }
    return -1;
  }

  /// 渲染页面位图（带缓存）
  Future<RenderedPageBitmap> renderPageBitmap(
    int pageIndex,
    int width,
    int height,
  ) async {
    final hit = _bitmapCache[pageIndex];
    if (hit != null && hit.width == width && hit.height == height) return hit;

    final bytes = _rendererBytes;
    if (bytes == null) throw const TranslationFailure('文档尚未加载');
    _renderer ??= await PageRenderer.open(bytes);
    final bmp = await _renderer!.renderPage(pageIndex, width, height);
    _bitmapCache[pageIndex] = bmp;
    return bmp;
  }

  Future<void> dispose() async {
    await _renderer?.close();
    _renderer = null;
    _pageCache.clear();
    _bitmapCache.clear();
    _inFlight.clear();
  }
}

/// isolate 入口：提取一页文字
Future<({List<List<Object>> lines, double pageWidth, double pageHeight})>
    _extractLinesEntry((Uint8List, int) args) {
  return extractPageLines(args.$1, args.$2);
}
