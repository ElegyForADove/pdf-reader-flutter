// 阅读器
//
// 交互：横向滑动翻页 / 纵向滚动 / 双指缩放 / 长按选词 / 单击页面切换沉浸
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
import '../../core/translate/page_translation_service.dart';
import '../../core/translate/translate_service.dart';
import '../translate/translated_page_area.dart';
import '../translate/translated_page_view.dart';
import '../translate/translate_settings.dart';
import 'pdf_engine.dart';
import 'reader_layout_policy.dart';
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

  ReaderLayout _layoutMode = ReaderLayout.scroll;
  bool _loading = true;
  bool _immersive = false;
  bool _toolbarVisible = true;
  bool _appInForeground = true;
  int _currentPage = 0;
  int _pageCount = 0;
  final ValueNotifier<double> _zoomListenable = ValueNotifier<double>(1.0);
  String? _selectedText;

  // ---------- 译文模式 ----------
  /// 是否处于译文模式（页面直接显示译文，而不是原文）
  bool _translationMode = false;
  TranslationUiState _translationState = TranslationUiState.idle;
  String? _translationMessage;
  /// 已渲染的译文页缓存：页索引 → 译文页数据
  final Map<int, PageTranslationResult> _translatedPages = {};

  Timer? _immersiveTimer;
  Timer? _progressTimer;
  Timer? _progressDebounce;
  String? _error;

  // 进度写盘合并：排队期间的最新页码，防抖结束后一次落盘
  int? _pendingSavePage;
  Future<void>? _activeSave;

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
    // 先用导入时拿到的页数定初始阅读模式，避免大书先用连续模式挂载全部页面再切
    final initialCount = widget.doc.pageCount;
    _layoutMode = resolveReaderLayout(
      global: widget.repo.layout,
      pageCount: initialCount,
      docOverride: widget.repo.layoutForDoc(widget.doc.id),
    );
    _currentPage = widget.doc.lastPage.clamp(0, initialCount > 0 ? initialCount - 1 : 0);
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
        _progressDebounce?.cancel();
        _flushProgress();
        _engine.clearSearch();
      } else {
        _startProgressTimer();
      }
    }
  }

  Future<void> _saveProgressNow() async {
    _progressDebounce?.cancel();
    _pendingSavePage = null;
    if (_pageCount <= 0) return;
    final enginePage = _engine.controller.pageNumber - 1;
    final p = (enginePage >= 0 ? enginePage : _currentPage)
        .clamp(0, _pageCount - 1)
        .toInt();
    _currentPage = p;
    await widget.repo.updateProgress(
      widget.doc.id,
      page: p,
      pageCount: _pageCount,
      notify: false,
    );
  }

  /// 合并连续的翻页进度写入，且保证同一时刻只有一次落盘。
  Future<void> _flushProgress() async {
    final page = _pendingSavePage;
    _pendingSavePage = null;
    if (page == null || _pageCount <= 0) return;
    while (_activeSave != null) {
      await _activeSave;
    }
    final fut = widget.repo.updateProgress(
      widget.doc.id,
      page: page,
      pageCount: _pageCount,
      notify: false,
    );
    _activeSave = fut;
    try {
      await fut;
    } finally {
      if (identical(_activeSave, fut)) _activeSave = null;
    }
  }

  void _scheduleProgressSave(int page) {
    _pendingSavePage = page;
    _progressDebounce?.cancel();
    _progressDebounce = Timer(const Duration(milliseconds: 600), () {
      _flushProgress();
    });
  }

  void _recordPage(int pageIndex) {
    if (_pageCount <= 0) return;
    final p = pageIndex.clamp(0, _pageCount - 1).toInt();
    if (p == _currentPage) return;
    setState(() => _currentPage = p);
    _scheduleProgressSave(p);
  }

  Future<void> _exitReader() async {
    await _saveProgressNow();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _progressTimer?.cancel();
    _progressDebounce?.cancel();
    _flushProgress();
    WidgetsBinding.instance.removeObserver(this);
    _immersiveTimer?.cancel();
    _searchCtrl.dispose();
    _zoomListenable.dispose();
    _engine.dispose();
    PageTranslationService.instance.reset(null);
    _restoreSystemUi();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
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

    final nextLayout = resolveReaderLayout(
      global: widget.repo.layout,
      pageCount: _pageCount,
      docOverride: widget.repo.layoutForDoc(widget.doc.id),
    );

    final last = widget.doc.lastPage;
    if (mounted) {
      setState(() {
        _layoutMode = nextLayout;
        if (last >= 0 && last < _pageCount) _currentPage = last;
      });
    }
    if (last > 0 && last < _pageCount && last != _engine.currentPage) {
      _engine.goToPage(last);
    }
    widget.repo.updatePageCount(widget.doc.id, _pageCount);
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
    _progressTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted || !_engine.isLoaded) return;
      final p = _engine.currentPage;
      if (p != _currentPage) _recordPage(p);
    });
  }

  // ---------- 沉浸模式 ----------

  void _applySystemUiForImmersive(bool immersive) {
    if (immersive) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  void _restoreSystemUi() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  /// 单击页面：上下功能区缩回 / 弹出
  void _toggleImmersive() {
    _immersiveTimer?.cancel();
    final next = !_immersive;
    setState(() {
      _immersive = next;
      _toolbarVisible = !next;
      if (next) _searching = false;
    });
    _applySystemUiForImmersive(next);
    _scheduleImmersive();
  }

  void _showToolbars() {
    if (_toolbarVisible && !_immersive) return;
    _immersiveTimer?.cancel();
    setState(() {
      _immersive = false;
      _toolbarVisible = true;
    });
    _applySystemUiForImmersive(false);
    _scheduleImmersive();
  }

  /// 自动隐藏定时器：仅在工具栏可见且用户开启「自动隐藏工具栏」时计时。
  void _scheduleImmersive() {
    _immersiveTimer?.cancel();
    if (!widget.repo.autoImmersive || _immersive || !_toolbarVisible) return;
    _immersiveTimer = Timer(const Duration(seconds: 8), () {
      if (mounted && !_immersive && _toolbarVisible) {
        setState(() {
          _immersive = true;
          _toolbarVisible = false;
        });
        _applySystemUiForImmersive(true);
      }
    });
  }

  void _onPopInvokedWithResult(bool didPop, Object? result) {
    if (didPop) {
      _saveProgressNow();
      return;
    }
    // 沉浸模式下按返回：先唤出工具栏，而不是直接退出阅读器
    if (_immersive || !_toolbarVisible) _showToolbars();
  }

  // ---------- 搜索 ----------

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
    if (delta > 0) {
      _engine.nextHit();
    } else {
      _engine.previousHit();
    }
  }

  // ---------- 批注 ----------

  Future<void> _addHighlight() async {
    _showToolbars();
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

  // ---------- 译文模式 ----------

  /// 进入/退出译文模式
  Future<void> _toggleTranslationMode() async {
    if (_translationMode) {
      _exitTranslationMode();
      return;
    }
    if (!_engine.isLoaded) {
      _toast('文档还在加载，请稍候');
      return;
    }
    final bytes = _engine.bytes;
    if (bytes == null) return;

    PageTranslationService.instance.reset(bytes);
    _translatedPages.clear();
    setState(() {
      _translationMode = true;
      _translationState = TranslationUiState.translating;
      _translationMessage = null;
    });
    await _ensureTranslatedPage(_currentPage);
  }

  void _exitTranslationMode() {
    setState(() {
      _translationMode = false;
      _translationState = TranslationUiState.idle;
      _translationMessage = null;
    });
  }

  /// 确保某页译文就绪（提取 → 翻译 → 回填）
  Future<void> _ensureTranslatedPage(int pageIndex) async {
    if (pageIndex < 0) return;
    if (_translatedPages.containsKey(pageIndex)) return;

    setState(() {
      _translationState = TranslationUiState.translating;
      _translationMessage = null;
    });

    try {
      final config = widget.repo.translationConfig;
      final result = await PageTranslationService.instance.translatePage(
        pageIndex,
        config,
      );
      if (!mounted || !_translationMode) return;
      setState(() {
        _translatedPages[pageIndex] = result;
        _translationState = TranslationUiState.done;
      });
    } on TranslationFailure catch (e) {
      if (!mounted || !_translationMode) return;
      setState(() {
        _translationState = TranslationUiState.failed;
        _translationMessage = e.message;
      });
    } catch (e) {
      if (!mounted || !_translationMode) return;
      setState(() {
        _translationState = TranslationUiState.failed;
        _translationMessage = '$e';
      });
    }
  }

  /// 译文模式下翻页
  void _onTranslatedPageChanged(int pageIndex) {
    if (pageIndex == _currentPage) return;
    setState(() => _currentPage = pageIndex);
    _scheduleProgressSave(pageIndex);
    _ensureTranslatedPage(pageIndex);
    // 预翻译下一页，翻起来更顺
    if (pageIndex + 1 < _pageCount) {
      PageTranslationService.instance
          .translatePage(pageIndex + 1, widget.repo.translationConfig)
          .then((r) {
        if (mounted) _translatedPages[pageIndex + 1] = r;
      }).catchError((_) {});
    }
  }

  // ---------- 构建 ----------

  /// 译文模式下的页面区：自绘译文页 + 自己的翻页控件
  Widget _buildTranslatedPageArea() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final result = _translatedPages[_currentPage];

    if (_translationState == TranslationUiState.failed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded,
                  size: 40, color: scheme.error),
              const SizedBox(height: 12),
              Text('翻译失败', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(
                _translationMessage ?? '未知错误',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () {
                      PageTranslationService.instance
                          .translatePage(
                            _currentPage,
                            widget.repo.translationConfig,
                            force: true,
                          )
                          .then((r) {
                        if (!mounted) return;
                        setState(() {
                          _translatedPages[_currentPage] = r;
                          _translationState = TranslationUiState.done;
                        });
                      }).catchError((e) {
                        if (!mounted) return;
                        setState(() {
                          _translationState = TranslationUiState.failed;
                          _translationMessage = '$e';
                        });
                      });
                    },
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('重试'),
                  ),
                  TextButton(
                    onPressed: _exitTranslationMode,
                    child: const Text('退出译文模式'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (result == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              '正在翻译第 ${_currentPage + 1} 页…',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    if (result.lines.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.image_not_supported_outlined,
                  size: 40, color: scheme.onSurfaceVariant),
              const SizedBox(height: 12),
              Text(
                '这一页没有文字（图片扫描页暂不支持）',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: _exitTranslationMode,
                child: const Text('退出译文模式'),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: _TranslatedPageArea(
            pageIndex: _currentPage,
            pageCount: _pageCount,
            result: result,
            onPageChanged: _onTranslatedPageChanged,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final notes = widget.repo.annotationsOnPage(widget.doc.id, _currentPage);

    return PopScope(
      canPop: !_immersive && _toolbarVisible,
      onPopInvokedWithResult: _onPopInvokedWithResult,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: theme.brightness == Brightness.light
            ? SystemUiOverlayStyle.dark.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor:
                    _immersive ? Colors.transparent : scheme.surface,
              )
            : SystemUiOverlayStyle.light.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor:
                    _immersive ? Colors.transparent : scheme.surface,
              ),
        child: Scaffold(
          backgroundColor: scheme.surface,
          body: Stack(
            children: [
              // ---- 页面区 ----
              // 单击切换沉浸由引擎原生 onTap 回调驱动（外层 GestureDetector 抢不过内部手势）
              Positioned.fill(
                child: !_appInForeground
                    ? const SizedBox.shrink()
                    : _error != null
                        ? _ErrorView(error: _error!, onRetry: _load)
                        : _loading || _engine.bytes == null
                            ? const Center(child: CircularProgressIndicator())
                            : _translationMode
                                ? _buildTranslatedPageArea()
                                : sf.SfPdfViewer.memory(
                                _engine.bytes!,
                                key: _engine.stateKey,
                                controller: _engine.controller,
                                onDocumentLoaded: _onDocumentLoaded,
                                onDocumentLoadFailed: (d) {
                                  if (!mounted) return;
                                  setState(() {
                                    _error =
                                        'PDF 加载失败：${d.error} ${d.description}';
                                  });
                                },
                                onTap: (sf.PdfGestureDetails details) {
                                  if (_searching || _selectedText != null) {
                                    return;
                                  }
                                  _toggleImmersive();
                                },
                                onPageChanged: (d) {
                                  if (!mounted) return;
                                  _recordPage(d.newPageNumber - 1);
                                },
                                onTextSelectionChanged: (d) {
                                  if (!mounted) return;
                                  final t = d.selectedText;
                                  if (t != _selectedText) {
                                    setState(() => _selectedText = t);
                                  }
                                },
                                onZoomLevelChanged: (d) {
                                  // 缩放过程中只刷新底栏百分比，不触发整页重建
                                  _zoomListenable.value = d.newZoomLevel;
                                },
                                initialPageNumber: widget.doc.lastPage > 0
                                    ? widget.doc.lastPage + 1
                                    : 1,
                                scrollDirection: _layoutMode == ReaderLayout.scroll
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

              // ---- 顶栏 ----
              AnimatedPositioned(
                duration: const Duration(milliseconds: 250),
                curve: M3Motion.effectsDefault,
                top: _toolbarVisible ? 0 : -120,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  ignoring: !_toolbarVisible,
                  child: TopBar(
                    title: widget.doc.title,
                    subtitle:
                        '第 ${_currentPage + 1} / ${_pageCount > 0 ? _pageCount : '-'} 页'
                        '${_layoutMode == ReaderLayout.pager ? ' · 单页' : ''}',
                    onBack: _exitReader,
                    onTranslate: _toggleTranslationMode,
                    onMenu: _showMenu,
                  ),
                ),
              ),

              // ---- 底栏 ----
              AnimatedPositioned(
                duration: const Duration(milliseconds: 250),
                curve: M3Motion.effectsDefault,
                bottom: _toolbarVisible ? 0 : -120,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  ignoring: !_toolbarVisible,
                  child: _translationMode
                      ? TranslationBottomBar(
                          currentPage: _currentPage,
                          pageCount: _pageCount,
                          onPrev: _currentPage > 0
                              ? () => _onTranslatedPageChanged(_currentPage - 1)
                              : null,
                          onNext: _currentPage < _pageCount - 1
                              ? () => _onTranslatedPageChanged(_currentPage + 1)
                              : null,
                          onExit: _exitTranslationMode,
                        )
                      : BottomBar(
                          currentPage: _currentPage,
                          pageCount: _pageCount,
                          zoomListenable: _zoomListenable,
                          onZoomIn: () {
                            final next = (_engine.controller.zoomLevel * 1.25)
                                .clamp(1.0, 5.0)
                                .toDouble();
                            _engine.controller.zoomLevel = next;
                            _zoomListenable.value = next;
                          },
                          onZoomOut: () {
                            final next = (_engine.controller.zoomLevel / 1.25)
                                .clamp(1.0, 5.0)
                                .toDouble();
                            _engine.controller.zoomLevel = next;
                            _zoomListenable.value = next;
                          },
                          onHighlight: _addHighlight,
                          onNote: _addNote,
                          onCopy: _copySelection,
                          onSearch: () {
                            _immersiveTimer?.cancel();
                            setState(() {
                              _toolbarVisible = true;
                              _immersive = false;
                              _searching = true;
                            });
                            _applySystemUiForImmersive(false);
                          },
                          onOutline: _showOutline,
                          onMore: _showMoreTools,
                        ),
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

              // ---- 译文模式状态条 ----
              if (_translationMode)
                Positioned(
                  top: MediaQuery.of(context).padding.top + 60,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: TranslationStatusBar(
                      state: _translationState,
                      pageNumber: _currentPage + 1,
                      message: _translationMessage,
                      onCancel: _exitTranslationMode,
                    ),
                  ),
                ),

              // ---- 选中文字后的浮动操作条 ----
              if (!_translationMode && (_selectedText ?? '').trim().isNotEmpty)
                Positioned(
                  bottom: _toolbarVisible ? 92 : 20,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Material(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(M3Shape.full),
                      elevation: 2,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '已选中文字',
                              style: TextStyle(color: scheme.onPrimaryContainer),
                            ),
                            IconButton(
                              tooltip: '清除选中',
                              onPressed: () {
                                _engine.clearSelection();
                                setState(() => _selectedText = null);
                              },
                              icon: Icon(Icons.close_rounded,
                                  size: 18, color: scheme.onPrimaryContainer),
                            ),
                          ],
                        ),
                      ),
                    ),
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
    _engine.goToPage(p);
    if (p != _currentPage) {
      setState(() => _currentPage = p);
    }
    _scheduleProgressSave(p);
  }

  Future<void> _promptJumpToPage() async {
    if (_pageCount <= 0) return;
    final ctrl = TextEditingController(text: '${_currentPage + 1}');
    final input = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('跳转到页（1–$_pageCount）'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('跳转'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (input == null) return;
    final page = int.tryParse(input);
    if (page == null) return;
    _goToPageClamped(page - 1);
  }

  void _showMoreTools() {
    final isPager = _layoutMode == ReaderLayout.pager;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.format_list_numbered_rounded),
                title: const Text('跳转到指定页'),
                subtitle: Text('共 $_pageCount 页'),
                onTap: () {
                  Navigator.pop(ctx);
                  _promptJumpToPage();
                },
              ),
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
                leading: Icon(isPager
                    ? Icons.view_agenda_outlined
                    : Icons.swap_horiz_rounded),
                title: Text(isPager ? '切换为纵向连续滚动' : '切换为单页翻页（更流畅）'),
                onTap: () {
                  Navigator.pop(ctx);
                  _switchLayout(isPager
                      ? ReaderLayout.scroll
                      : ReaderLayout.pager);
                },
              ),
              ListTile(
                leading: const Icon(Icons.fullscreen_rounded),
                title: const Text('进入沉浸模式（点一下页面恢复工具栏）'),
                onTap: () {
                  Navigator.pop(ctx);
                  if (!_immersive) _toggleImmersive();
                },
              ),
              const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.translate_rounded),
              title: Text(_translationMode ? '退出译文模式' : '译文模式（页面上显示译文）'),
              subtitle: const Text('把整页原文替换成译文，保持原来的排版位置'),
              onTap: () {
                Navigator.pop(ctx);
                _toggleTranslationMode();
              },
            ),
            ListTile(
              leading: const Icon(Icons.settings_rounded),
              title: const Text('翻译源设置'),
              subtitle: Text(widget.repo.translationProvider.label),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        TranslateSettingsScreen(repo: widget.repo),
                  ),
                );
              },
            ),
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
      ),
    );
  }

  void _showOutline() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => const OutlineSheet(),
    );
  }

  /// 原地切换阅读模式：只改 pageLayoutMode，不重新打开 PDF 文件。
  Future<void> _switchLayout(ReaderLayout mode) async {
    if (mode == _layoutMode) return;
    await _saveProgressNow();
    await widget.repo.setLayoutForDoc(widget.doc.id, mode);
    if (!mounted) return;
    setState(() {
      _layoutMode = mode;
      _zoomListenable.value = 1.0;
    });
    // 等引擎应用新布局后重置缩放并对齐当前页，避免翻页偏移
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _engine.isLoaded) {
        _engine.controller.zoomLevel = 1.0;
        _engine.goToPage(_currentPage);
      }
    });
  }

  void _showMenu() {
    final isPager = _layoutMode == ReaderLayout.pager;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.view_agenda_outlined),
                  title: const Text('阅读模式：纵向连续滚动'),
                  subtitle: Text(_pageCount >= kContinuousPageThreshold
                      ? '当前文档 $_pageCount 页，单页模式更省内存、更流畅'
                      : '连续向下滚动翻页'),
                  selected: !isPager,
                  trailing: !isPager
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
                  subtitle: const Text('一次只加载相邻几页，适合大文档'),
                  selected: isPager,
                  trailing: isPager
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    _switchLayout(ReaderLayout.pager);
                  },
                ),
                if (widget.repo.layoutForDoc(widget.doc.id) != null)
                  ListTile(
                    leading: const Icon(Icons.restart_alt_rounded),
                    title: const Text('恢复全局默认阅读模式'),
                    onTap: () async {
                      Navigator.pop(ctx);
                      await widget.repo.setLayoutForDoc(widget.doc.id, null);
                      if (!mounted) return;
                      final next = resolveReaderLayout(
                        global: widget.repo.layout,
                        pageCount: _pageCount,
                      );
                      _switchLayout(next);
                    },
                  ),
                ListTile(
                  leading: const Icon(Icons.settings_outlined),
                  title: const Text('把当前模式设为所有书默认'),
                  onTap: () {
                    widget.repo.setLayout(_layoutMode);
                    Navigator.pop(ctx);
                  },
                ),
                const Divider(height: 16),
                RadioGroup<AppThemeMode>(
                  groupValue: widget.repo.themeMode,
                  onChanged: (v) {
                    if (v != null) widget.repo.setThemeMode(v);
                    setSheetState(() {});
                  },
                  child: Column(
                    children: const [
                      RadioListTile<AppThemeMode>(
                        value: AppThemeMode.system,
                        title: Text('跟随系统'),
                      ),
                      RadioListTile<AppThemeMode>(
                        value: AppThemeMode.light,
                        title: Text('浅色'),
                      ),
                      RadioListTile<AppThemeMode>(
                        value: AppThemeMode.dark,
                        title: Text('深色'),
                      ),
                      RadioListTile<AppThemeMode>(
                        value: AppThemeMode.sepia,
                        title: Text('护眼'),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 24),
                SwitchListTile(
                  value: widget.repo.keepScreenOn,
                  onChanged: (v) {
                    widget.repo.setKeepScreenOn(v);
                    setSheetState(() {});
                  },
                  title: const Text('阅读时保持屏幕常亮'),
                ),
                SwitchListTile(
                  value: widget.repo.autoImmersive,
                  onChanged: (v) {
                    widget.repo.setAutoImmersive(v);
                    setSheetState(() {});
                    _scheduleImmersive();
                  },
                  title: const Text('8 秒无操作自动隐藏工具栏'),
                  subtitle: const Text('开启后点一下页面也会立即进入沉浸'),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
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
