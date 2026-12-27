// 翻译源设置页
//
// 译文直接显示在 PDF 页面上（见 translated_page_view.dart / translated_page_area.dart），
// 这里只负责「用哪个源翻译、翻译成什么语言」的设置。

import 'package:flutter/material.dart';

import '../../core/data/repository.dart';
import '../../core/theme/m3_tokens.dart';
import '../../core/translate/translate_service.dart';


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
