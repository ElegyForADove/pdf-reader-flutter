// 设计令牌的单元测试
//
// 验证 M3 Expressive 的关键数值与官方源码一致，
// 防止后续改动破坏设计规范。

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_reader/core/theme/m3_colors.dart';
import 'package:pdf_reader/core/theme/m3_tokens.dart';

void main() {
  group('Expressive 形状（对照 ShapeTokens.kt）', () {
    test('标准形状尺度正确', () {
      expect(M3Shape.none, 0.0);
      expect(M3Shape.extraSmall, 4.0);
      expect(M3Shape.small, 8.0);
      expect(M3Shape.medium, 12.0);
      expect(M3Shape.large, 16.0);
      expect(M3Shape.extraLarge, 28.0);
      expect(M3Shape.extraExtraLarge, 48.0);
    });

    test('Increased 变体（Expressive 特有）正确', () {
      expect(M3Shape.largeIncreased, 20.0);
      expect(M3Shape.extraLargeIncreased, 32.0);
    });

    test('形状单调递增', () {
      final sizes = [
        M3Shape.extraSmall,
        M3Shape.small,
        M3Shape.medium,
        M3Shape.large,
        M3Shape.largeIncreased,
        M3Shape.extraLarge,
        M3Shape.extraLargeIncreased,
        M3Shape.extraExtraLarge,
      ];
      for (var i = 1; i < sizes.length; i++) {
        expect(sizes[i], greaterThan(sizes[i - 1]),
            reason: '形状尺度应严格递增');
      }
    });
  });

  group('Expressive 动效（对照 ExpressiveMotionTokens.kt）', () {
    test('弹簧参数与官方一致', () {
      expect(M3Spring.defaultSpatialDamping, 0.8);
      expect(M3Spring.defaultSpatialStiffness, 380.0);
      expect(M3Spring.fastSpatialDamping, 0.6);
      expect(M3Spring.fastSpatialStiffness, 800.0);
      expect(M3Spring.slowSpatialDamping, 0.8);
      expect(M3Spring.slowSpatialStiffness, 200.0);
      expect(M3Spring.defaultEffectsDamping, 1.0);
      expect(M3Spring.defaultEffectsStiffness, 1600.0);
      expect(M3Spring.fastEffectsDamping, 1.0);
      expect(M3Spring.fastEffectsStiffness, 3800.0);
      expect(M3Spring.slowEffectsDamping, 1.0);
      expect(M3Spring.slowEffectsStiffness, 800.0);
    });

    test('spatial 有回弹，effects 无回弹', () {
      // damping < 1 → 过冲；damping == 1 → 无过冲
      expect(M3Spring.defaultSpatialDamping, lessThan(1.0));
      expect(M3Spring.fastSpatialDamping, lessThan(1.0));
      expect(M3Spring.slowSpatialDamping, lessThan(1.0));
      expect(M3Spring.defaultEffectsDamping, 1.0);
      expect(M3Spring.fastEffectsDamping, 1.0);
      expect(M3Spring.slowEffectsDamping, 1.0);
    });

    test('Cubic 曲线端点正确', () {
      const c = M3Motion.spatialDefault;
      expect(c.transform(0.0), closeTo(0.0, 1e-6));
      expect(c.transform(1.0), closeTo(1.0, 1e-6));
      // spatialDefault 为带回弹曲线（终点控制点 y=1.15），中段允许过冲 > 1.0
      expect(c.transform(0.5), inInclusiveRange(0.0, 1.2));
    });
  });

  group('加载指示器（对照 LoadingIndicator.kt）', () {
    test('尺寸与时序正确', () {
      expect(M3Loader.containerSize, 48.0);
      expect(M3Loader.indicatorSize, 38.0);
      expect(M3Loader.morphInterval, const Duration(milliseconds: 650));
      expect(M3Loader.rotationPeriod, const Duration(milliseconds: 4666));
    });

    test('默认 7 个形状', () {
      expect(M3Loader.shapeNames.length, 7);
      expect(M3Loader.shapeNames.first, 'SoftBurst');
      expect(M3Loader.shapeNames.last, 'Oval');
    });
  });

  group('tonal palette（对照 ColorScheme.kt）', () {
    test('关键 tone 值正确', () {
      expect(TonalPalette.tone40, const Color(0xFF1F2ABA));
      expect(TonalPalette.tone60, const Color(0xFF4C6FFF));
      expect(TonalPalette.tone80, const Color(0xFFA3BBFF));
      expect(TonalPalette.tone98, const Color(0xFFF5F8FF));
      expect(TonalPalette.tone100, const Color(0xFFFFFFFF));
    });

    test('tone 随数值变亮', () {
      expect(
        TonalPalette.tone40.computeLuminance(),
        lessThan(TonalPalette.tone98.computeLuminance()),
      );
    });
  });

  group('配色约束', () {
    test('浅色底色带主色调（不是纯白）', () {
      expect(M3Colors.lightSurface, isNot(const Color(0xFFFFFFFF)));
      expect(M3Colors.lightSurface, const Color(0xFFF5F8FF));
    });

    test('深色底色是极暗的带色相黑（不是纯黑）', () {
      expect(M3Colors.darkSurface, const Color(0xFF000003));
    });

    test('深色容器低饱和（不发紫）', () {
      final container = M3Colors.darkSurfaceContainer;
      final hsl = HSLColor.fromColor(container);
      expect(hsl.saturation, lessThan(0.2),
          reason: '深色容器饱和度过高会在深底上"发光"');
    });

    test('批注色板 5 色，浅深各一套', () {
      expect(M3Colors.highlights(Brightness.light).length, 5);
      expect(M3Colors.highlights(Brightness.dark).length, 5);
    });

    test('高亮色板里没有与界面主色完全相同的色', () {
      for (final c in M3Colors.highlights(Brightness.light)) {
        expect(c, isNot(M3Colors.lightPrimary));
      }
    });
  });
}
