// 书架
//
// M3 Expressive：列表项纯色无阴影，按下变 surface-container-high。

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/data/importer.dart';
import '../../core/data/models.dart';
import '../../core/data/repository.dart';
import '../../core/theme/m3_theme.dart';
import '../../core/theme/m3_tokens.dart';
import '../../widgets/cover_thumb.dart';
import '../reader/reader_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.repo});

  final AppRepository repo;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  int _filter = 0; // 0=全部 1=最近 2=收藏 3=有批注

  static const _filters = ['全部', '最近', '收藏', '有批注'];

  List<PdfDoc> _visible() {
    final all = widget.repo.docs;
    switch (_filter) {
      case 1:
        return all.where((d) => d.lastOpenedAt != null).toList();
      case 2:
        return all.where((d) => d.isFavorite).toList();
      case 3:
        return all.where((d) => widget.repo.annotationsOf(d.id).isNotEmpty).toList();
      default:
        return all;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final docs = _visible();

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text('书架', style: theme.textTheme.headlineMedium),
                        const SizedBox(width: 10),
                        Text('v0.1.7',
                            style: theme.textTheme.labelMedium
                                ?.copyWith(color: scheme.primary)),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      docs.isEmpty
                          ? '还没有文档'
                          : '${widget.repo.docs.length} 个文档 · ${docs.length} 个显示',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: TextField(
                  style: theme.textTheme.bodyMedium,
                  decoration: const InputDecoration(
                    hintText: '搜索文档、作者、标签',
                    prefixIcon: Icon(Icons.search_rounded),
                    isDense: false,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _filters.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final on = i == _filter;
                    return PressScale(
                      scale: 0.92,
                      onTap: () => setState(() => _filter = i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        curve: M3Motion.effectsDefault,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: on
                              ? scheme.secondaryContainer
                              : scheme.surfaceContainer,
                          borderRadius:
                              BorderRadius.circular(M3Shape.full),
                        ),
                        child: Text(
                          _filters[i],
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: on
                                ? scheme.onSecondaryContainer
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            if (docs.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyState(
                  onImport: _pickFiles,
                  hasAny: widget.repo.docs.isNotEmpty,
                ),
              )
            else
              SliverList.separated(
                itemCount: docs.length,
                separatorBuilder: (_, __) => const SizedBox(height: 2),
                itemBuilder: (_, i) => _DocTile(
                  doc: docs[i],
                  repo: widget.repo,
                  onOpen: () => _open(docs[i]),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _pickFiles,
        tooltip: '导入 PDF',
        child: const Icon(Icons.add_rounded, size: 28),
      ),
    );
  }

  bool _picking = false;

  Future<void> _pickFiles() async {
    if (_picking) return;
    setState(() => _picking = true);
    // 导入由 Android 侧的 SAF Intent 完成（MainActivity.pickFiles）
    try {
      final raw = await const MethodChannel('pdf_reader/import')
          .invokeMethod<List<dynamic>>('pickFiles');
      if (raw == null || raw.isEmpty) return;

      final importer = Importer(widget.repo);
      var added = 0;
      String? firstError;
      for (final item in raw) {
        if (item is! Map<Object?, Object?>) continue;
        final map = item;
        final uri = map['uri'] as String?;
        final name = (map['name'] as String?) ?? 'document.pdf';
        if (uri == null || uri.isEmpty) continue;
        final sizeNum = map['size'];
        final size = sizeNum is num ? sizeNum.toInt() : -1;
        final res = await importer.importFromUri(uri, name, size: size);
        if (res.ok && !res.skipped) added++;
        if (res.error != null) firstError ??= res.error;
      }

      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              firstError != null
                  ? '部分文件导入失败: $firstError'
                  : added > 0
                      ? '已导入 $added 个 PDF'
                      : '文件已在书架中',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导入失败: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _open(PdfDoc doc) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReaderScreen(repo: widget.repo, doc: doc),
      ),
    );
    if (mounted) setState(() {});
  }
}

class _DocTile extends StatelessWidget {
  const _DocTile({
    required this.doc,
    required this.repo,
    required this.onOpen,
  });

  final PdfDoc doc;
  final AppRepository repo;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final annots = repo.annotationsOf(doc.id).length;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        onLongPress: () => _showMenu(context),
        borderRadius: BorderRadius.circular(M3Shape.medium),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Row(
            children: [
              CoverThumb(doc: doc),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      doc.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _meta(doc, annots),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: doc.progress,
                        minHeight: 4,
                        backgroundColor: scheme.surfaceContainerHighest,
                        valueColor: AlwaysStoppedAnimation(scheme.primary),
                      ),
                    ),
                  ],
                ),
              ),
              if (doc.isFavorite)
                Icon(Icons.star_rounded, size: 20, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }

  String _meta(PdfDoc d, int annots) {
    final parts = <String>[];
    if (d.pageCount > 0) parts.add('${d.pageCount} 页');
    parts.add(_size(d.fileSize));
    final at = d.lastOpenedAt;
    if (at != null) {
      final diff = DateTime.now().difference(at);
      if (diff.inDays == 0) {
        parts.add('今天');
      } else if (diff.inDays == 1) {
        parts.add('昨天');
      } else if (diff.inDays < 30) {
        parts.add('${diff.inDays} 天前');
      } else {
        parts.add('${at.year}-${at.month.toString().padLeft(2, '0')}-${at.day.toString().padLeft(2, '0')}');
      }
    }
    if (d.progress > 0.01) {
      parts.add('${(d.progress * 100).round()}%');
    }
    if (annots > 0) parts.add('$annots 批注');
    return parts.join(' · ');
  }

  static String _size(int bytes) {
    if (bytes <= 0) return '';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  void _showMenu(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(doc.isFavorite
                  ? Icons.star_rounded
                  : Icons.star_outline_rounded),
              title: Text(doc.isFavorite ? '取消收藏' : '收藏'),
              onTap: () {
                repo.toggleFavorite(doc.id);
                Navigator.pop(ctx);
              },
            ),
            ListTile(
              leading: const Icon(Icons.info_outline_rounded),
              title: const Text('文档信息'),
              onTap: () {
                Navigator.pop(ctx);
                showDialog<void>(
                  context: context,
                  builder: (dialogCtx) {
                    final d = repo.doc(doc.id) ?? doc;
                    return AlertDialog(
                      title: Text(d.title),
                      content: Text(
                        '页数：${d.pageCount > 0 ? d.pageCount : "未读取（打开一次后自动获取）"}\n'
                        '大小：${_size(d.fileSize)}\n'
                        '进度：${(d.progress * 100).round()}%\n'
                        '批注：${repo.annotationsOf(d.id).length} 条',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialogCtx),
                          child: const Text('关闭'),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: const Text('从书架移除'),
              onTap: () {
                repo.removeDoc(doc.id);
                Navigator.pop(ctx);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onImport, required this.hasAny});

  final VoidCallback onImport;
  final bool hasAny;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(M3Shape.extraLarge),
              ),
              child: Icon(Icons.picture_as_pdf_rounded,
                  size: 40, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            Text(hasAny ? '没有符合条件的文档' : '还没有文档',
                style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              hasAny
                  ? '换个筛选条件试试'
                  : '导入本地 PDF 开始阅读\n支持搜索、高亮与批注',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
            if (!hasAny) ...[
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: onImport,
                icon: const Icon(Icons.add_rounded),
                label: const Text('导入 PDF'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
