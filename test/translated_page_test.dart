import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_reader/core/translate/page_text_layout.dart';
import 'package:pdf_reader/core/translate/translated_page.dart';

void main() {
  group('maskOutTextBlocks 抹掉原文区域', () {
    test('文字区域被填成白色，其余保持不变', () {
      const w = 100, h = 100;
      // 初始化成红色
      final px = Uint8List(w * h * 4);
      for (var i = 0; i < w * h; i++) {
        px[i * 4] = 255;
        px[i * 4 + 1] = 0;
        px[i * 4 + 2] = 0;
        px[i * 4 + 3] = 255;
      }

      final out = maskOutTextBlocks(
        px,
        w,
        h,
        100, // pageWidth
        100, // pageHeight
        [
          TextLineBox(
            text: 'abc',
            left: 10,
            top: 10,
            width: 40,
            height: 20,
            fontSize: 12,
          ),
        ],
      );

      // 区域内应是白色
      final inside = ((15 * w) + 15) * 4;
      expect(out[inside], 255);
      expect(out[inside + 1], 255);
      expect(out[inside + 2], 255);

      // 区域外应仍是红色
      final outside = ((80 * w) + 80) * 4;
      expect(out[outside], 255);
      expect(out[outside + 1], 0, reason: '区域外不应被改动');
    });

    test('页面尺寸为 0 时原样返回（不崩）', () {
      final px = Uint8List(4 * 4 * 4);
      final out = maskOutTextBlocks(px, 4, 4, 0, 0, const []);
      expect(out.length, px.length);
    });
  });

  group('buildTranslatedSpans 译文绘制指令', () {
    test('按原坐标生成译文 span', () {
      final page = TranslatedPage(
        lines: [
          TextLineBox(
            text: 'Hello',
            left: 10,
            top: 20,
            width: 100,
            height: 12,
            fontSize: 10,
          ),
        ],
        translatedLines: ['你好'],
        pageWidth: 200,
        pageHeight: 400,
      );
      final spans = buildTranslatedSpans(page, 400, 800);
      expect(spans.length, 1);
      expect(spans.first.text, '你好');
      // 坐标按比例映射：10/200*400 = 20
      expect(spans.first.left, closeTo(20, 0.01));
      expect(spans.first.top, closeTo(40, 0.01));
    });

    test('译文过长会自动折行', () {
      final page = TranslatedPage(
        lines: [
          TextLineBox(
            text: 'x',
            left: 0,
            top: 0,
            width: 50,
            height: 12,
            fontSize: 10,
          ),
        ],
        translatedLines: ['这是一句很长的中文译文需要折行显示才可以放得下'],
        pageWidth: 100,
        pageHeight: 100,
      );
      final spans = buildTranslatedSpans(page, 100, 100);
      expect(spans.length, greaterThan(1));
    });

    test('空译文不生成 span', () {
      final page = TranslatedPage(
        lines: [
          TextLineBox(
            text: 'x',
            left: 0,
            top: 0,
            width: 50,
            height: 12,
            fontSize: 10,
          ),
        ],
        translatedLines: ['  '],
        pageWidth: 100,
        pageHeight: 100,
      );
      expect(buildTranslatedSpans(page, 100, 100), isEmpty);
    });
  });
}
