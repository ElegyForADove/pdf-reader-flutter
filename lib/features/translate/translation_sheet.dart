// 翻译结果卡片 + 翻译源设置页

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/data/repository.dart';
import '../../core/theme/m3_tokens.dart';
import '../../core/translate/translate_service.dart';

/// 弹出翻译卡片：自动开始翻译，支持切换目标语言重新翻、复制译文、进入翻译源设置。
Future<void> showTranslationSheet(
  BuildContext context, {
  required AppRepository repo,
  required String sourceText,
  String? sourceLabel,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _TranslationSheet(
      repo: repo,
      sourceText: sourceText,
      sourceLabel: sourceLabel,
    ),
  );
}

class _TranslationSheet extends StatefulWidget {
  const _TranslationSheet({
    required this.repo,
    required this.sourceText,
    this.sourceLabel,
  });

  final AppRepository repo;
  final String sourceText;
  final String? sourceLabel;

  @override
  State<_TranslationSheet> createState() => _TranslationSheetState();
}

class _TranslationSheetState extends State<_TranslationSheet> {
  bool _loading = true;
  String? _result;
  String? _error;
  String _usedProvider = '';
  bool _fromCache = false;
  String? _detectedLang;
  late String _targetLang = widget.repo.targetLang;
  bool _showOriginal = true;
  int _reqId = 0;

  @override
  void initState() {
    super.initState();
    _runTranslate();
  }

