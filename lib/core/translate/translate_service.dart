// 翻译服务
//
// 默认走 Bing 网页翻译（无需 Key，国内可直连），失败时自动兜底 Google 免费接口；
// 用户也可在设置里改用任何 OpenAI 兼容的 chat/completions 接口（自带 Key）。
//
// 纯 Dart dart:io 实现，不额外引入 http 插件包。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum TranslationProvider {
  auto,
  bing,
  google,
  custom;

  String get label => switch (this) {
        TranslationProvider.auto => '自动（免费优先）',
        TranslationProvider.bing => 'Bing 免费翻译',
        TranslationProvider.google => 'Google 免费翻译',
        TranslationProvider.custom => '自定义 AI 接口',
      };
}

class TargetLanguage {
  const TargetLanguage(this.code, this.label);

  /// Bing 风格代码（如 zh-Hans）
  final String code;
  final String label;

  /// Google 接口使用的代码
  String get googleCode => switch (code) {
        'zh-Hans' => 'zh-CN',
        'zh-Hant' => 'zh-TW',
        _ => code,
      };
}

const List<TargetLanguage> kTargetLanguages = [
  TargetLanguage('zh-Hans', '简体中文'),
  TargetLanguage('zh-Hant', '繁体中文'),
  TargetLanguage('en', '英语'),
  TargetLanguage('ja', '日语'),
  TargetLanguage('ko', '韩语'),
  TargetLanguage('fr', '法语'),
  TargetLanguage('de', '德语'),
  TargetLanguage('es', '西班牙语'),
  TargetLanguage('ru', '俄语'),
];

TargetLanguage targetLanguageByCode(String code) {
  for (final l in kTargetLanguages) {
    if (l.code == code || l.googleCode == code) return l;
  }
  return kTargetLanguages.first;
}

class TranslationConfig {
  const TranslationConfig({
    required this.provider,
    required this.targetLang,
    this.customBaseUrl = '',
    this.customModel = '',
    this.customApiKey = '',
  });

  final TranslationProvider provider;
  final String targetLang;
  final String customBaseUrl;
  final String customModel;
  final String customApiKey;
}

class TranslationOutcome {
  const TranslationOutcome({
    required this.translatedText,
    required this.providerLabel,
    this.detectedLanguage,
    this.fromCache = false,
  });

  final String translatedText;
  final String providerLabel;
  final String? detectedLanguage;
  final bool fromCache;
}

