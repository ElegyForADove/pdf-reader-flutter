// Material 3 色板（tonal palette 驱动）
//
// 种子色 #4C6FFF 派生 23 阶明度；所有角色色从这条色阶取。
// 深浅主题只是取不同的 tone —— 这样动态取色时整体换色，视觉一致。
//
// 数值来源见 pdf-reader-design/08-设计系统.md 2.1~2.5

import 'package:flutter/material.dart';

/// tonal palette（种子 #4C6FFF）
abstract final class TonalPalette {
  static const tone0 = Color(0xFF000003);
  static const tone4 = Color(0xFF000005);
  static const tone6 = Color(0xFF00000A);
  static const tone10 = Color(0xFF01001B);
  static const tone12 = Color(0xFF010025);
  static const tone17 = Color(0xFF040040);
  static const tone20 = Color(0xFF060051);
  static const tone22 = Color(0xFF08005D);
  static const tone24 = Color(0xFF0A0069);
  static const tone30 = Color(0xFF12008F);
  static const tone40 = Color(0xFF1F2ABA);
  static const tone50 = Color(0xFF344EDC);
  static const tone60 = Color(0xFF4C6FFF);
  static const tone70 = Color(0xFF7698FF);
  static const tone80 = Color(0xFFA3BBFF);
  static const tone87 = Color(0xFFC3D3FF);
  static const tone90 = Color(0xFFD0DEFF);
  static const tone92 = Color(0xFFDAE4FF);
  static const tone94 = Color(0xFFE3EBFF);
  static const tone95 = Color(0xFFE8EEFF);
  static const tone96 = Color(0xFFECF2FF);
  static const tone98 = Color(0xFFF5F8FF);
  static const tone100 = Color(0xFFFFFFFF);
}

/// 本应用的 Material 3 主题
///
/// 说明两处刻意的偏离（理由见设计文档 2.5）：
///   1. 深色主题的 surface container 用低饱和中性灰蓝，而非 palette 低 tone
///      —— M3 原生的深色 container 偏蓝紫，在深底上会"发光"抢焦点
///   2. 深色主题的 primary-container 用 #1E3566 而非 tone30 —— 同上
abstract final class M3Colors {
  // ---------- 浅色 ----------
  static const lightPrimary = TonalPalette.tone40;
  static const lightOnPrimary = TonalPalette.tone100;
  static const lightPrimaryContainer = TonalPalette.tone90;
  static const lightOnPrimaryContainer = TonalPalette.tone10;

  static const lightSecondary = TonalPalette.tone40;
  static const lightOnSecondary = TonalPalette.tone100;
  static const lightSecondaryContainer = TonalPalette.tone90;
  static const lightOnSecondaryContainer = TonalPalette.tone10;

  static const lightTertiary = TonalPalette.tone40;
  static const lightOnTertiary = TonalPalette.tone100;
  static const lightTertiaryContainer = TonalPalette.tone90;
  static const lightOnTertiaryContainer = TonalPalette.tone10;

  static const lightError = Color(0xFFB3261E);
  static const lightOnError = Color(0xFFFFFFFF);
  static const lightErrorContainer = Color(0xFFF9DEDC);
  static const lightOnErrorContainer = Color(0xFF410E0B);

  static const lightSurface = TonalPalette.tone98;
  static const lightOnSurface = TonalPalette.tone10;
  static const lightSurfaceVariant = TonalPalette.tone90;
  static const lightOnSurfaceVariant = TonalPalette.tone30;
  static const lightOutline = TonalPalette.tone50;
  static const lightOutlineVariant = TonalPalette.tone80;

  static const lightSurfaceContainerLowest = TonalPalette.tone100;
  static const lightSurfaceContainerLow = TonalPalette.tone96;
  static const lightSurfaceContainer = TonalPalette.tone94;
  static const lightSurfaceContainerHigh = TonalPalette.tone92;
  static const lightSurfaceContainerHighest = TonalPalette.tone90;
  static const lightSurfaceDim = TonalPalette.tone87;
  static const lightSurfaceBright = TonalPalette.tone98;

