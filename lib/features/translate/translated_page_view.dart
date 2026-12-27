// 译文页视图
//
// 把「抹掉原文的页面位图」和「按原坐标绘制的译文层」叠在一起，
// 效果就是：页面上原来的英文被替换成中文，排版位置保持不变。

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme/m3_tokens.dart';
import '../../core/translate/page_renderer.dart';
import '../../core/translate/translated_page.dart';

/// 单页译文视图（自绘，不依赖 PDF 引擎）
class TranslatedPageView extends StatelessWidget {
  const TranslatedPageView({
    super.key,
    required this.bitmap,
    required this.page,
    required this.scale,
  });

  /// 原始页面位图（未抹原文）
  final RenderedPageBitmap bitmap;

  /// 该页的翻译结果
  final TranslatedPage page;

  /// 显示缩放（1.0 = 按页面宽度铺满）
  final double scale;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return FutureBuilder<ui.Image>(
      future: _maskedImage(),
      builder: (context, snapshot) {
        final image = snapshot.data;
        if (image == null) {
          return Center(
            child: snapshot.hasError
                ? _ErrorBox(message: '${snapshot.error}')
                : const CircularProgressIndicator(),
          );
        }
        final spans = buildTranslatedSpans(
          page,
          bitmap.width.toDouble(),
          bitmap.height.toDouble(),
        );

        return Container(
          color: Colors.white,
          child: Stack(
            children: [
              Positioned.fill(
                child: RawImage(
                  image: image,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                ),
              ),
              // 译文层
              Positioned.fill(
                child: CustomPaint(
                  painter: _TranslatedTextPainter(
                    spans: spans,
                    scale: scale,
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<ui.Image> _maskedImage() async {
    final masked = maskOutTextBlocks(
      bitmap.pixels,
      bitmap.width,
      bitmap.height,
      page.pageWidth,
      page.pageHeight,
      page.lines,
    );
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      masked,
      bitmap.width,
      bitmap.height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }
}

/// 把译文画到页面上
class _TranslatedTextPainter extends CustomPainter {
  _TranslatedTextPainter({
    required this.spans,
    required this.scale,
    required this.color,
  });

  final List<TextSpanLayout> spans;
  final double scale;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (spans.isEmpty) return;
    for (final s in spans) {
      if (s.text.trim().isEmpty) continue;
      final tp = TextPainter(
        text: TextSpan(
          text: s.text,
          style: TextStyle(
            color: color,
            fontSize: s.fontSize,
            height: 1.0,
            fontWeight: FontWeight.w400,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '',
      )..layout(maxWidth: math.max(s.width, s.fontSize));
      tp.paint(canvas, Offset(s.left, s.top));
      tp.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant _TranslatedTextPainter old) =>
      old.spans != spans || old.scale != scale || old.color != color;
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline_rounded, color: theme.colorScheme.error),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// 翻译状态提示条
class TranslationStatusBar extends StatelessWidget {
  const TranslationStatusBar({
    super.key,
    required this.state,
    this.pageNumber = 0,
    this.message,
    required this.onCancel,
  });

  final TranslationUiState state;
  final int pageNumber;
  final String? message;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bool spinning = state == TranslationUiState.translating;
    final icon = switch (state) {
      TranslationUiState.idle => Icons.translate_rounded,
      TranslationUiState.translating => Icons.sync_rounded,
      TranslationUiState.done => Icons.check_circle_rounded,
      TranslationUiState.failed => Icons.error_outline_rounded,
    };
    final text = switch (state) {
      TranslationUiState.idle => '译文模式',
      TranslationUiState.translating => '正在翻译第 $pageNumber 页…',
      TranslationUiState.done => message ?? '译文模式',
      TranslationUiState.failed => message ?? '翻译失败',
    };

    return Material(
      color: scheme.secondaryContainer,
      borderRadius: BorderRadius.circular(M3Shape.full),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (spinning)
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: scheme.onSecondaryContainer,
                ),
              )
            else
              Icon(icon, size: 18, color: scheme.onSecondaryContainer),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium
                    ?.copyWith(color: scheme.onSecondaryContainer),
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              onPressed: onCancel,
              icon: Icon(Icons.close_rounded,
                  size: 18, color: scheme.onSecondaryContainer),
              tooltip: '退出译文模式',
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ),
    );
  }
}

enum TranslationUiState {
  idle,
  translating,
  done,
  failed;

  bool get isBusy => this == TranslationUiState.translating;
}