class TranslationFailure implements Exception {
  const TranslationFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// 把长文本按句子/换行边界切成不超过 [maxLen] 字符的块。
/// 返回的块拼回去（补空格）覆盖全部非空内容，不丢段落。
List<String> splitTextForTranslate(String raw, {int maxLen = 900}) {
  final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
  if (normalized.isEmpty) return const [];
  if (normalized.length <= maxLen) return [normalized];

  // 先按换行或句末标点切分成小片段
  final pieces = <String>[];
  final buffer = StringBuffer();
  for (int i = 0; i < normalized.length; i++) {
    final ch = normalized[i];
    buffer.write(ch);
    final isBoundary = ch == '\n' ||
        ch == '.' ||
        ch == '?' ||
        ch == '!' ||
        ch == '。' ||
        ch == '？' ||
        ch == '！' ||
        ch == '；' ||
        ch == ';';
    if (isBoundary) {
      pieces.add(buffer.toString());
      buffer.clear();
    }
  }
  if (buffer.isNotEmpty) pieces.add(buffer.toString());

  final chunks = <String>[];
  final cur = StringBuffer();
  void flushCur() {
    final s = cur.toString().trim();
    if (s.isNotEmpty) chunks.add(s);
    cur.clear();
  }

  for (final p in pieces) {
    if (p.length > maxLen) {
      // 单个片段仍超长：硬切
      flushCur();
      for (int start = 0; start < p.length; start += maxLen) {
        final end = (start + maxLen).clamp(0, p.length);
        final s = p.substring(start, end).trim();
        if (s.isNotEmpty) chunks.add(s);
      }
      continue;
    }
    if (cur.length + p.length > maxLen && cur.isNotEmpty) {
      flushCur();
    }
    cur.write(p);
  }
  flushCur();
  return chunks;
}

/// 从 Bing 网页翻译 HTML 中提取令牌参数（纯函数，可单测）
@visibleForTesting
({String key, String token, String ig, String iid})? parseBingTokens(String html) {
  final m = RegExp(r'params_AbusePreventionHelper\s*=\s*\[(\d+),"([^"]+)"').firstMatch(html);
  final ig = RegExp(r'IG:"([A-Fa-f0-9]+)"').firstMatch(html)?.group(1);
  final iid = RegExp(r'data-iid="([^"]+)"').firstMatch(html)?.group(1) ?? 'translator.5023';
  if (m == null || ig == null) return null;
  return (key: m.group(1)!, token: m.group(2)!, ig: ig, iid: iid);
}

/// 从 Bing ttranslatev3 响应 JSON 解析译文（纯函数，可单测）
@visibleForTesting
({String text, String? detected}) parseBingResponse(String body) {
  final decoded = jsonDecode(body);
  if (decoded is! List || decoded.isEmpty) {
    throw const TranslationFailure('Bing 翻译返回了无法识别的数据');
  }
  final first = decoded.first;
  if (first is Map) {
    if (first['error'] != null) {
      throw TranslationFailure('Bing 翻译错误：${first['error']}');
    }
    final sc = first['statusCode'];
    if (sc != null && sc != 200) {
      throw TranslationFailure('Bing 返回状态码 $sc');
    }
  }
  if (first is! Map || first['translations'] is! List || (first['translations'] as List).isEmpty) {
    throw const TranslationFailure('Bing 未返回译文');
  }
  final tr = (first['translations'] as List).first;
  if (tr is! Map || tr['text'] is! String) {
    throw const TranslationFailure('Bing 译文格式不正确');
  }
  final dl = first['detectedLanguage'];
  final detected = dl is Map ? dl['language']?.toString() : null;
  return (text: tr['text'] as String, detected: detected);
}

/// 从 Google 免费接口响应解析译文（纯函数，可单测）
@visibleForTesting
String parseGoogleResponse(String body) {
  final decoded = jsonDecode(body);
  if (decoded is! List || decoded.isEmpty || decoded[0] is! List) {
    throw const TranslationFailure('Google 返回格式异常');
  }
  final sb = StringBuffer();
  for (final seg in decoded[0] as List) {
    if (seg is List && seg.isNotEmpty && seg[0] is String) sb.write(seg[0]);
  }
  final out = sb.toString().trim();
  if (out.isEmpty) throw const TranslationFailure('Google 译文为空');
  return out;
}

/// 从 OpenAI chat/completions 响应解析译文（纯函数，可单测）
@visibleForTesting
String parseOpenAiResponse(String body) {
  final j = jsonDecode(body);
  if (j is Map && j['error'] != null) {
    final err = j['error'];
    final msg = err is Map ? err['message'] : err.toString();
    throw TranslationFailure('接口返回错误：$msg');
  }
  if (j is! Map || j['choices'] is! List || (j['choices'] as List).isEmpty) {
    throw const TranslationFailure('接口未返回有效回复');
  }
  final choice = (j['choices'] as List).first;
  final content = choice is Map && choice['message'] is Map
      ? (choice['message'] as Map)['content']
      : null;
  if (content is! String || content.trim().isEmpty) {
    throw const TranslationFailure('接口返回的译文为空');
  }
  return content.trim();
}

class TranslationService {
  TranslationService._();

  String? _bingCookies;

  static final TranslationService instance = TranslationService._();

  static const String _desktopUa =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

  final Map<String, String> _cache = {};
  static const int _maxCacheEntries = 500;

  HttpClient _newClient() {
    final c = HttpClient();
    c.connectionTimeout = const Duration(seconds: 12);
    c.userAgent = _desktopUa;
    return c;
  }

  void clearCache() => _cache.clear();

  Future<TranslationOutcome> translate(
    String text,
    TranslationConfig config,
  ) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) {
      throw const TranslationFailure('没有可翻译的文字');
    }
    if (config.provider == TranslationProvider.custom) {
      if (config.customBaseUrl.trim().isEmpty || config.customApiKey.trim().isEmpty) {
        throw const TranslationFailure('请先在「翻译源设置」里填写接口地址和 API Key');
      }
    }

    final key = '${config.provider.name}|${config.targetLang}|${config.customBaseUrl}|${config.customModel}|$cleaned';
    final hit = _cache[key];
    if (hit != null) {
      return TranslationOutcome(
        translatedText: hit,
        providerLabel: _providerLabel(config),
        fromCache: true,
      );
    }

