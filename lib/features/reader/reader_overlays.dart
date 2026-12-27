// 阅读器的 UI 组件
//
// M3 Expressive：零投影，层次靠 surface 容器色阶。

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/data/models.dart';
import '../../core/theme/m3_colors.dart';
import '../../core/theme/m3_theme.dart';
import '../../core/theme/m3_tokens.dart';

// ---------------- 顶栏 ----------------

class TopBar extends StatelessWidget {
  const TopBar({
    required this.title,
    required this.subtitle,
    required this.onBack,
    required this.onTranslate,
    required this.onMenu,
  });

  final String title;
  final String subtitle;
  final VoidCallback onBack;
  final VoidCallback onTranslate;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surface,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              IconButton(
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: '返回',
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onTranslate,
                icon: const Icon(Icons.translate_rounded),
                tooltip: '翻译本页',
              ),
              IconButton(
                onPressed: onMenu,
                icon: const Icon(Icons.more_vert_rounded),
                tooltip: '更多',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------- 底栏 ----------------

class BottomBar extends StatelessWidget {
  const BottomBar({
    required this.currentPage,
    required this.pageCount,
    required this.zoomListenable,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onHighlight,
    required this.onNote,
    required this.onCopy,
    required this.onSearch,
    required this.onOutline,
    required this.onMore,
  });

  final int currentPage;
  final int pageCount;
  final ValueListenable<double> zoomListenable;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onHighlight;
  final VoidCallback onNote;
  final VoidCallback onCopy;
  final VoidCallback onSearch;
  final VoidCallback onOutline;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Material(
      color: scheme.surfaceContainer, // M3 关键：底栏用 container
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _Tool(
                icon: Icons.list_rounded,
                label: '目录',
                onTap: onOutline,
              ),
              _Tool(
                icon: Icons.search_rounded,
                label: '搜索',
                onTap: onSearch,
              ),
              // 缩放胶囊：固定宽度，避免 100% / 102% 位数变化导致溢出
              Container(
                width: 118,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(M3Shape.full),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: ValueListenableBuilder<double>(
                  valueListenable: zoomListenable,
                  builder: (context, zoom, _) {
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          onPressed: zoom > 1.01 ? onZoomOut : null,
                          icon: const Icon(Icons.remove_rounded, size: 18),
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints.tightFor(
                              width: 34, height: 34),
                        ),
                        Expanded(
                          child: Text(
                            '${(zoom * 100).round()}%',
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.clip,
                            style: theme.textTheme.labelMedium
                                ?.copyWith(color: scheme.onSurface),
                          ),
                        ),
                        IconButton(
                          onPressed: zoom < 4.99 ? onZoomIn : null,
                          icon: const Icon(Icons.add_rounded, size: 18),
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints.tightFor(
                              width: 34, height: 34),
                        ),
                      ],
                    );
                  },
                ),
              ),
              _Tool(
                icon: Icons.brush_rounded,
                label: '高亮',
                onTap: onHighlight,
              ),
              _Tool(
                icon: Icons.more_horiz_rounded,
                label: '更多',
                onTap: onMore,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------- 译文模式底栏 ----------------

/// 译文模式下的底栏：上一页 / 页码 / 下一页 / 退出译文
class TranslationBottomBar extends StatelessWidget {
  const TranslationBottomBar({
    super.key,
    required this.currentPage,
    required this.pageCount,
    required this.onPrev,
    required this.onNext,
    required this.onExit,
  });

  final int currentPage;
  final int pageCount;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                onPressed: onPrev,
                icon: const Icon(Icons.chevron_left_rounded),
                tooltip: '上一页',
              ),
              Expanded(
                child: Center(
                  child: Text(
                    '第 ${currentPage + 1} / ${pageCount > 0 ? pageCount : '-'} 页 · 译文',
                    style: theme.textTheme.labelMedium
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              ),
              IconButton(
                onPressed: onNext,
                icon: const Icon(Icons.chevron_right_rounded),
                tooltip: '下一页',
              ),
              TextButton.icon(
                onPressed: onExit,
                icon: const Icon(Icons.close_rounded, size: 18),
                label: const Text('原文'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(M3Shape.full),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 30,
              decoration: BoxDecoration(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(M3Shape.full),
              ),
              child: Icon(
                icon,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- 搜索面板 ----------------

class SearchPanel extends StatelessWidget {
  const SearchPanel({
    super.key,
    required this.controller,
    required this.hitIndex,
    required this.hitTotal,
    required this.completed,
    required this.onQuery,
    required this.onClose,
    required this.onPrev,
    required this.onNext,
  });

  final TextEditingController controller;
  final int hitIndex;
  final int hitTotal;
  final bool completed;
  final ValueChanged<String> onQuery;
  final VoidCallback onClose;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final searching = controller.text.isNotEmpty;

    return Material(
      color: scheme.surfaceContainerHigh,
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      onSubmitted: onQuery,
                      onChanged: onQuery,
                      decoration: const InputDecoration(
                        hintText: '搜索本文档',
                        prefixIcon: Icon(Icons.search_rounded),
                        isDense: true,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: onClose,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            if (searching)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    if (!completed)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      Icon(
                        hitTotal > 0
                            ? Icons.check_circle_outline_rounded
                            : Icons.search_off_rounded,
                        size: 16,
                        color: hitTotal > 0
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    const SizedBox(width: 8),
                    Text(
                      hitTotal > 0
                          ? '第 $hitIndex / $hitTotal 个结果'
                          : '未找到「${controller.text}」',
                      style: theme.textTheme.labelMedium
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: hitTotal > 0 ? onPrev : null,
                      icon: const Icon(Icons.keyboard_arrow_up_rounded),
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      onPressed: hitTotal > 0 ? onNext : null,
                      icon: const Icon(Icons.keyboard_arrow_down_rounded),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}

// ---------------- 批注气泡 ----------------

class AnnotationBubble extends StatelessWidget {
  const AnnotationBubble({
    super.key,
    required this.count,
    required this.onTap,
  });

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return PressScale(
      scale: 0.92,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(M3Shape.medium),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.draw_rounded, size: 16, color: scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Text(
              '$count 处批注',
              style: theme.textTheme.labelLarge,
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- 高亮选色 ----------------

class ColorPickerSheet extends StatelessWidget {
  const ColorPickerSheet({required this.colors});

  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text('高亮颜色', style: theme.textTheme.titleSmall),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final c in colors)
                  PressScale(
                    scale: 0.85,
                    onTap: () => Navigator.pop(context, c),
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: c,
                        borderRadius:
                            BorderRadius.circular(M3Shape.medium),
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- 批注列表 ----------------

class AnnotationListSheet extends StatelessWidget {
  const AnnotationListSheet({
    super.key,
    required this.annotations,
    required this.onDelete,
  });

  final List<Annotation> annotations;
  final ValueChanged<Annotation> onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = M3Colors.highlights(theme.brightness);

    return SafeArea(
      child: SizedBox(
        height: 420,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Row(
                children: [
                  Text('本页批注', style: theme.textTheme.titleMedium),
                  const Spacer(),
                  Text(
                    '${annotations.length} 条',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: annotations.isEmpty
                  ? Center(
                      child: Text('本页还没有批注',
                          style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant)),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: annotations.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final a = annotations[i];
                        final color = a.color != null
                            ? Color(a.color!)
                            : colors.first;
                        return ListTile(
                          leading: Container(
                            width: 8,
                            height: 36,
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          title: Text(
                            a.content ?? a.type.label,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium,
                          ),
                          subtitle: Text(
                            '第 ${a.pageIndex + 1} 页 · ${a.type.label}',
                            style: theme.textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          trailing: IconButton(
                            onPressed: () => onDelete(a),
                            icon: const Icon(Icons.delete_outline_rounded),
                            tooltip: '删除',
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- 目录（占位） ----------------

class OutlineSheet extends StatelessWidget {
  const OutlineSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SizedBox(
        height: 400,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Row(
                children: [
                  Text('目录', style: theme.textTheme.titleMedium),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    '该文档未包含书签\n可用缩略图导航',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
