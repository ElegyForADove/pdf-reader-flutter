// 本地持久化
//
// 用 JSON 文件而非 SQLite：结构简单、无原生依赖、便于调试。
// 数据量级（文档/批注/书签）在千条以内，JSON 完全够用。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'models.dart';
import '../translate/translate_service.dart';

/// 持久化仓库
class AppRepository extends ChangeNotifier {
  AppRepository();

  late Directory _dir;
  final Map<String, PdfDoc> _docs = {};
  final Map<String, List<Annotation>> _annotations = {};
  bool _loaded = false;

  // ---------- 设置 ----------
  AppThemeMode _themeMode = AppThemeMode.system;
  ReaderLayout _layout = ReaderLayout.scroll;
  bool _keepScreenOn = true;
  bool _autoImmersive = true;
  double _pageSpacing = 16;
  bool _showPageNumber = true;

  /// 按文档记忆的阅读模式覆盖（页数多时可单独切单页而不改全局偏好）
  final Map<String, String> _layoutByDoc = {};

  // ---------- 翻译设置 ----------
  TranslationProvider _translationProvider = TranslationProvider.auto;
  String _targetLang = 'zh-Hans';
  String _customBaseUrl = '';
  String _customModel = 'gpt-4o-mini';
  String _customApiKey = '';

  TranslationProvider get translationProvider => _translationProvider;
  String get targetLang => _targetLang;
  String get customBaseUrl => _customBaseUrl;
  String get customModel => _customModel;
  String get customApiKey => _customApiKey;

  TranslationConfig get translationConfig => TranslationConfig(
        provider: _translationProvider,
        targetLang: _targetLang,
        customBaseUrl: _customBaseUrl,
        customModel: _customModel,
        customApiKey: _customApiKey,
      );

  Future<void> setTranslationConfig({
    TranslationProvider? provider,
    String? targetLang,
    String? customBaseUrl,
    String? customModel,
    String? customApiKey,
  }) async {
    if (provider != null) _translationProvider = provider;
    if (targetLang != null) _targetLang = targetLang;
    if (customBaseUrl != null) _customBaseUrl = customBaseUrl;
    if (customModel != null) _customModel = customModel;
    if (customApiKey != null) _customApiKey = customApiKey;
    await _writeJson('settings.json', _settingsJson());
    notifyListeners();
  }

  AppThemeMode get themeMode => _themeMode;
  ReaderLayout get layout => _layout;
  bool get keepScreenOn => _keepScreenOn;
  bool get autoImmersive => _autoImmersive;
  double get pageSpacing => _pageSpacing;
  bool get showPageNumber => _showPageNumber;

  // ---------- 生命周期 ----------

  Future<void> load() async {
    if (_loaded) return;
    final base = await getApplicationDocumentsDirectory();
    _dir = Directory('${base.path}/pdf_reader');
    if (!_dir.existsSync()) _dir.createSync(recursive: true);

    _loadSettings();
    await _loadDocs();
    await _loadAnnotations();
    _loaded = true;
    notifyListeners();
  }

  // ---------- 文档 ----------

  List<PdfDoc> get docs {
    final list = _docs.values.toList();
    list.sort((a, b) {
      final ao = a.lastOpenedAt ?? a.addedAt;
      final bo = b.lastOpenedAt ?? b.addedAt;
      return bo.compareTo(ao);
    });
    return list;
  }

  PdfDoc? doc(String id) => _docs[id];

  Future<void> upsertDoc(PdfDoc doc) async {
    _docs[doc.id] = doc;
    await _writeJson('docs.json', _docs.values.map((d) => d.toJson()).toList());
    notifyListeners();
  }

  /// 仅回填总页数，不改动 lastPage / lastOpenedAt
  Future<void> updatePageCount(String docId, int pageCount) async {
    final d = _docs[docId];
    if (d == null || pageCount <= 0 || d.pageCount == pageCount) return;
    _docs[docId] = d.copyWith(pageCount: pageCount);
    await _writeJson('docs.json', _docs.values.map((e) => e.toJson()).toList());
    notifyListeners();
  }