    // 长文本分块，串行翻译保证上下文顺序与网络稳定
    final chunks = splitTextForTranslate(cleaned);
    if (chunks.isEmpty) throw const TranslationFailure('没有可翻译的文字');

    final parts = <String>[];
    String? detected;
    String usedLabel = _providerLabel(config);

    for (final chunk in chunks) {
      if (config.provider == TranslationProvider.auto) {
        // 自动模式：优先 Bing（原生通道），失败再试 Google
        try {
          final r = await _translateChunkViaNative(chunk, config,
              provider: TranslationProvider.bing);
          parts.add(r.text);
          detected ??= r.detected;
          usedLabel = 'Bing 免费翻译';
        } catch (e) {
          final firstError = e is TranslationFailure ? e.message : '$e';
          try {
            final r = await _translateChunkViaNative(chunk, config,
                provider: TranslationProvider.google);
            parts.add(r.text);
            usedLabel = 'Google 免费翻译（兜底）';
          } on TranslationFailure catch (e2) {
            throw TranslationFailure(
                '免费翻译暂时不可用。Bing：$firstError；Google：${e2.message}。'
                '可在「翻译源设置」切换其他源，或点「测试翻译源」查看详细诊断。');
          }
        }
      } else {
        switch (config.provider) {
          case TranslationProvider.bing:
            final r = await _translateChunkViaNative(chunk, config,
                provider: TranslationProvider.bing);
            parts.add(r.text);
            detected ??= r.detected;
            break;
          case TranslationProvider.google:
            final r = await _translateChunkViaNative(chunk, config,
                provider: TranslationProvider.google);
            parts.add(r.text);
            break;
          case TranslationProvider.custom:
            final r = await _translateChunkViaNative(chunk, config,
                provider: TranslationProvider.custom);
            parts.add(r.text);
            break;
          case TranslationProvider.auto:
            break; // 已在上方处理
        }
      }
    }

    final joined = parts.join('\n\n');
    if (_cache.length >= _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    _cache[key] = joined;
    return TranslationOutcome(
      translatedText: joined,
      providerLabel: usedLabel,
      detectedLanguage: detected,
    );
  }

  String _providerLabel(TranslationConfig c) {
    if (c.provider == TranslationProvider.custom) {
      return '自定义 AI 接口';
    }
    return c.provider.label;
  }

  // ---------------- 原生通道（首选） ----------------

  /// 通过 Android 原生 HttpURLConnection 发起翻译。
  ///
  /// 优先走原生：Dart 的 dart:io HttpClient 在部分设备上与 bing.com 的
  /// 会话校验不兼容（实测同一台设备原生通道成功、Dart 通道失败）。
  /// 原生通道不可用（PlatformException / MissingPluginException）时回退到纯 Dart 实现。
  Future<({String text, String? detected})> _translateChunkViaNative(
    String text,
    TranslationConfig config, {
    required TranslationProvider provider,
  }) async {
    try {
      final raw = await const MethodChannel('pdf_reader/import').invokeMethod<String>(
        'translate',
        {
          'provider': provider.name,
          'text': text,
          'to': config.targetLang,
          'googleTo': targetLanguageByCode(config.targetLang).googleCode,
          'baseUrl': config.customBaseUrl,
          'model': config.customModel,
          'apiKey': config.customApiKey,
          'targetLabel': targetLanguageByCode(config.targetLang).label,
        },
      );
      if (raw == null || raw.isEmpty) {
        throw const TranslationFailure('原生通道返回了空结果');
      }
      return _parseNativePayload(raw, provider);
    } on MissingPluginException {
      // 没有原生实现（例如在桌面上跑）：退回纯 Dart
      return _translateChunkViaDart(text, config, provider: provider);
    } on PlatformException catch (e) {
      throw TranslationFailure(e.message ?? '原生通道请求失败');
    }
  }

  /// 原生侧返回的是服务商的原始响应，这里按不同服务商解析成译文。
  ({String text, String? detected}) _parseNativePayload(
    String raw,
    TranslationProvider provider,
  ) {
    switch (provider) {
      case TranslationProvider.bing:
        return parseBingResponse(raw);
      case TranslationProvider.google:
        return (text: parseGoogleResponse(raw), detected: null);
      case TranslationProvider.custom:
        return (text: parseOpenAiResponse(raw), detected: null);
      case TranslationProvider.auto:
        return (text: raw, detected: null);
    }
  }

