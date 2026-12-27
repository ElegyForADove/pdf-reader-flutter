// 译文页区域
//
// 译文模式下替代 PDF 引擎视图：自己渲染译文页位图，并提供翻页控件。

import 'package:flutter/material.dart';

import '../../core/translate/page_renderer.dart';
import '../../core/translate/page_translation_service.dart';
import 'translated_page_view.dart';

/// 译文页显示区（含左右翻页）
class TranslatedPageArea extends StatefulWidget {
  const TranslatedPageArea({
    super.key,
    required this.pageIndex,
    required this.pageCount,
    required this.result,
    required this.onPageChanged,
  });

  final int pageIndex;
  final int pageCount;
  final PageTranslationResult result;
  final ValueChanged<int> onPageChanged;

  @override
  State<TranslatedPageArea> createState() => _TranslatedPageAreaState();
}

class _TranslatedPageAreaState extends State<TranslatedPageArea> {
  /// 渲染用的目标宽度（按屏幕宽度 × 像素比，控制在合理范围）
  double _targetWidth = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final result = widget.result;

    return LayoutBuilder(
      builder: (context, constraints) {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        // 页面渲染分辨率：宽度按屏幕宽度的 2 倍左右，兼顾清晰度与内存
        final targetPx = (constraints.maxWidth * dpr * 1.6).clamp(600.0, 1600.0);
        _targetWidth = targetPx;

        final pageRatio = result.pageHeight > 0
            ? result.pageHeight / result.pageWidth
            : 1.414;
        final imageHeight = (targetPx * pageRatio).round();

        return FutureBuilder<RenderedPageBitmap>(
          future: PageTranslationService.instance.renderPageBitmap(
            widget.pageIndex,
            targetPx.round(),
            imageHeight,
          ),
          builder: (context, snapshot) {
            final bmp = snapshot.data;
            if (bmp == null) {
              return Center(
                child: snapshot.hasError
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text('页面渲染失败：${snapshot.error}',
                            style: theme.textTheme.bodySmall),
                      )
                    : const CircularProgressIndicator(),
              );
            }
            return Stack(
              children: [
                Positioned.fill(
                  child: SingleChildScrollView(
                    child: Center(
                      child: TranslatedPageView(
                        bitmap: bmp,
                        page: result.toTranslatedPage(),
                        scale: 1.0,
                      ),
                    ),
                  ),
                ),
                // 翻页控件
                if (widget.pageCount > 1)
                  Positioned(
                    left: 8,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: _PageArrow(
                        icon: Icons.chevron_left_rounded,
                        enabled: widget.pageIndex > 0,
                        onTap: () => widget.onPageChanged(widget.pageIndex - 1),
                      ),
                    ),
                  ),
                if (widget.pageCount > 1)
                  Positioned(
                    right: 8,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: _PageArrow(
                        icon: Icons.chevron_right_rounded,
                        enabled: widget.pageIndex < widget.pageCount - 1,
                        onTap: () => widget.onPageChanged(widget.pageIndex + 1),
                      ),
                    ),
                  ),
                // 页码
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: Material(
                    color: scheme.surfaceContainerHighest.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      child: Text(
                        '${widget.pageIndex + 1} / ${widget.pageCount}',
                        style: theme.textTheme.labelMedium,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _PageArrow extends StatelessWidget {
  const _PageArrow({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.85),
      shape: const CircleBorder(),
      child: IconButton(
        onPressed: enabled ? onTap : null,
        icon: Icon(icon),
        tooltip: enabled ? null : '没有更多页',
      ),
    );
  }
}