  Future<void> updateProgress(
    String docId, {
    int? page,
    int? pageCount,
    double? offset,
    double? zoom,
    bool notify = true,
  }) async {
    final d = _docs[docId];
    if (d == null) return;
    if (d.lastPage == page &&
        (pageCount == null || d.pageCount == pageCount) &&
        offset == null &&
        zoom == null) {
      return; // 页码未变，不写盘
    }
    _docs[docId] = d.copyWith(
      lastPage: page,
      pageCount: pageCount,
      lastOffset: offset,
      lastZoom: zoom,
      lastOpenedAt: DateTime.now(),
    );
    await _writeJson('docs.json', _docs.values.map((e) => e.toJson()).toList());
    if (notify) notifyListeners();
  }

  Future<void> toggleFavorite(String docId) async {
    final d = _docs[docId];
    if (d == null) return;
    _docs[docId] = d.copyWith(isFavorite: !d.isFavorite);
    await _writeJson('docs.json', _docs.values.map((e) => e.toJson()).toList());
    notifyListeners();
  }

  Future<void> removeDoc(String docId) async {
    _docs.remove(docId);
    _annotations.remove(docId);
    await _writeJson('docs.json', _docs.values.map((d) => d.toJson()).toList());
    await _writeJson(
      'annotations.json',
      _annotations.entries
          .map((e) => {
                'docId': e.key,
                'items': e.value.map((a) => a.toJson()).toList(),
              })
          .toList(),
    );
    notifyListeners();
  }

  // ---------- 批注 ----------

  List<Annotation> annotationsOf(String docId) =>
      _annotations[docId] ?? const [];

  List<Annotation> annotationsOnPage(String docId, int pageIndex) =>
      annotationsOf(docId).where((a) => a.pageIndex == pageIndex).toList();

  Future<void> addAnnotation(Annotation a) async {
    _annotations.putIfAbsent(a.docId, () => []).add(a);
    await _persistAnnotations();
    notifyListeners();
  }

  Future<void> updateAnnotation(Annotation a) async {
    final list = _annotations[a.docId];
    if (list == null) return;
    final i = list.indexWhere((e) => e.id == a.id);
    if (i < 0) return;
    list[i] = a.copyWith(updatedAt: DateTime.now());
    await _persistAnnotations();
    notifyListeners();
  }

  Future<void> removeAnnotation(String docId, String id) async {
    _annotations[docId]?.removeWhere((a) => a.id == id);
    await _persistAnnotations();
    notifyListeners();
  }

  Future<void> clearAnnotations(String docId) async {
    _annotations.remove(docId);
    await _persistAnnotations();
    notifyListeners();
  }

  // ---------- 设置 ----------

  Future<void> setThemeMode(AppThemeMode m) async {
    _themeMode = m;
    await _writeJson('settings.json', _settingsJson());
    notifyListeners();
  }

  Future<void> setLayout(ReaderLayout l) async {
    _layout = l;
    await _writeJson('settings.json', _settingsJson());
    notifyListeners();
  }

  Future<void> setKeepScreenOn(bool v) async {
    _keepScreenOn = v;
    await _writeJson('settings.json', _settingsJson());
    notifyListeners();
  }

  Future<void> setAutoImmersive(bool v) async {
    _autoImmersive = v;
    await _writeJson('settings.json', _settingsJson());
    notifyListeners();
  }

  Future<void> setPageSpacing(double v) async {
    _pageSpacing = v;
    await _writeJson('settings.json', _settingsJson());
    notifyListeners();
  }

  /// 某文档的按书阅读模式覆盖（null 表示跟随全局默认）
  ReaderLayout? layoutForDoc(String docId) {
    final name = _layoutByDoc[docId];
    if (name == null) return null;
    for (final v in ReaderLayout.values) {
      if (v.name == name) return v;
    }
    return null;
  }

  Future<void> setLayoutForDoc(String docId, ReaderLayout? layout) async {
    if (layout == null) {
      _layoutByDoc.remove(docId);
    } else {
      _layoutByDoc[docId] = layout.name;
    }
    await _writeJson('settings.json', _settingsJson());
  }

