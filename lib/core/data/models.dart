// 数据模型
//
// 见 pdf-reader-design/05-数据模型.md

import 'dart:convert';

/// 阅读模式
enum ReaderLayout {
  /// 连续滚动
  scroll,

  /// 单页翻页
  pager,

  /// 双页（平板/横屏）
  dual;

  String get label => switch (this) {
        ReaderLayout.scroll => '连续',
        ReaderLayout.pager => '单页',
        ReaderLayout.dual => '双页',
      };
}

/// 界面主题
enum AppThemeMode {
  system,
  light,
  dark,
  sepia,
  black;

  String get label => switch (this) {
        AppThemeMode.system => '跟随系统',
        AppThemeMode.light => '浅色',
        AppThemeMode.dark => '深色',
        AppThemeMode.sepia => '护眼',
        AppThemeMode.black => '纯黑',
      };
}

/// 一个已导入的 PDF 文档
class PdfDoc {
  const PdfDoc({
    required this.id,
    required this.uri,
    required this.title,
    required this.pageCount,
    required this.fileSize,
    required this.addedAt,
    this.lastOpenedAt,
    this.lastPage = 0,
    this.lastOffset = 0,
    this.lastZoom,
    this.isFavorite = false,
  });

  final String id;
  final String uri;
  final String title;
  final int pageCount;
  final int fileSize;
  final DateTime addedAt;
  final DateTime? lastOpenedAt;

  /// 上次阅读到的页（0-based）
  final int lastPage;

  /// 页内偏移（滚动模式用）
  final double lastOffset;

  /// 上次缩放倍率；null = 适应宽度
  final double? lastZoom;

  final bool isFavorite;

  /// 阅读进度 0.0 ~ 1.0
  double get progress =>
      pageCount <= 0 ? 0 : (lastPage + 1) / pageCount;

  bool get isRead => lastPage > 0;

  PdfDoc copyWith({
    String? title,
    int? pageCount,
    int? fileSize,
    DateTime? lastOpenedAt,
    int? lastPage,
    double? lastOffset,
    double? lastZoom,
    bool? isFavorite,
  }) {
    return PdfDoc(
      id: id,
      uri: uri,
      title: title ?? this.title,
      pageCount: pageCount ?? this.pageCount,
      fileSize: fileSize ?? this.fileSize,
      addedAt: addedAt,
      lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
      lastPage: lastPage ?? this.lastPage,
      lastOffset: lastOffset ?? this.lastOffset,
      lastZoom: lastZoom ?? this.lastZoom,
      isFavorite: isFavorite ?? this.isFavorite,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'uri': uri,
        'title': title,
        'pageCount': pageCount,
        'fileSize': fileSize,
        'addedAt': addedAt.toIso8601String(),
        'lastOpenedAt': lastOpenedAt?.toIso8601String(),
        'lastPage': lastPage,
        'lastOffset': lastOffset,
        'lastZoom': lastZoom,
        'isFavorite': isFavorite,
      };

  factory PdfDoc.fromJson(Map<String, dynamic> j) => PdfDoc(
        id: j['id'] as String,
        uri: j['uri'] as String,
        title: j['title'] as String,
        pageCount: j['pageCount'] as int? ?? 0,
        fileSize: j['fileSize'] as int? ?? 0,
        addedAt:
            DateTime.tryParse(j['addedAt'] as String? ?? '') ?? DateTime.now(),
        lastOpenedAt:
            DateTime.tryParse(j['lastOpenedAt'] as String? ?? ''),
        lastPage: j['lastPage'] as int? ?? 0,
        lastOffset: (j['lastOffset'] as num?)?.toDouble() ?? 0,
        lastZoom: (j['lastZoom'] as num?)?.toDouble(),
        isFavorite: j['isFavorite'] as bool? ?? false,
      );
}

/// 批注类型
enum AnnotationType {
  highlight,
  underline,
  strikeout,
  note,
  ink,
  square,
  circle;