  /// 纯 Dart 兜底实现（原生通道不可用时使用）
  Future<({String text, String? detected})> _translateChunkViaDart(
    String text,
    TranslationConfig config, {
    required TranslationProvider provider,
  }) async {
    switch (provider) {
      case TranslationProvider.bing:
        return _translateWithBing(text, config.targetLang);
      case TranslationProvider.google:
        return (
          text: await _translateWithGoogle(
              text, targetLanguageByCode(config.targetLang).googleCode),
          detected: null,
        );
      case TranslationProvider.custom:
        return (text: await _translateWithCustom(text, config), detected: null);
      case TranslationProvider.auto:
        return _translateWithBing(text, config.targetLang);
    }
  }

  /// 诊断用：返回各翻译源当前的可用性，用于「测试翻译源」按钮。
  Future<Map<String, String>> diagnose(TranslationConfig config) async {
    final probe = 'Hello world';
    final out = <String, String>{};
    for (final p in [
      TranslationProvider.bing,
      TranslationProvider.google,
    ]) {
      try {
        final r = await _translateChunkViaNative(probe, config, provider: p);
        out[p.label] = '✅ 正常：${r.text.trim()}';
      } on TranslationFailure catch (e) {
        out[p.label] = '❌ 失败：${e.message}';
      } catch (e) {
        out[p.label] = '❌ 异常：$e';
      }
    }
    if (config.provider == TranslationProvider.custom &&
        config.customBaseUrl.isNotEmpty &&
        config.customApiKey.isNotEmpty) {
      try {
        final r = await _translateChunkViaNative(
            probe, config, provider: TranslationProvider.custom);
        out['自定义 AI 接口'] = '✅ 正常：${r.text.trim()}';
      } on TranslationFailure catch (e) {
        out['自定义 AI 接口'] = '❌ 失败：${e.message}';
      } catch (e) {
        out['自定义 AI 接口'] = '❌ 异常：$e';
      }
    }
    return out;
  }

  // ---------------- Bing ----------------

  ({String key, String token, String ig, String iid})? _bingTokens;

  Future<({String key, String token, String ig, String iid})> _fetchBingTokens({bool forceRefresh = false}) async {
    if (!forceRefresh && _bingTokens != null) return _bingTokens!;
    final client = _newClient();
    try {
      final req = await client.getUrl(Uri.parse('https://www.bing.com/translator')).timeout(const Duration(seconds: 12));
      req.headers.set('Accept-Language', 'en-US,en;q=0.9');
      final res = await req.close().timeout(const Duration(seconds: 12));
      final cookies = <String>[];
      for (final c in res.cookies) {
        cookies.add('${c.name}=${c.value}');
      }
      _bingCookies = cookies.join('; ');
      final body = await _readAll(res);
      if (res.statusCode != 200) {
        throw TranslationFailure('Bing 网页连接失败（HTTP ${res.statusCode}）');
      }
      final tokens = parseBingTokens(body);
      if (tokens == null) {
        throw const TranslationFailure('无法获取 Bing 翻译令牌（可能被临时限流）');
      }
      _bingTokens = tokens;
      return tokens;
    } on TimeoutException {
      throw const TranslationFailure('连接 Bing 超时');
    } finally {
      client.close(force: true);
    }
  }

  Future<({String text, String? detected})> _translateWithBing(String text, String toLang, {bool retried = false}) async {
    final t = await _fetchBingTokens(forceRefresh: retried);
    final client = _newClient();
    try {
      final uri = Uri.parse('https://www.bing.com/ttranslatev3?isVertical=1&&IG=${t.ig}&IID=${t.iid}');
      final req = await client.postUrl(uri).timeout(const Duration(seconds: 15));
      req.headers.set(HttpHeaders.contentTypeHeader, 'application/x-www-form-urlencoded');
      req.headers.set(HttpHeaders.refererHeader, 'https://www.bing.com/translator');
      req.headers.set('Origin', 'https://www.bing.com');
      if (_bingCookies != null && _bingCookies!.isNotEmpty) {
        req.headers.set(HttpHeaders.cookieHeader, _bingCookies!);
      }
      req.add(utf8.encode(Uri(
        queryParameters: {
          'fromLang': 'auto-detect',
          'text': text,
          'to': toLang,
          'token': t.token,
          'key': t.key,
          'tryFetchingGenderDebiasedTranslations': 'true',
        },
      ).query));
      final res = await req.close().timeout(const Duration(seconds: 15));
      final body = await _readAll(res);
      if (res.statusCode != 200) {
        throw TranslationFailure('Bing 翻译请求失败（HTTP ${res.statusCode}）');
      }
      return parseBingResponse(body);
    } on TranslationFailure {
      // 令牌可能过期：清掉缓存令牌并重试一次
      if (!retried) {
        _bingTokens = null;
        return _translateWithBing(text, toLang, retried: true);
      }
      rethrow;
    } on TimeoutException {
      throw const TranslationFailure('Bing 翻译超时，请检查网络');
    } catch (e) {
      if (e is TranslationFailure) rethrow;
      if (!retried) {
        _bingTokens = null;
        return _translateWithBing(text, toLang, retried: true);
      }
      throw TranslationFailure('Bing 翻译出错：$e');
    } finally {
      client.close(force: true);
    }
  }