  static const lightInverseSurface = TonalPalette.tone20;
  static const lightInverseOnSurface = TonalPalette.tone95;
  static const lightInversePrimary = TonalPalette.tone80;
  static const lightSurfaceTint = TonalPalette.tone60;

  // ---------- 深色 ----------
  static const darkPrimary = TonalPalette.tone80;
  static const darkOnPrimary = TonalPalette.tone20;
  static const darkPrimaryContainer = Color(0xFF1E3566);
  static const darkOnPrimaryContainer = Color(0xFFD6E2FF);

  static const darkSecondary = TonalPalette.tone80;
  static const darkOnSecondary = TonalPalette.tone20;
  static const darkSecondaryContainer = Color(0xFF1E3566);
  static const darkOnSecondaryContainer = Color(0xFFD6E2FF);

  static const darkTertiary = TonalPalette.tone80;
  static const darkOnTertiary = TonalPalette.tone20;
  static const darkTertiaryContainer = Color(0xFF1E3566);
  static const darkOnTertiaryContainer = Color(0xFFD6E2FF);

  static const darkError = Color(0xFFF2B8B5);
  static const darkOnError = Color(0xFF601410);
  static const darkErrorContainer = Color(0xFF4A1512);
  static const darkOnErrorContainer = Color(0xFFF9DEDC);

  static const darkSurface = TonalPalette.tone0;
  static const darkOnSurface = TonalPalette.tone95;
  static const darkSurfaceVariant = Color(0xFF2B2E36);
  static const darkOnSurfaceVariant = TonalPalette.tone80;
  static const darkOutline = Color(0xFF8E9BB8);
  static const darkOutlineVariant = Color(0xFF383B45);

  static const darkSurfaceContainerLowest = Color(0xFF000000);
  static const darkSurfaceContainerLow = Color(0xFF0D0E12);
  static const darkSurfaceContainer = Color(0xFF131418);
  static const darkSurfaceContainerHigh = Color(0xFF1A1C22);
  static const darkSurfaceContainerHighest = Color(0xFF22242B);
  static const darkSurfaceDim = TonalPalette.tone0;
  static const darkSurfaceBright = Color(0xFF2B2E36);

  static const darkInverseSurface = TonalPalette.tone95;
  static const darkInverseOnSurface = TonalPalette.tone20;
  static const darkInversePrimary = TonalPalette.tone50;
  static const darkSurfaceTint = TonalPalette.tone80;

  // ---------- 批注高亮色（用户可选的标记色）----------
  // 紫只作小面积点缀，不做大面积纯色填充
  // 浅色 / 深色统一使用明亮荧光色：PDF 页面本身是白底，亮色高亮最醒目
  static const highlightYellow = Color(0xFFFFD60A);
  static const highlightGreen = Color(0xFF5CE66B);
  static const highlightBlue = Color(0xFF40C4FF);
  static const highlightPurple = Color(0xFFE879F9);
  static const highlightRed = Color(0xFFFF6B6B);

  static const highlightDarkYellow = Color(0xFFFFD60A);
  static const highlightDarkGreen = Color(0xFF5CE66B);
  static const highlightDarkBlue = Color(0xFF40C4FF);
  static const highlightDarkPurple = Color(0xFFE879F9);
  static const highlightDarkRed = Color(0xFFFF6B6B);

  /// 批注色板（浅色 / 深色各一套）
  static List<Color> highlights(Brightness b) => switch (b) {
        Brightness.light => const [
            highlightYellow,
            highlightGreen,
            highlightBlue,
            highlightPurple,
            highlightRed,
          ],
        Brightness.dark => const [
            highlightDarkYellow,
            highlightDarkGreen,
            highlightDarkBlue,
            highlightDarkPurple,
            highlightDarkRed,
          ],
      };
}
