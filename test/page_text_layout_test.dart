import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_reader/core/translate/page_text_layout.dart';

TextLineBox line(
  String text, {
  double left = 0,
  double top = 0,
  double width = 100,
  double height = 12,
  double fontSize = 12,
}) =>
    TextLineBox(
      text: text,
      left: left,
      top: top,
      width: width,
      height: height,
      fontSize: fontSize,
    );

void main() {
  group('groupIntoParagraphs 段落分组', () {
    test('空输入返回空列表', () {
      expect(groupIntoParagraphs(const []), isEmpty);
    });

    test('垂直间距大的两行分成两段', () {
      final paras = groupIntoParagraphs([
        line('第一段第一行', top: 0),
        line('第一段第二行', top: 14),
        line('第二段第一行', top: 100),
      ]);
      expect(paras.length, 2);
      expect(paras[0].lines.length, 2);
      expect(paras[1].lines.length, 1);
      expect(paras[0].text, contains('第一段第一行'));
    });

    test('同一行的左右碎片会合并成一行', () {
      final paras = groupIntoParagraphs([
        line('Hello', left: 10, top: 0, width: 40),
        line('world', left: 52, top: 0, width: 40),
      ]);
      expect(paras.length, 1);
      expect(paras[0].lines.length, 1);
      expect(paras[0].lines.first.text, 'Hello world');
    });

    test('缩进明显的行会另起一段', () {
      final paras = groupIntoParagraphs([
        line('正文行', left: 0, top: 0),
        line('缩进的行', left: 40, top: 14),
      ]);
      expect(paras.length, 2);
    });
  });

  group('reflowTranslationToLines 译文按行回填', () {
    test('行数相同则每行都有内容', () {
      final lines = [line('原文第一行'), line('原文第二行')];
      final out = reflowTranslationToLines('译文第一行，译文第二行。', lines);
      expect(out.length, 2);
      expect(out[0].isNotEmpty, isTrue);
      expect(out[1].isNotEmpty, isTrue);
      // 顺序保持：译文第一行应包含前半段
      expect(out[0].contains('译文第一行'), isTrue);
    });

    test('译文整体被分配完，不丢字', () {
      final lines = [line('a' * 10), line('b' * 10), line('c' * 10)];
      final out = reflowTranslationToLines('一二三四五六七八九十', lines);
      expect(out.length, 3);
      final joined = out.join();
      for (final ch in '一二三四五六七八九十'.split('')) {
        expect(joined.contains(ch), isTrue, reason: '缺少字符 $ch');
      }
    });

    test('空译文返回空行', () {
      final out = reflowTranslationToLines('   ', [line('a'), line('b')]);
      expect(out, ['', '']);
    });

    test('单行时整段译文都归到这一行', () {
      final out = reflowTranslationToLines('整段译文内容', [line('x')]);
      expect(out.length, 1);
      expect(out[0], '整段译文内容');
    });
  });
}