  // ---------------- Google 免费兜底 ----------------

  Future<String> _translateWithGoogle(String text, String googleToCode) async {
    final client = _newClient();
    try {
      final q = Uri.encodeComponent(text);
      final uri = Uri.parse(
        'https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=$googleToCode&dt=t&q=$q',
      );
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 12));
      final res = await req.close().timeout(const Duration(seconds: 12));
      final body = await _readAll(res);
      if (res.statusCode != 200) {
        throw TranslationFailure('Google HTTP ${res.statusCode}');
      }
      final decoded = jsonDecode(body);
      if (decoded is! List || decoded.isEmpty || decoded[0] is! List) {
        throw const TranslationFailure('Google 返回格式异常');
      }
      final sb = StringBuffer();
      for (final seg in decoded[0] as List) {
        if (seg is List && seg.isNotEmpty && seg[0] is String) sb.write(seg[0]);
      }
      final out = sb.toString().trim();
      if (out.isEmpty) throw const TranslationFailure('Google 译文为空');
      return out;
    } on TimeoutException {
      throw const TranslationFailure('Google 连接超时');
    } on TranslationFailure {
      rethrow;
    } catch (e) {
      throw TranslationFailure('Google 不可用');
    } finally {
      client.close(force: true);
    }
  }

  // ---------------- 自定义 OpenAI 兼容接口 ----------------

  Future<String> _translateWithCustom(String text, TranslationConfig config) async {
    var base = config.customBaseUrl.trim();
    if (base.endsWith('/')) base = base.substring(0, base.length - 1);
    final uri = base.endsWith('/chat/completions')
        ? Uri.parse(base)
        : Uri.parse('$base/chat/completions');
    final targetLabel = targetLanguageByCode(config.targetLang).label;
    final model = config.customModel.trim().isEmpty ? 'gpt-4o-mini' : config.customModel.trim();

    final payload = jsonEncode({
      'model': model,
      'temperature': 0.2,
      'messages': [
        {
          'role': 'system',
          'content': '你是一名专业翻译。请把用户发来的文字准确、通顺地翻译成$targetLabel，只输出译文本身，不要解释、不要加引号或标题。',
        },
        {'role': 'user', 'content': text},
      ],
    });

    final client = _newClient();
    try {
      final req = await client.postUrl(uri).timeout(const Duration(seconds: 45));
      req.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${config.customApiKey.trim()}');
      req.add(utf8.encode(payload));
      final res = await req.close().timeout(const Duration(seconds: 45));
      final body = await _readAll(res);
      if (res.statusCode != 200) {
        String detail = body.length > 200 ? body.substring(0, 200) : body;
        try {
          final j = jsonDecode(body);
          if (j is Map && j['error'] is Map) detail = j['error']['message']?.toString() ?? detail;
        } catch (_) {}
        throw TranslationFailure('HTTP ${res.statusCode}：$detail');
      }
      return parseOpenAiResponse(body);
    } on TimeoutException {
      throw const TranslationFailure('自定义接口响应超时（45 秒）');
    } on TranslationFailure {
      rethrow;
    } catch (e) {
      throw TranslationFailure('自定义接口请求失败：$e');
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _readAll(HttpClientResponse res) async {
    final sb = StringBuffer();
    await for (final chunk in res.transform(utf8.decoder)) {
      sb.write(chunk);
    }
    return sb.toString();
  }
}
