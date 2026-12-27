// 译文页渲染
//
// 思路（用户要求：译文直接显示在 PDF 页面上，不给纯文本框）：
//   1. 拿到页面位图（PDFium 渲染的 RGBA8888 原始像素）；
//   2. 把每个文字块所在的矩形区域填成白底（抹掉原文）；
//   3. 在同一位置用原字号把译文画上去（保持原版式与阅读节奏）。
//
// 这样页面上的图片、表格线、页眉页脚都保持原样，只有文字变成译文。

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'page_text_layout.dart';

/// 一页的翻译结果：每行原文对应的译文（行序与原文一致）
class TranslatedPage {
  const TranslatedPage({
    required this.lines,
    required this.translatedLines,
    required this.pageWidth,
    required this.pageHeight,
  });

  final List<TextLineBox> lines;
  final List<String> translatedLines;
  final double pageWidth;
  final double pageHeight;

  bool get isEmpty => translatedLines.every((t) => t.trim().isEmpty);
}

/// 渲染结果：抹掉原文后的页面图 + 译文绘制指令
class TranslatedPageImage {
  const TranslatedPageImage({
    required this.image,
    required this.textSpans,
    required this.pageWidth,
    required this.pageHeight,
  });

  final ui.Image image;

  /// 需要在页面上绘制的译文（坐标为页面图上的像素）
  final List<TextSpanLayout> textSpans;
  final double pageWidth;
  final double pageHeight;
}

/// 一段要画在页面上的译文
class TextSpanLayout {
  const TextSpanLayout({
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
}

/// 把页面位图中的文字区域抹白。
///
/// [pixels] 是 RGBA8888 原始像素（PDFium 的输出格式），
/// [imageWidth]/[imageHeight] 是像素尺寸，
/// [blocks] 是页面坐标（pt）下的文字块，需要按比例映射到像素。
Uint8List maskOutTextBlocks(
  Uint8List pixels,
  int imageWidth,
  int imageHeight,
  double pageWidth,
  double pageHeight,
  List<TextLineBox> blocks,
) {
  if (pageWidth <= 0 || pageHeight <= 0) return pixels;
  final scaleX = imageWidth / pageWidth;
  final scaleY = imageHeight / pageHeight;

  final out = Uint8List.fromList(pixels);
  for (final b in blocks) {
    // 稍微留一点余量，避免原文的边缘残留（降采样/抗锯齿会让字溢出 bounds）
    final padX = b.fontSize * 0.18;
    final padY = b.fontSize * 0.22;
    final x0 = ((b.left - padX) * scaleX).floor();
    final y0 = ((b.top - padY) * scaleY).floor();
    final x1 = ((b.right + padX) * scaleX).ceil();
    final y1 = ((b.bottom + padY) * scaleY).ceil();

    final left = math.max(0, x0);
    final top = math.max(0, y0);
    final right = math.min(imageWidth, x1);
    final bottom = math.min(imageHeight, y1);
    if (right <= left || bottom <= top) continue;

    for (var y = top; y < bottom; y++) {
      var idx = (y * imageWidth + left) * 4;
      for (var x = left; x < right; x++) {
        out[idx] = 255; // R
        out[idx + 1] = 255; // G
        out[idx + 2] = 255; // B
        out[idx + 3] = 255; // A
        idx += 4;
      }
    }
  }
  return out;
}

/// 生成译文绘制指令：把译文按行放到原位置。
///
/// 中文没有空格，按字符宽度估算换行：
/// 原行可容纳的「中文半角宽」字数 = 行宽 / 字号；
/// 译文超出时自动折行，并缩小字号以尽量塞进原来的行高里。
List<TextSpanLayout> buildTranslatedSpans(
  TranslatedPage page,
  double imageWidth,
  double imageHeight,
) {
  final spans = <TextSpanLayout>[];
  if (page.pageWidth <= 0 || page.pageHeight <= 0) return spans;
  final scaleX = imageWidth / page.pageWidth;
  final scaleY = imageHeight / page.pageHeight;

  for (var i = 0; i < page.lines.length; i++) {
    if (i >= page.translatedLines.length) break;
    final text = page.translatedLines[i].trim();
    if (text.isEmpty) continue;
    final line = page.lines[i];

    // 译文行可用的宽度（像素）与原行一致
    final availWidthPx = math.max(1.0, line.width * scaleX);
    final fontSizePx = math.max(6.0, line.fontSize * scaleY);

    // 中文按 1 个字宽 = 字号估算；英文/数字按 0.55 个字宽
    final capacity = _estimateCapacity(text.length, availWidthPx, fontSizePx);
    final lines = _wrapText(text, capacity);

    // 原行高（像素）与需要的高度
    final lineHeightPx = math.max(fontSizePx * 1.25, line.height * scaleY);
    var fontSize = fontSizePx;
    // 如果折行后超出原行高，逐步缩小字号（最多缩到 60%）
    while (lines.length * fontSize * 1.22 > lineHeightPx * 1.6 && fontSize > fontSizePx * 0.6) {
      fontSize *= 0.94;
    }

    var y = line.top * scaleY;
    for (final l in lines) {
      spans.add(TextSpanLayout(
        text: l,
        left: line.left * scaleX,
        top: y,
        width: availWidthPx,
        height: fontSize * 1.22,
        fontSize: fontSize,
      ));
      y += fontSize * 1.22;
    }
  }
  return spans;
}

/// 估算一行能放多少个「字宽单位」
double _estimateCapacity(int charCount, double availWidthPx, double fontSizePx) {
  if (charCount <= 0) return 1;
  // 粗略：假定全角占比高，用 0.95 倍字号作为平均字宽
  final avgWidth = fontSizePx * 0.95;
  final cap = availWidthPx / avgWidth;
  return math.max(1.0, cap);
}

/// 按容量折行（中文按字断，英文按词断）
List<String> _wrapText(String text, double capacity) {
  if (text.length <= capacity) return [text];
  final out = <String>[];
  var current = StringBuffer();
  var currentLen = 0.0;

  for (final rune in text.runes) {
    final ch = String.fromCharCode(rune);
    final w = _charWidth(ch);
    if (currentLen + w > capacity && current.isNotEmpty) {
      out.add(current.toString());
      current = StringBuffer();
      currentLen = 0;
    }
    current.write(ch);
    currentLen += w;
  }
  if (current.isNotEmpty) out.add(current.toString());
  return out;
}

/// 单字符宽度（相对字号）：全角 1.0，半角 0.55
double _charWidth(String ch) {
  final code = ch.codeUnitAt(0);
  // CJK 及全角标点
  if ((code >= 0x1100 && code <= 0x11FF) ||
      (code >= 0x2E80 && code <= 0xA4CF) ||
      (code >= 0xAC00 && code <= 0xD7A3) ||
      (code >= 0xF900 && code <= 0xFAFF) ||
      (code >= 0xFE30 && code <= 0xFE4F) ||
      (code >= 0xFF00 && code <= 0xFF60)) {
    return 1.0;
  }
  if (ch == ' ') return 0.3;
  return 0.55;
}
