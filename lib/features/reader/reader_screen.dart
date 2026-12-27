// 阅读器
//
// 交互：横向滑动翻页 / 纵向滚动 / 双指缩放 / 长按选词
// 界面：Material 3 Expressive，零投影，层次靠 surface 容器色阶
//
// 引擎 API 依据 syncfusion_flutter_pdfviewer 36.1.30 源码核实。

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart' as sf;

import '../../core/data/models.dart';
import '../../core/data/repository.dart';
import '../../core/theme/m3_colors.dart';
import '../../core/theme/m3_tokens.dart';
import 'pdf_engine.dart';
import 'reader_overlays.dart';

class ReaderScreen extends StatefulWidget {
  const ReaderScreen({super.key, required this.repo, required this.doc});

  final AppRepository repo;
  final PdfDoc doc;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen>
    with WidgetsBindingObserver {
  final PdfEngine _engine = PdfEngine();

  late ReaderLayout _layoutMode = widget.repo.layout;
  bool _loading = true;
  bool _immersive = false;
  bool _toolbarVisible = true;
  bool _appInForeground = true;
  int _currentPage = 0;
  int _pageCount = 0;
  double _zoom = 1.0;
  String? _selectedText;

  Timer? _immersiveTimer;
  Timer? _progressTimer;
  String? _error;

  // 搜索
  bool _searching = false;
  final TextEditingController _searchCtrl = TextEditingController();
  int _hitIndex = 0;
  int _hitTotal = 0;
  bool _searchCompleted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  /// 切后台时把 SfPdfViewer 从树上摘掉。
  ///
  /// Syncfusion 引擎内部没有生命周期处理（核实过 36.1.30 源码），
  /// 不摘掉的话引擎会继续渲染，白白耗电。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (foreground != _appInForeground && mounted) {
      setState(() => _appInForeground = foreground);
      if (!foreground) {
        _progressTimer?.cancel();
        _engine.clearSearch();
      } else {
        _startProgressTimer();
      }
    }
  }

  Future<void> _saveProgressNow() async {
    if (_pageCount <= 0) return;
    // 优先取引擎当前真实页码（1-based）
    final enginePage = _engine.controller.pageNumber - 1;
    final p = (enginePage >= 0 ? enginePage : _currentPage).clamp(0, _pageCount - 1).toInt();
    await widget.repo.updateProgress(
      widget.doc.id,
      page: p,
      pageCount: _pageCount,
    );
  }

  Future<void> _exitReader() async {
    await _saveProgressNow();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _saveProgressNow();
    WidgetsBinding.instance.removeObserver(this);
    _immersiveTimer?.cancel();
    _progressTimer?.cancel();
    _searchCtrl.dispose();
    _engine.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final bytes = await _readBytes();
      if (bytes.isEmpty) throw const FileSystemException('文件内容为空');

      // 字节读完后等 SfPdfViewer 的 onDocumentLoaded 回调通知页数
      _engine.setBytes(bytes);
      if (mounted) setState(() => _loading = false);
      _startProgressTimer();
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  /// 由 SfPdfViewer.onDocumentLoaded 调用
  void _onDocumentLoaded(sf.PdfDocumentLoadedDetails details) {
    _pageCount = details.document.pages.count;
    _engine.notifyDocumentLoaded(_pageCount);

    final last = widget.doc.lastPage;
    if (last > 0 && last < _pageCount) {
      _engine.goToPage(last);
      _currentPage = last;
    }
    widget.repo.updatePageCount(widget.doc.id, _pageCount);
    if (mounted) setState(() {});
  }

  Future<Uint8List> _readBytes() async {
    final uri = widget.doc.uri;
    if (uri.startsWith('/') || uri.startsWith('file:')) {
      return File(uri.replaceFirst('file://', '')).readAsBytes();
    }
    final bytes = await const MethodChannel('pdf_reader/import')
        .invokeMethod<Uint8List>('readBytes', {'uri': uri});
    return bytes ?? Uint8List(0);
  }

  void _startProgressTimer() {
    _progressTimer?.cancel();
    _progressTimer = Timer.periodic(const Duration(milliseconds: 800), (_) {
      if (!mounted || !_engine.isLoaded) return;
      final p = _engine.currentPage;
      if (p != _currentPage) {
        setState(() => _currentPage = p);
        widget.repo.updateProgress(
          widget.doc.id,
          page: p,
          pageCount: _pageCount > 0 ? _pageCount : null,
        );
      }
    });
  }

  void _toggleImmersive() {
    setState(() {
      _immersive = !_immersive;
      _toolbarVisible = !_immersive;
    });
    _scheduleImmersive();
  }

  void _scheduleImmersive() {
    _immersiveTimer?.cancel();
    if (!widget.repo.autoImmersive || _immersive) return;
    _immersiveTimer = Timer(const Duration(seconds: 8), () {
      if (mounted && !_immersive) {
        setState(() {
          _immersive = true;
          _toolbarVisible = false;
        });
      }
    });
  }

  // ---------- 搜索 ----------
  //
  // PdfViewerController.searchText(String) 返回 PdfTextSearchResult，
  // 通过 addListener 监听结果更新。

  void _doSearch(String q) {
    if (q.trim().isEmpty) {
      _engine.clearSearch();
      setState(() {
        _hitIndex = 0;
        _hitTotal = 0;
        _searchCompleted = false;
      });
      return;
    }
    setState(() {
      _hitIndex = 0;
      _hitTotal = 0;
      _searchCompleted = false;
    });
    final result = _engine.search(q);
    result.addListener(() {
      if (!mounted) return;
      if (!result.isSearchCompleted) return;
      setState(() {
        _hitIndex = result.currentInstanceIndex;
        _hitTotal = result.totalInstanceCount;
        _searchCompleted = true;
      });
    });
  }

  void _stepHit(int delta) {
    if (_hitTotal <= 0) return;
    if (delta > 0) _engine.nextHit();
    else _engine.previousHit();
  }

  // ---------- 批注 ----------
  //
  // 用引擎原生的 HighlightAnnotation —— 直接写进 PDF 文档对象。

  Future<void> _addHighlight() async {
    final color = await showModalBottomSheet<Color>(
      context: context,
      builder: (ctx) => ColorPickerSheet(
        colors: M3Colors.highlights(Theme.of(ctx).brightness),
      ),
    );
    if (color == null) return;
    final ok = _engine.addHighlightOnSelection(color);
    if (!ok) {
      _toast('请先长按选中文字');
      return;
    }
    _toast('已高亮');
  }

  Future<void> _addNote() async {
    final ctrl = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('添加便签'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 4,
          decoration: const InputDecoration(hintText: '写点什么…'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (text == null || text.trim().isEmpty) return;

    final ann = Annotation(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      docId: widget.doc.id,
      pageIndex: _currentPage,
      type: AnnotationType.note,
      content: text.trim(),
      createdAt: DateTime.now(),
    );
    await widget.repo.addAnnotation(ann);
    _toast('已添加便签');
  }

  Future<void> _copySelection() async {
    final text = _selectedText;
    if (text == null || text.isEmpty) {
      _toast('请先长按选中文字');
      return;
    }
    await Clipboard.setData(ClipboardData(text: text));
    _toast('已复制');
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  // ---------- 构建 ----------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final notes = widget.repo.annotationsOnPage(widget.doc.id, _currentPage);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: theme.brightness == Brightness.light
          ? SystemUiOverlayStyle.dark.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: scheme.surface,
            )
          : SystemUiOverlayStyle.light.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: scheme.surface,
            ),
      child: Scaffold(
        backgroundColor: scheme.surface,
        body: Stack(
          children: [
            // ---- 页面区 ----
            Positioned.fill(
              child: GestureDetector(
                onTap: _toggleImmersive,
                child: !_appInForeground
                    ? const SizedBox.shrink()
                    : _error != null
                        ? _ErrorView(error: _error!, onRetry: _load)
                        : _loading || _engine.bytes == null
                            ? const Center(child: CircularProgressIndicator())
                            : sf.SfPdfViewer.memory(
                                _engine.bytes!,
                                key: _engine.stateKey,
                                controller: _engine.controller,
                                onDocumentLoaded: _onDocumentLoaded,
                                onDocumentLoadFailed: (d) {
                                  if (!mounted) return;
                                  setState(() {
                                    _error = 'PDF 加载失败：${d.error} ${d.description}';
                                  });
                                },
                                onPageChanged: (d) {
                                  if (!mounted) return;
                                  setState(
                                      () => _currentPage = d.newPageNumber - 1);
                                  widget.repo.updateProgress(
                                    widget.doc.id,
                                    page: d.newPageNumber - 1,
                                    pageCount: _pageCount > 0
                                        ? _pageCount
                                        : null,
                                  );
                                },
                                onTextSelectionChanged: (d) {
                                  if (!mounted) return;
                                  setState(() => _selectedText = d.selectedText);
                                },
                                onZoomLevelChanged: (d) {
                                  if (!mounted) return;
                                  setState(() => _zoom = d.newZoomLevel);
                                },
                                scrollDirection:
                                    _layoutMode == ReaderLayout.scroll
                                        ? sf.PdfScrollDirection.vertical
                                        : sf.PdfScrollDirection.horizontal,
                                pageLayoutMode:
                                    _layoutMode == ReaderLayout.pager
                                        ? sf.PdfPageLayoutMode.single
                                        : sf.PdfPageLayoutMode.continuous,
                                maxZoomLevel: 5,
                                pageSpacing: 12,
                                canShowScrollHead: false,
                                canShowScrollStatus: false,
                                canShowPaginationDialog: false,
                                enableDoubleTapZooming: true,
                                enableTextSelection: true,
                              ),
              ),
            ),

            // ---- 顶栏 ----
            AnimatedPositioned(
              duration: const Duration(milliseconds: 250),
              curve: M3Motion.effectsDefault,
              top: _toolbarVisible ? 0 : -120,
              left: 0,
              right: 0,
              child: TopBar(
                title: widget.doc.title,
                subtitle:
                    '第 ${_currentPage + 1} / ${_pageCount.clamp(1, 9999)} 页',
                onBack: _exitReader,
                onMenu: _showMenu,
              ),
            ),

            // ---- 底栏 ----
            AnimatedPositioned(
              duration: const Duration(milliseconds: 250),
              curve: M3Motion.effectsDefault,
              bottom: _toolbarVisible ? 0 : -120,
              left: 0,
              right: 0,
              child: BottomBar(
                currentPage: _currentPage,
                pageCount: _pageCount,
                zoom: _zoom,
                onZoomIn: () {
                  final next =
                      (_engine.controller.zoomLevel * 1.25).clamp(1.0, 5.0).toDouble();
                  _engine.controller.zoomLevel = next;
                  setState(() => _zoom = next);
                },
                onZoomOut: () {
                  final next =
                      (_engine.controller.zoomLevel / 1.25).clamp(1.0, 5.0).toDouble();
                  _engine.controller.zoomLevel = next;
                  setState(() => _zoom = next);
                },
                onHighlight: _addHighlight,
                onNote: _addNote,
                onCopy: _copySelection,
                onSearch: () {
                  setState(() => _searching = true);
                  _scheduleImmersive();
                },
                onOutline: _showOutline,
                onMore: _showMoreTools,
              ),
            ),

            // ---- 搜索面板 ----
            if (_searching)
              Positioned(
                top: MediaQuery.of(context).padding.top + 56,
                left: 0,
                right: 0,
                child: SearchPanel(
                  controller: _searchCtrl,
                  hitIndex: _hitIndex,
                  hitTotal: _hitTotal,
                  completed: _searchCompleted,
                  onQuery: _doSearch,
                  onClose: () {
                    setState(() {
                      _searching = false;
                      _hitIndex = 0;
                      _hitTotal = 0;
                      _searchCompleted = false;
                      _searchCtrl.clear();
                    });
                    _engine.clearSearch();
                  },
                  onPrev: () => _stepHit(-1),
                  onNext: () => _stepHit(1),
                ),
              ),

            // ---- 批注浮标 ----
            if (notes.isNotEmpty)
              Positioned(
                right: 16,
                bottom: _toolbarVisible ? 96 : 24,
                child: AnnotationBubble(
                  count: notes.length,
                  onTap: () => _showAnnotations(notes),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _showAnnotations(List<Annotation> notes) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => AnnotationListSheet(
        annotations: notes,
        onDelete: (a) {
          widget.repo.removeAnnotation(a.docId, a.id);
          Navigator.pop(ctx);
        },
      ),
    );
  }

  void _goToPageClamped(int pageIndex) {
    if (_pageCount <= 0) return;
    final p = pageIndex.clamp(0, _pageCount - 1).toInt();
    setState(() => _currentPage = p);
    _engine.goToPage(p);
    _saveProgressNow();
  }

  void _showMoreTools() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.skip_previous_rounded),
              title: const Text('上一页'),
              enabled: _currentPage > 0,
              onTap: () {
                Navigator.pop(ctx);
                _goToPageClamped(_currentPage - 1);
              },
            ),
            ListTile(
              leading: const Icon(Icons.skip_next_rounded),
              title: const Text('下一页'),
              enabled: _currentPage < _pageCount - 1,
              onTap: () {
                Navigator.pop(ctx);
                _goToPageClamped(_currentPage + 1);
              },
            ),
            ListTile(
              leading: const Icon(Icons.last_page_rounded),
              title: const Text('跳到最后一页'),
              onTap: () {
                Navigator.pop(ctx);
                _goToPageClamped(_pageCount - 1);
              },
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.content_copy_rounded),
              title: const Text('复制选中的文字'),
              onTap: () {
                Navigator.pop(ctx);
                _copySelection();
              },
            ),
            ListTile(
              leading: const Icon(Icons.sticky_note_2_outlined),
              title: const Text('添加便签'),
              onTap: () {
                Navigator.pop(ctx);
                _addNote();
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _showOutline() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => const OutlineSheet(),
    );
  }

  Future<void> _switchLayout(ReaderLayout mode) async {
    await widget.repo.setLayout(mode);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ReaderScreen(repo: widget.repo, doc: widget.doc),
      ),
    );
  }

  void _showMenu() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.view_agenda_outlined),
              title: const Text('阅读模式：纵向连续滚动'),
              selected: _layoutMode == ReaderLayout.scroll,
              trailing: _layoutMode == ReaderLayout.scroll
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () {
                Navigator.pop(ctx);
                _switchLayout(ReaderLayout.scroll);
              },
            ),
            ListTile(
              leading: const Icon(Icons.swap_horiz_rounded),
              title: const Text('阅读模式：单页横向翻页'),
              selected: _layoutMode == ReaderLayout.pager,
              trailing: _layoutMode == ReaderLayout.pager
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () {
                Navigator.pop(ctx);
                _switchLayout(ReaderLayout.pager);
              },
            ),
            const Divider(height: 16),
            RadioListTile<AppThemeMode>(
              value: AppThemeMode.system,
              groupValue: widget.repo.themeMode,
              onChanged: (v) {
                if (v != null) widget.repo.setThemeMode(v);
                Navigator.pop(ctx);
              },
              title: const Text('跟随系统'),
            ),
            RadioListTile<AppThemeMode>(
              value: AppThemeMode.light,
              groupValue: widget.repo.themeMode,
              onChanged: (v) {
                if (v != null) widget.repo.setThemeMode(v);
                Navigator.pop(ctx);
              },
              title: const Text('浅色'),
            ),
            RadioListTile<AppThemeMode>(
              value: AppThemeMode.dark,
              groupValue: widget.repo.themeMode,
              onChanged: (v) {
                if (v != null) widget.repo.setThemeMode(v);
                Navigator.pop(ctx);
              },
              title: const Text('深色'),
            ),
            RadioListTile<AppThemeMode>(
              value: AppThemeMode.sepia,
              groupValue: widget.repo.themeMode,
              onChanged: (v) {
                if (v != null) widget.repo.setThemeMode(v);
                Navigator.pop(ctx);
              },
              title: const Text('护眼'),
            ),
            const Divider(height: 24),
            SwitchListTile(
              value: widget.repo.keepScreenOn,
              onChanged: (v) => widget.repo.setKeepScreenOn(v),
              title: const Text('阅读时保持屏幕常亮'),
            ),
            SwitchListTile(
              value: widget.repo.autoImmersive,
              onChanged: (v) => widget.repo.setAutoImmersive(v),
              title: const Text('自动隐藏工具栏'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.error, required this.onRetry});

  final String error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline_rounded,
                size: 48, color: theme.colorScheme.error),
            const SizedBox(height: 16),
            Text('无法打开文档', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              error,
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }
}
