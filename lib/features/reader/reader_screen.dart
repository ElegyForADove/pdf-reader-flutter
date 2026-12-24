// 阅读器
//
// 交互：横向滑动翻页 / 纵向滚动 / 双指缩放 / 长按选词
// 界面：M3 Expressive，零投影，层次靠 surface 容器色阶

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import '../../core/data/models.dart';
import '../../core/data/repository.dart';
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
  final GlobalKey _pdfKey = GlobalKey();

  bool _loading = true;
  bool _immersive = false;
  bool _toolbarVisible = true;
  bool _appInForeground = true;
  int _currentPage = 0;
  int _pageCount = 0;
  double _zoom = 1.0;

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

  /// 切后台时把 PdfViewer 从树上摘掉。
  ///
  /// Syncfusion 引擎内部没有生命周期处理（核实过 36.1.30 源码），
  /// 不摘掉的话引擎会继续渲染，白白耗电。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (foreground != _appInForeground && mounted) {
      setState(() => _appInForeground = foreground);
      if (!foreground) {
        // 后台：停掉进度定时器与搜索
        _progressTimer?.cancel();
        _engine.clearSearch();
      } else {
        _startProgressTimer();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _immersiveTimer?.cancel();
    _progressTimer?.cancel();
    _engine.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final bytes = await _readBytes();
      await _engine.load(bytes);

      // 等引擎拿到页数后再恢复位置（Syncfusion 通过回调异步报告）
      _pageCount = await _engine.ready;

      final last = widget.doc.lastPage;
      if (last > 0 && last < _pageCount) {
        await _engine.goToPage(last);
        _currentPage = last;
      }
      await widget.repo.updateProgress(
        widget.doc.id,
        page: _currentPage,
        zoom: null,
      );
      if (mounted) setState(() => _loading = false);
      _bindSearch();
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

  Future<Uint8List> _readBytes() async {
    final uri = widget.doc.uri;
    if (uri.startsWith('/') || uri.startsWith('file:')) {
      return File(uri.replaceFirst('file://', '')).readAsBytes();
    }
    // content:// URI —— 由原生侧读取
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
        widget.repo.updateProgress(widget.doc.id, page: p);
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
  // 引擎是「设置 searchText 字段 + 监听 PdfTextSearchResult」的模式，
  // 不是回调式。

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
    _engine.search(q);
  }

  void _bindSearch() {
    _engine.bindSearchResult((current, total, completed) {
      if (!mounted) return;
      setState(() {
        _hitIndex = current;
        _hitTotal = total;
        _searchCompleted = completed;
      });
    });
  }

  void _stepHit(int delta) {
    if (_hitTotal <= 0) return;
    if (delta > 0) {
      _engine.nextHit();
    } else {
      _engine.previousHit();
    }
  }

  // ---------- 批注 ----------
  //
  // 用引擎原生的批注能力（HighlightAnnotation 等），
  // 直接写进 PDF 文档对象 —— 比自己画矩形叠加可靠，
  // 且缩放/翻页时由引擎自行重绘。

  Future<void> _addHighlight() async {
    // 先选颜色
    final color = await showModalBottomSheet<Color>(
      context: context,
      builder: (ctx) => _ColorPickerSheet(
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

  /// 复制选中的文字
  Future<void> _copySelection() async {
    final text = _engine.selectedText;
    if (text.isEmpty) {
      _toast('请先长按选中文字');
      return;
    }
    await _engine.copySelection();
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
                    // 后台：摘掉 PdfViewer，引擎随之停止渲染（低耗电）
                    ? const SizedBox.shrink()
                    : _loading
                        ? const Center(child: CircularProgressIndicator())
                        : _error != null
                            ? _ErrorView(error: _error!, onRetry: _load)
                            : PdfViewer(
                                key: _pdfKey,
                                documentLoader: _engine.documentController,
                                controller: _engine.controller,
                                onDocumentLoaded: (d) {
                                  _pageCount = d.pages.length;
                                  _engine
                                      .notifyDocumentLoaded(d.pages.length);
                                },
                                onPageChanged: (i) {
                                  if (!mounted) return;
                                  setState(() => _currentPage = i);
                                  widget.repo
                                      .updateProgress(widget.doc.id, page: i);
                                },
                                onTextSelectionChanged: () {
                                  if (mounted) setState(() {});
                                },
                                scrollDirection:
                                    widget.repo.layout == ReaderLayout.scroll
                                        ? ScrollDirection.vertical
                                        : ScrollDirection.horizontal,
                                pageScrollMode:
                                    widget.repo.layout == ReaderLayout.scroll
                                        ? PdfPageScrollMode.vertical
                                        : PdfPageScrollMode.horizontal,
                                canShowScrollHead: false,
                                canShowScrollStatus: false,
                                canShowPaginationDialog: false,
                                enableDoubleTapZooming: true,
                                autoScrollingMode: AutoScrollingMode.none,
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
              child: _TopBar(
                title: widget.doc.title,
                subtitle: '第 ${_currentPage + 1} / ${_pageCount.clamp(1, 9999)} 页',
                onBack: () => Navigator.pop(context),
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
              child: _BottomBar(
                currentPage: _currentPage,
                pageCount: _pageCount,
                zoom: _zoom,
                onZoomIn: () => setState(() => _zoom = (_zoom * 1.25).clamp(1.0, 5.0)),
                onZoomOut: () => setState(() => _zoom = (_zoom / 1.25).clamp(1.0, 5.0)),
                onHighlight: _addHighlight,
                onNote: _addNote,
                onCopy: _copySelection,
                onSearch: () {
                  setState(() => _searching = true);
                  _scheduleImmersive();
                },
                onOutline: _showOutline,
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
            if (_currentPageAnnotations.isNotEmpty)
              Positioned(
                right: 16,
                bottom: _toolbarVisible ? 96 : 24,
                child: AnnotationBubble(
                  count: _currentPageAnnotations.length,
                  onTap: _showAnnotations,
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Annotation> get _currentPageAnnotations =>
      widget.repo.annotationsOnPage(widget.doc.id, _currentPage);

  void _showAnnotations() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => AnnotationListSheet(
        annotations: _currentPageAnnotations,
        onDelete: (a) {
          widget.repo.removeAnnotation(a.docId, a.id);
          Navigator.pop(ctx);
        },
      ),
    );
  }

  void _showOutline() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => const OutlineSheet(),
    );
  }

  void _showMenu() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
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
