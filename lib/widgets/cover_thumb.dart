// 文档封面缩略图
//
// 用确定性渐变（按标题哈希）代替真实首页缩略图 —— 零成本、零原生依赖。
// 渐变色板：蓝/绿/青/橙四色，不含紫色（紫只作小面积点缀）。

import 'package:flutter/material.dart';

import '../core/data/models.dart';
import '../core/theme/m3_tokens.dart';

class CoverThumb extends StatelessWidget {
  const CoverThumb({super.key, required this.doc, this.width = 46, this.height = 62});

  final PdfDoc doc;
  final double width;
  final double height;

  static const _gradients = <List<Color>>[
    [Color(0xFF6E8BFF), Color(0xFF4C6FFF), Color(0xFF3A4FE0)],
    [Color(0xFF86E06E), Color(0xFF4FBF4F), Color(0xFF3A9E3C)],
    [Color(0xFF5ED0C0), Color(0xFF2FAF9C), Color(0xFF1E8A7A)],
    [Color(0xFFFFB877), Color(0xFFF58A3C), Color(0xFFDD6F24)],
  ];

  int _paletteIndex() {
    var h = 0;
    for (final c in doc.title.codeUnits) {
      h = (h * 31 + c) & 0x7FFFFFFF;
    }
    return h % _gradients.length;
  }

  @override
  Widget build(BuildContext context) {
    final g = _gradients[_paletteIndex()];
    final scheme = Theme.of(context).colorScheme;

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(M3Shape.small),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: g,
        ),
        border: Border.all(color: scheme.outlineVariant, width: 1),
      ),
      child: Stack(
        children: [
          // 书脊高光
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withValues(alpha: 0.22),
                    Colors.black.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          // 文字线
          Positioned(
            left: 12,
            right: 8,
            top: 11,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final w in const [1.0, 0.7, 0.85, 0.55])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Container(
                      height: 2.5,
                      width: (width - 20) * w,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // 页码角标
          if (doc.pageCount > 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                height: 16,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.32),
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(M3Shape.small - 1),
                    bottomRight: Radius.circular(M3Shape.small - 1),
                  ),
                ),
                child: Text(
                  '${doc.lastPage + 1}/${doc.pageCount}',
                  style: const TextStyle(
                    fontSize: 8,
                    color: Colors.white,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
