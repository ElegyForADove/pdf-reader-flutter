// 页面位图渲染
//
// 复用 Syncfusion 自带的 PDFium 原生渲染能力：走平台接口
// syncfusion_pdfviewer_platform_interface 的 PdfViewerPlatform.instance，
// 自己管理一份文档句柄（临时文件 + documentID），用 getPage 拿到页面位图。
//
// 返回的是 RGBA8888 原始像素（PDFium FPDFBitmap 的内存格式），不是 PNG。

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Size;
import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf_lib;
import 'package:syncfusion_pdfviewer_platform_interface/pdfviewer_platform_interface.dart';

/// 一页渲染出来的结果
class RenderedPageBitmap {
  const RenderedPageBitmap({
    required this.pixels,
    required this.width,
    required this.height,
  });

  /// RGBA8888 像素
  final Uint8List pixels;
  final int width;
  final int height;

  /// 转成 Flutter 图片
  Future<ui.Image> toImage() {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      width,
      height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }
}

/// 管理一份用于渲染的文档（独立于阅读器引擎的那一份）
class PageRenderer {
  PageRenderer._(this._documentId, this._tempFile);

  final String _documentId;
  File? _tempFile;
  bool _closed = false;

  /// 打开一份 PDF 用于位图渲染
  static Future<PageRenderer> open(Uint8List bytes) async {
    final id =
        'pdf_reader_render_${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}';
    final dir = await Directory.systemTemp.createTemp('pdf_render_');
    final file = File('${dir.path}/$id.pdf');
    await file.writeAsBytes(bytes, flush: true);
    final count = await PdfViewerPlatform.instance.loadPdfFromFile(file.path, id);
    if (count == null || count.toString() == '0' || count.toString().isEmpty) {
      await dir.delete(recursive: true);
      throw StateError('无法为渲染打开 PDF（页数异常：$count）');
    }
    return PageRenderer._(id, file);
  }

  /// 渲染某一页（pageIndex 从 0 开始）
  Future<RenderedPageBitmap> renderPage(
    int pageIndex,
    int width,
    int height,
  ) async {
    final bytes = await PdfViewerPlatform.instance.getPage(
      pageIndex + 1, // 原生接口从 1 开始
      width,
      height,
      _documentId,
    );
    if (bytes == null || bytes.isEmpty) {
      throw StateError('页面渲染失败（第 ${pageIndex + 1} 页）');
    }
    return RenderedPageBitmap(
      pixels: bytes,
      width: width,
      height: height,
    );
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      await PdfViewerPlatform.instance.closeDocument(_documentId);
    } catch (_) {}
    try {
      final f = _tempFile;
      _tempFile = null;
      if (f != null) {
        final dir = f.parent;
        await f.delete();
        if (dir.existsSync()) await dir.delete(recursive: true);
      }
    } catch (_) {}
  }
}

/// 读取一页的文字块（含坐标）
///
/// 用 syncfusion_flutter_pdf 的 PdfTextExtractor 提取 TextLine，
/// 每行的 bounds 是相对页面左上角（cropBox）的矩形，单位与页面尺寸一致。
/// 返回的数据都是可跨 isolate 传递的基础类型。
Future<({List<List<Object>> lines, double pageWidth, double pageHeight})>
    extractPageLines(Uint8List bytes, int pageIndex) async {
  final doc = pdf_lib.PdfDocument(inputBytes: bytes);
  try {
    if (pageIndex < 0 || pageIndex >= doc.pages.count) {
      return (lines: const [], pageWidth: 0, pageHeight: 0);
    }
    final page = doc.pages[pageIndex];
    final pageSize = page.size;
    // 旋转 90/270 时宽高互换（与引擎 _calculateSize 的处理保持一致）
    final bool swapped = page.rotation == pdf_lib.PdfPageRotateAngle.rotateAngle90 ||
        page.rotation == pdf_lib.PdfPageRotateAngle.rotateAngle270;
    final double pageWidth = swapped ? pageSize.height : pageSize.width;
    final double pageHeight = swapped ? pageSize.width : pageSize.height;

    final extractor = pdf_lib.PdfTextExtractor(doc);
    final textLines = extractor.extractTextLines(
      startPageIndex: pageIndex,
      endPageIndex: pageIndex,
    );

    final out = <List<Object>>[];
    for (final l in textLines) {
      final text = l.text.trim();
      if (text.isEmpty) continue;
      final b = l.bounds;
      out.add(PageTextLine(
        text: text,
        left: b.left,
        top: b.top,
        width: b.width,
        height: b.height,
        fontSize: l.fontSize > 0 ? l.fontSize : (b.height * 0.8),
      ).toTransferable());
    }
    return (lines: out, pageWidth: pageWidth, pageHeight: pageHeight);
  } finally {
    doc.dispose();
  }
}

/// 从 PDF 里读出每页文字（供后台 isolate 使用）
class PageTextLine {
  const PageTextLine({
    required this.text,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.fontSize,
  });

  final String text;
  final double left;
  final double top;
  final double width;
  final double height;
  final double fontSize;

  /// 转成可跨 isolate 传递的纯数据
  List<Object> toTransferable() =>
      [text, left, top, width, height, fontSize];

  /// 从可传输数据还原
  static PageTextLine fromTransferable(List<Object> d) => PageTextLine(
        text: d[0] as String,
        left: (d[1] as num).toDouble(),
        top: (d[2] as num).toDouble(),
        width: (d[3] as num).toDouble(),
        height: (d[4] as num).toDouble(),
        fontSize: (d[5] as num).toDouble(),
      );
}