  Future<void> _runTranslate() async {
    final myId = ++_reqId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await TranslationService.instance.translate(
        widget.sourceText,
        widget.repo.translationConfig.copyWithTarget(_targetLang),
      );
      if (!mounted || myId != _reqId) return;
      setState(() {
        _loading = false;
        _result = r.translatedText;
        _usedProvider = r.providerLabel;
        _fromCache = r.fromCache;
        _detectedLang = r.detectedLanguage;
      });
    } on TranslationFailure catch (e) {
      if (!mounted || myId != _reqId) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted || myId != _reqId) return;
      setState(() {
        _loading = false;
        _error = '翻译失败：$e';
      });
    }
  }

  Future<void> _changeTarget(String code) async {
    setState(() => _targetLang = code);
    await widget.repo.setTranslationConfig(targetLang: code);
    if (mounted) _runTranslate();
  }

  Future<void> _copy() async {
    final r = _result;
    if (r == null || r.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: r));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('译文已复制'), duration: Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final targetLabel = targetLanguageByCode(_targetLang).label;
    final maxHeight = MediaQuery.of(context).size.height * 0.78;

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(M3Shape.extraLarge),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 8, 4),
              child: Row(
                children: [
                  Icon(Icons.translate_rounded, size: 20, color: scheme.primary),
                  const SizedBox(width: 8),
                  Text('翻译', style: theme.textTheme.titleMedium),
                  const Spacer(),
                  IconButton(
                    tooltip: '翻译源设置',
                    onPressed: () async {
                      final changed = await Navigator.of(context).push<bool>(
                        MaterialPageRoute(
                          builder: (_) =>
                              TranslateSettingsScreen(repo: widget.repo),
                        ),
                      );
                      if (changed == true && mounted) _runTranslate();
                    },
                    icon: const Icon(Icons.settings_rounded, size: 20),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ),
            // 目标语言选择胶囊
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: kTargetLanguages.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final l = kTargetLanguages[i];
                  final selected = l.code == _targetLang;
                  return ChoiceChip(
                    label: Text(l.label),
                    selected: selected,
                    onSelected: selected ? null : (_) => _changeTarget(l.code),
                    visualDensity: VisualDensity.compact,
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(M3Shape.small),
                      onTap: () => setState(() => _showOriginal = !_showOriginal),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Text(
                              '原文（点击${_showOriginal ? '收起' : '展开'}）',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const Spacer(),
                            Icon(
                              _showOriginal
                                  ? Icons.expand_less_rounded
                                  : Icons.expand_more_rounded,
                              size: 18,
                              color: scheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_showOriginal) ...[
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest
                              .withValues(alpha: 0.45),
                          borderRadius:
                              BorderRadius.circular(M3Shape.medium),
                        ),
                        child: SelectableText(
                          widget.sourceText,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Text(
                          '译文 · $targetLabel',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: scheme.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_loading)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Row(
                          children: [
                            const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2.5),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              '正在翻译 ${widget.sourceText.length} 个字符…',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (_error != null)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: scheme.errorContainer,
                              borderRadius: BorderRadius.circular(M3Shape.medium),
                            ),
                            child: Text(
                              _error!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onErrorContainer,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            children: [
                              FilledButton.tonalIcon(
                                onPressed: _runTranslate,
                                icon: const Icon(Icons.refresh_rounded, size: 18),
                                label: const Text('重试'),
                              ),
                              TextButton(
                                onPressed: () async {
                                  final changed =
                                      await Navigator.of(context).push<bool>(
                                    MaterialPageRoute(
                                      builder: (_) => TranslateSettingsScreen(
                                          repo: widget.repo),
                                    ),
                                  );
                                  if (changed == true && mounted) {
                                    _runTranslate();
                                  }
                                },
                                child: const Text('换个翻译源'),
                              ),
                            ],
                          ),
                        ],
                      )
                    else
                      SelectableText(
                        _result ?? '',
                        style: theme.textTheme.bodyLarge?.copyWith(height: 1.55),
                      ),
                    if (!_loading && _error == null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          [
                            _usedProvider,
                            if (_fromCache) '已缓存',
                            if (_detectedLang != null) '源语言: $_detectedLang',
                          ].join(' · '),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.outline,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      onPressed: () => widget.repo.setTranslationConfig(
                        targetLang: _targetLang,
                      ),
                      icon: const Icon(Icons.bookmark_border_rounded, size: 18),
                      label: const Text('记住此目标语言'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: (!_loading && _error == null) ? _copy : null,
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('复制译文'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

extension on TranslationConfig {
  TranslationConfig copyWithTarget(String targetLang) => TranslationConfig(
        provider: provider,
        targetLang: targetLang,
        customBaseUrl: customBaseUrl,
        customModel: customModel,
        customApiKey: customApiKey,
      );
}

// ---------------- 翻译源设置 ----------------

class TranslateSettingsScreen extends StatefulWidget {
  const TranslateSettingsScreen({super.key, required this.repo});

  final AppRepository repo;

  @override
  State<TranslateSettingsScreen> createState() =>
      _TranslateSettingsScreenState();
}

class _TranslateSettingsScreenState extends State<TranslateSettingsScreen> {
  late TranslationProvider _provider = widget.repo.translationProvider;
  late String _targetLang = widget.repo.targetLang;
  late final TextEditingController _baseUrlCtrl =
      TextEditingController(text: widget.repo.customBaseUrl);
  late final TextEditingController _modelCtrl =
      TextEditingController(text: widget.repo.customModel);
  late final TextEditingController _apiKeyCtrl =
      TextEditingController(text: widget.repo.customApiKey);
  bool _obscureKey = true;
  bool _saved = false;
  bool _testing = false;
  Map<String, String>? _testResult;

  @override
  void dispose() {
    _baseUrlCtrl.dispose();
    _modelCtrl.dispose();
    _apiKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await widget.repo.setTranslationConfig(
      provider: _provider,
      targetLang: _targetLang,
      customBaseUrl: _baseUrlCtrl.text.trim(),
      customModel: _modelCtrl.text.trim(),
      customApiKey: _apiKeyCtrl.text.trim(),
    );
    _saved = true;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('翻译设置已保存'), duration: Duration(seconds: 1)),
    );
  }

  Future<void> _runTest() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    final cfg = TranslationConfig(
      provider: _provider,
      targetLang: _targetLang,
      customBaseUrl: _baseUrlCtrl.text.trim(),
      customModel: _modelCtrl.text.trim(),
      customApiKey: _apiKeyCtrl.text.trim(),
    );
    Map<String, String> result;
    try {
      result = await TranslationService.instance.diagnose(cfg);
    } catch (e) {
      result = {'诊断失败': '$e'};
    }
    if (!mounted) return;
    setState(() {
      _testing = false;
      _testResult = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) Navigator.pop(context, _saved);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('翻译设置'),
          actions: [
            TextButton(onPressed: _save, child: const Text('保存')),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 8, 4, 8),
              child: Text('翻译源'),
            ),
            Card(
              elevation: 0,
              margin: EdgeInsets.zero,
              child: RadioGroup<TranslationProvider>(
                groupValue: _provider,
                onChanged: (v) {
                  if (v != null) setState(() => _provider = v);
                },
                child: Column(
                  children: const [
                    RadioListTile<TranslationProvider>(
                      value: TranslationProvider.auto,
                      title: Text('自动（推荐）'),
                      subtitle: Text('免费优先：Bing 翻译为主，不通时自动用 Google 兜底，无需 Key'),
                    ),
                    RadioListTile<TranslationProvider>(
                      value: TranslationProvider.bing,
                      title: Text('Bing 免费翻译'),
                      subtitle: Text('国内一般可直连，无需 Key'),
                    ),
                    RadioListTile<TranslationProvider>(
                      value: TranslationProvider.google,
                      title: Text('Google 免费翻译'),
                      subtitle: Text('需要能访问 Google 的网络环境'),
                    ),
                    RadioListTile<TranslationProvider>(
                      value: TranslationProvider.custom,
                      title: Text('自定义 AI 接口'),
                      subtitle: Text('OpenAI 兼容接口（DeepSeek / 通义 / 自建服务等），效果通常更好'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 8, 4, 8),
              child: Text('默认目标语言'),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final l in kTargetLanguages)
                  ChoiceChip(
                    label: Text(l.label),
                    selected: _targetLang == l.code,
                    onSelected: (_) => setState(() => _targetLang = l.code),
                  ),
              ],
            ),
            if (_provider == TranslationProvider.custom) ...[
              const SizedBox(height: 20),
              Text('自定义接口参数', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              TextField(
                controller: _baseUrlCtrl,
                decoration: const InputDecoration(
                  labelText: '接口地址（Base URL）',
                  hintText: 'https://api.deepseek.com/v1',
                  helperText: '填到 /v1 或完整 /chat/completions 地址均可',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _modelCtrl,
                decoration: const InputDecoration(
                  labelText: '模型名',
                  hintText: 'deepseek-chat / gpt-4o-mini',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _apiKeyCtrl,
                obscureText: _obscureKey,
                decoration: InputDecoration(
                  labelText: 'API Key',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscureKey = !_obscureKey),
                    icon: Icon(_obscureKey
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Key 只保存在本机 App 私有目录的设置文件中，不会上传到除该接口以外的服务器。',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.check_rounded),
              label: const Text('保存设置'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _testing ? null : _runTest,
              icon: _testing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.network_check_rounded),
              label: Text(_testing ? '正在测试…' : '测试翻译源'),
            ),
            if (_testResult != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(M3Shape.medium),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final e in _testResult!.entries)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Text(
                          '${e.key}\n${e.value}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