  Map<String, dynamic> _settingsJson() => {
        'themeMode': _themeMode.name,
        'layout': _layout.name,
        'keepScreenOn': _keepScreenOn,
        'autoImmersive': _autoImmersive,
        'pageSpacing': _pageSpacing,
        'showPageNumber': _showPageNumber,
        'layoutByDoc': _layoutByDoc,
        'translationProvider': _translationProvider.name,
        'targetLang': _targetLang,
        'customBaseUrl': _customBaseUrl,
        'customModel': _customModel,
        'customApiKey': _customApiKey,
      };

  void _loadSettings() {
    final f = File('${_dir.path}/settings.json');
    if (!f.existsSync()) return;
    try {
      final j = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      _themeMode = AppThemeMode.values.firstWhere(
        (e) => e.name == j['themeMode'],
        orElse: () => AppThemeMode.system,
      );
      _layout = ReaderLayout.values.firstWhere(
        (e) => e.name == j['layout'],
        orElse: () => ReaderLayout.scroll,
      );
      _keepScreenOn = j['keepScreenOn'] as bool? ?? true;
      _autoImmersive = j['autoImmersive'] as bool? ?? true;
      _pageSpacing = (j['pageSpacing'] as num?)?.toDouble() ?? 16;
      _showPageNumber = j['showPageNumber'] as bool? ?? true;
      final m = j['layoutByDoc'] as Map<String, dynamic>?;
      if (m != null) {
        _layoutByDoc
          ..clear()
          ..addAll(m.map((k, v) => MapEntry(k, v.toString())));
      }
      final tp = j['translationProvider'] as String?;
      if (tp != null) {
        for (final v in TranslationProvider.values) {
          if (v.name == tp) _translationProvider = v;
        }
      }
      _targetLang = j['targetLang'] as String? ?? 'zh-Hans';
      _customBaseUrl = j['customBaseUrl'] as String? ?? '';
      _customModel = j['customModel'] as String? ?? 'gpt-4o-mini';
      _customApiKey = j['customApiKey'] as String? ?? '';
    } catch (_) {
      // 设置损坏时用默认值，不阻断启动
    }
  }

  Future<void> _loadDocs() async {
    final f = File('${_dir.path}/docs.json');
    if (!f.existsSync()) return;
    try {
      final list = jsonDecode(f.readAsStringSync()) as List;
      for (final e in list) {
        final d = PdfDoc.fromJson(e as Map<String, dynamic>);
        _docs[d.id] = d;
      }
    } catch (_) {}
  }

  Future<void> _loadAnnotations() async {
    final f = File('${_dir.path}/annotations.json');
    if (!f.existsSync()) return;
    try {
      final list = jsonDecode(f.readAsStringSync()) as List;
      for (final e in list) {
        final m = e as Map<String, dynamic>;
        final docId = m['docId'] as String;
        final items = (m['items'] as List)
            .map((a) => Annotation.fromJson(a as Map<String, dynamic>))
            .toList();
        _annotations[docId] = items;
      }
    } catch (_) {}
  }

  Future<void> _persistAnnotations() async {
    await _writeJson(
      'annotations.json',
      _annotations.entries
          .map((e) => {
                'docId': e.key,
                'items': e.value.map((a) => a.toJson()).toList(),
              })
          .toList(),
    );
  }

  Future<void> _writeTail = Future<void>.value();

  /// 串行写入队列：避免并发的 _writeJson 同时写同一个 .tmp 文件互相踩踏
  Future<void> _writeJson(String name, Object data) {
    final snapshot = jsonEncode(data);
    final next = _writeTail.then((_) => _writeJsonNow(name, snapshot));
    _writeTail = next.catchError((Object _) {});
    return next;
  }

  Future<void> _writeJsonNow(String name, String json) async {
    try {
      final f = File('${_dir.path}/$name');
      // 先写临时文件再改名，避免写一半崩溃导致文件损坏
      final tmp = File('${_dir.path}/$name.tmp');
      await tmp.writeAsString(json, flush: true);
      if (f.existsSync()) f.deleteSync();
      await tmp.rename(f.path);
    } catch (e) {
      debugPrint('写入 $name 失败: $e');
    }
  }
}
