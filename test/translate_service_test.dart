import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_reader/core/translate/translate_service.dart';

void main() {
  group('splitTextForTranslate 长文本分块', () {
    test('短文本不切块', () {
      expect(splitTextForTranslate('Hello world.'), ['Hello world.']);
    });

    test('空文本返回空列表', () {
      expect(splitTextForTranslate('   \n  '), isEmpty);
    });

    test('长文本按边界切块且每块不超过 maxLen，且不丢字', () {
      final sentence = 'This is a test sentence. ';
      final text = sentence * 200; // 约 5400 字符
      final chunks = splitTextForTranslate(text, maxLen: 1000);
      expect(chunks.length, greaterThan(1));
      for (final c in chunks) {
        expect(c.length, lessThanOrEqualTo(1000));
      }
      expect(chunks.join(' ').replaceAll(RegExp(r'\s+'), ''), text.replaceAll(RegExp(r'\s+'), ''));
    });

    test('单个超长无标点串会被硬切', () {
      final s = 'a' * 300;
      final chunks = splitTextForTranslate(s, maxLen: 100);
      expect(chunks.length, 3);
      expect(chunks.join(), s);
    });
  });

  group('解析函数', () {
    test('parseBingTokens 能提取页面里的令牌', () {
      const html = '''
        <div data-iid="translator.5023"></div>
        <script>var IG:"CEBECCC1DCF846A092F7A2AF1E17191E"; params_AbusePreventionHelper = [1730000000000,"AbCdEf123456",3600000];</script>
      ''';
      final t = parseBingTokens(html);
      expect(t, isNotNull);
      expect(t!.key, '1730000000000');
      expect(t.token, 'AbCdEf123456');
      expect(t.ig, 'CEBECCC1DCF846A092F7A2AF1E17191E');
      expect(t.iid, 'translator.5023');
    });

    test('parseBingTokens 缺参数时返回 null', () {
      expect(parseBingTokens('<html>blocked</html>'), isNull);
    });

    test('parseBingResponse 解析正常译文和源语言', () {
      const body =
          '[{"translations":[{"text":"你好世界","to":"zh-Hans"}],"detectedLanguage":{"language":"en"}}]';
      final r = parseBingResponse(body);
      expect(r.text, '你好世界');
      expect(r.detected, 'en');
    });

    test('parseBingResponse 遇到限流错误抛出 TranslationFailure', () {
      expect(
        () => parseBingResponse('[{"statusCode":429,"error":"Too Many Requests"}]'),
        throwsA(isA<TranslationFailure>()),
      );
    });

    test('parseOpenAiResponse 提取 choices[0].message.content', () {
      const body =
          '{"choices":[{"message":{"role":"assistant","content":"你好"}}]}';
      expect(parseOpenAiResponse(body), '你好');
    });

    test('parseOpenAiResponse 接口报错时抛出带信息的异常', () {
      const body = '{"error":{"message":"Invalid API key"}}';
      expect(() => parseOpenAiResponse(body), throwsA(isA<TranslationFailure>()));
    });

    test('parseGoogleResponse 解析原生通道返回的 Google 响应', () {
      const body = '[[["你好世界","Hello world",null,null,10]],null,"en"]';
      expect(parseGoogleResponse(body), '你好世界');
    });

    test('原生通道真实响应能被 parseBingResponse 正确解析', () {
      // 取自原生 HttpBridge 实测返回的原始报文
      const body = '[{"translations":[{"text":"你好，世界，这是一个PDF阅读器。",'
          '"to":"zh-Hans","transliteration":{"text":"Nǐ hǎo","script":"Latn"}}],'
          '"usedLLM":true,"detectedLanguage":{"language":"en"}}]';
      final r = parseBingResponse(body);
      expect(r.text, '你好，世界，这是一个PDF阅读器。');
      expect(r.detected, 'en');
    });
  });
}
