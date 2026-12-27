// 页面文字布局模型
//
// 目标：把 PDF 一页的文字按「行 + 坐标」提取出来，做成「译文页」所需的数据。
// 坐标系说明（依据 syncfusion_flutter_pdf 36.1.30 源码核实）：
//   · PdfTextExtractor 的 TextLine.bounds / TextWord.bounds 是相对 cropBox 左上角的
//     矩形（_calculateBounds 用 cropBox.left/top 做过偏移，y 轴向下）。
//   · PdfPage.size 是页面尺寸（pt，1/72 英寸）；旋转 90/270 时宽高互换。
//   · 引擎渲染页面时用 FPDF_RenderPageBitmap 整页拉伸到 width×height，
//     所以 pt → 像素是线性映射：px = pt / pageWidth * imageWidth。

import 'dart:math' as math;

/// 一行文字及其在页面上的位置
class TextLineBox {
  const TextLineBox({
    required this.text,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.fontSize,
  });

  /// 该行的文字
  final String text;

  /// 相对页面左上角的位置（单位：pt，与页面尺寸同一坐标系）
  final double left;
  final double top;
  final double width;
  final double height;

  /// 字号（pt）
  final double fontSize;

  double get right => left + width;
  double get bottom => top + height;

  TextLineBox copyWith({
    String? text,
    double? left,
    double? top,
    double? width,
    double? height,
    double? fontSize,
  }) {
    return TextLineBox(
      text: text ?? this.text,
      left: left ?? this.left,
      top: top ?? this.top,
      width: width ?? this.width,
      height: height ?? this.height,
      fontSize: fontSize ?? this.fontSize,
    );
  }
}

/// 一个段落：若干连续的行，用于整段翻译
class ParagraphBox {
  const ParagraphBox({
    required this.lines,
    required this.text,
  });

  final List<TextLineBox> lines;

  /// 整段原文
  final String text;

  double get left => lines.map((l) => l.left).reduce(math.min);
  double get top => lines.map((l) => l.top).reduce(math.min);
  double get right => lines.map((l) => l.right).reduce(math.max);
  double get bottom => lines.map((l) => l.bottom).reduce(math.max);
}

/// 把页面上的行按「视觉上的段落」分组。
///
/// 判定规则（纯几何，无语义）：
///   · 同一行的碎片（左右距离很近、垂直有重叠）先合并成一条逻辑行；
///   · 相邻两行垂直间距 > 行高 * 1.6 视为分段（空行/标题间隔）；
///   · 行首缩进明显（left 比上一行右移超过 1.2 倍字号）也视为新段。
List<ParagraphBox> groupIntoParagraphs(List<TextLineBox> lines) {
  if (lines.isEmpty) return const [];

  final sorted = [...lines]..sort((a, b) {
      final dy = a.top.compareTo(b.top);
      if (dy != 0) return dy;
      return a.left.compareTo(b.left);
    });

  final merged = _mergeSameRowFragments(sorted);
  final paragraphs = <List<TextLineBox>>[];
  var current = <TextLineBox>[];

  for (final line in merged) {
    if (current.isEmpty) {
      current.add(line);
      continue;
    }
    final prev = current.last;
    final gap = line.top - prev.bottom;
    final lineHeight = math.max(prev.height, line.height);
    final isBigGap = gap > lineHeight * 0.6;
    final isIndented = line.left - prev.left > math.max(prev.fontSize, 1) * 1.2;
    if (isBigGap || isIndented) {
      paragraphs.add(current);
      current = [line];
    } else {
      current.add(line);
    }
  }
  if (current.isNotEmpty) paragraphs.add(current);

  return paragraphs.map((group) {
    final text = group.map((l) => l.text.trim()).where((t) => t.isNotEmpty).join(' ');
    return ParagraphBox(lines: group, text: text);
  }).toList();
}

/// 合并同一视觉行内的碎片（PDF 里一行常被拆成多个 TextLine）。
List<TextLineBox> _mergeSameRowFragments(List<TextLineBox> lines) {
  final result = <TextLineBox>[];
  for (final line in lines) {
    if (result.isEmpty) {
      result.add(line);
      continue;
    }
    final prev = result.last;
    final sameRow = (line.top - prev.top).abs() < math.max(prev.height, line.height) * 0.6;
    final close = line.left - prev.right < math.max(prev.fontSize, 1) * 0.8;
    if (sameRow && close) {
      final mergedText =
          '${prev.text.trimRight()}${line.text.trimLeft().isEmpty ? '' : ' '}${line.text.trimLeft()}';
      result[result.length - 1] = TextLineBox(
        text: mergedText,
        left: math.min(prev.left, line.left),
        top: math.min(prev.top, line.top),
        width: math.max(prev.right, line.right) - math.min(prev.left, line.left),
        height: math.max(prev.height, line.height),
        fontSize: math.max(prev.fontSize, line.fontSize),
      );
    } else {
      result.add(line);
    }
  }
  return result;
}

/// 把整段译文按行数回填到各行（保持原版式）。
///
/// 做法：把译文按「中文标点/空格/换行」切成可断开的片段，再按各行原文的
/// 字符数比例分配，保证第 i 行拿到与原文第 i 行长度相称的译文。
/// 这样段落整体的语义顺序不变，视觉上仍与原文行一一对应。
List<String> reflowTranslationToLines(
  String translated,
  List<TextLineBox> lines,
) {
  if (lines.isEmpty) return const [];
  final trimmed = translated.trim();
  if (trimmed.isEmpty) return List.filled(lines.length, '');

  // 切成「断点候选」：在标点、空格、换行之后断开
  final pieces = <String>[];
  final buf = StringBuffer();
  for (final rune in trimmed.runes) {
    buf.writeCharCode(rune);
    final ch = String.fromCharCode(rune);
    if ('，。！？；：、,.;!?'.contains(ch) || ch == ' ' || ch == '\n') {
      pieces.add(buf.toString());
      buf.clear();
    }
  }
  if (buf.isNotEmpty) pieces.add(buf.toString());
  final cleanPieces =
      pieces.map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
  if (cleanPieces.isEmpty) return List.filled(lines.length, trimmed);

  // 目标：每行按原文长度比例分到对应的字符量
  final totalOriginal = lines.fold<int>(0, (s, l) => s + l.text.trim().length);
  if (totalOriginal <= 0) {
    return List.filled(lines.length, trimmed);
  }

  final result = <String>[];
  var pieceIndex = 0;
  var pieceOffset = 0;

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final lineLen = line.text.trim().length;
    // 最后一行把剩下的都吃掉
    final bool isLast = i == lines.length - 1;
    final int quota = isLast
        ? trimmed.length + 1
        : math.max(1, (trimmed.length * lineLen / totalOriginal).round());
    final sb = StringBuffer();
    var used = 0;
    while (used < quota && pieceIndex < cleanPieces.length) {
      final piece = cleanPieces[pieceIndex];
      final remainingInPiece = piece.length - pieceOffset;
      if (remainingInPiece <= 0) {
        pieceIndex++;
        pieceOffset = 0;
        continue;
      }
      final take = math.min(remainingInPiece, quota - used);
      sb.write(piece.substring(pieceOffset, pieceOffset + take));
      used += take;
      pieceOffset += take;
      if (pieceOffset >= piece.length) {
        pieceIndex++;
        pieceOffset = 0;
      }
    }
    result.add(sb.toString().trim());
  }
  return result;
}