  String get label => switch (this) {
        AnnotationType.highlight => '高亮',
        AnnotationType.underline => '下划线',
        AnnotationType.strikeout => '删除线',
        AnnotationType.note => '便签',
        AnnotationType.ink => '手绘',
        AnnotationType.square => '矩形',
        AnnotationType.circle => '圆形',
      };
}

/// 一个批注
class Annotation {
  const Annotation({
    required this.id,
    required this.docId,
    required this.pageIndex,
    required this.type,
    this.charStart,
    this.charEnd,
    this.quadPoints,
    this.rect,
    this.content,
    this.color,
    this.strokeWidth,
    this.inkPoints,
    required this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String docId;

  /// 0-based 页码
  final int pageIndex;
  final AnnotationType type;

  /// 文本类批注的字符范围
  final int? charStart;
  final int? charEnd;

  /// 页面坐标系下的四边形（8 个数：4 个点 × x,y）
  final List<double>? quadPoints;

  /// 非文本类批注的矩形
  final Rect4? rect;

  /// 便签正文
  final String? content;

  /// ARGB 颜色
  final int? color;

  final double? strokeWidth;

  /// 墨迹点集（每点 x,y）
  final List<double>? inkPoints;

  final DateTime createdAt;
  final DateTime? updatedAt;

  Annotation copyWith({
    AnnotationType? type,
    int? charStart,
    int? charEnd,
    List<double>? quadPoints,
    Rect4? rect,
    String? content,
    int? color,
    double? strokeWidth,
    List<double>? inkPoints,
    DateTime? updatedAt,
  }) {
    return Annotation(
      id: id,
      docId: docId,
      pageIndex: pageIndex,
      type: type ?? this.type,
      charStart: charStart ?? this.charStart,
      charEnd: charEnd ?? this.charEnd,
      quadPoints: quadPoints ?? this.quadPoints,
      rect: rect ?? this.rect,
      content: content ?? this.content,
      color: color ?? this.color,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      inkPoints: inkPoints ?? this.inkPoints,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'docId': docId,
        'pageIndex': pageIndex,
        'type': type.name,
        'charStart': charStart,
        'charEnd': charEnd,
        'quadPoints': quadPoints,
        'rect': rect?.toJson(),
        'content': content,
        'color': color,
        'strokeWidth': strokeWidth,
        'inkPoints': inkPoints,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt?.toIso8601String(),
      };

  factory Annotation.fromJson(Map<String, dynamic> j) => Annotation(
        id: j['id'] as String,
        docId: j['docId'] as String,
        pageIndex: j['pageIndex'] as int,
        type: AnnotationType.values.firstWhere(
          (t) => t.name == j['type'],
          orElse: () => AnnotationType.highlight,
        ),
        charStart: j['charStart'] as int?,
        charEnd: j['charEnd'] as int?,
        quadPoints: (j['quadPoints'] as List?)?.cast<num>().map((e) => e.toDouble()).toList(),
        rect: j['rect'] == null ? null : Rect4.fromJson(j['rect'] as Map<String, dynamic>),
        content: j['content'] as String?,
        color: j['color'] as int?,
        strokeWidth: (j['strokeWidth'] as num?)?.toDouble(),
        inkPoints: (j['inkPoints'] as List?)?.cast<num>().map((e) => e.toDouble()).toList(),
        createdAt:
            DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
        updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? ''),
      );
}

/// 轻量矩形（避免依赖 dart:ui 之外的东西，方便序列化）
class Rect4 {
  const Rect4(this.left, this.top, this.right, this.bottom);

  final double left, top, right, bottom;

  double get width => right - left;
  double get height => bottom - top;

  Map<String, dynamic> toJson() =>
      {'left': left, 'top': top, 'right': right, 'bottom': bottom};

  factory Rect4.fromJson(Map<String, dynamic> j) => Rect4(
        (j['left'] as num).toDouble(),
        (j['top'] as num).toDouble(),
        (j['right'] as num).toDouble(),
        (j['bottom'] as num).toDouble(),
      );
}

/// 搜索命中
class SearchHit {
  const SearchHit({
    required this.pageIndex,
    required this.charStart,
    required this.charEnd,
    this.snippet = '',
  });

  final int pageIndex;
  final int charStart;
  final int charEnd;
  final String snippet;
}

/// JSON 编解码辅助
String encodeJson(Object o) => const JsonEncoder().convert(o);

Map<String, dynamic> decodeJsonMap(String s) =>
    jsonDecode(s) as Map<String, dynamic>;
