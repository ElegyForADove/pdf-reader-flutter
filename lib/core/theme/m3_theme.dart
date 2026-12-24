// Material 3 Expressive 主题
//
// 关键点：
//   · 层次靠 surface container 色阶，不靠投影（除 elevated 按钮）
//   · Expressive 的形状变体（Increased 圆角）
//   · Expressive 的动效曲线（spatial / effects）

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'm3_colors.dart';
import 'm3_tokens.dart';

/// 构建 M3 Expressive 主题
ThemeData buildM3Theme({
  required Brightness brightness,
  Color? seed,
}) {
  final isLight = brightness == Brightness.light;

  final scheme = ColorScheme(
    brightness: brightness,
    primary: isLight ? M3Colors.lightPrimary : M3Colors.darkPrimary,
    onPrimary: isLight ? M3Colors.lightOnPrimary : M3Colors.darkOnPrimary,
    primaryContainer:
        isLight ? M3Colors.lightPrimaryContainer : M3Colors.darkPrimaryContainer,
    onPrimaryContainer: isLight
        ? M3Colors.lightOnPrimaryContainer
        : M3Colors.darkOnPrimaryContainer,
    secondary:
        isLight ? M3Colors.lightSecondary : M3Colors.darkSecondary,
    onSecondary:
        isLight ? M3Colors.lightOnSecondary : M3Colors.darkOnSecondary,
    secondaryContainer: isLight
        ? M3Colors.lightSecondaryContainer
        : M3Colors.darkSecondaryContainer,
    onSecondaryContainer: isLight
        ? M3Colors.lightOnSecondaryContainer
        : M3Colors.darkOnSecondaryContainer,
    tertiary: isLight ? M3Colors.lightTertiary : M3Colors.darkTertiary,
    onTertiary: isLight ? M3Colors.lightOnTertiary : M3Colors.darkOnTertiary,
    tertiaryContainer:
        isLight ? M3Colors.lightTertiaryContainer : M3Colors.darkTertiaryContainer,
    onTertiaryContainer: isLight
        ? M3Colors.lightOnTertiaryContainer
        : M3Colors.darkOnTertiaryContainer,
    error: isLight ? M3Colors.lightError : M3Colors.darkError,
    onError: isLight ? M3Colors.lightOnError : M3Colors.darkOnError,
    errorContainer:
        isLight ? M3Colors.lightErrorContainer : M3Colors.darkErrorContainer,
    onErrorContainer:
        isLight ? M3Colors.lightOnErrorContainer : M3Colors.darkOnErrorContainer,
    surface: isLight ? M3Colors.lightSurface : M3Colors.darkSurface,
    onSurface: isLight ? M3Colors.lightOnSurface : M3Colors.darkOnSurface,
    surfaceVariant:
        isLight ? M3Colors.lightSurfaceVariant : M3Colors.darkSurfaceVariant,
    onSurfaceVariant:
        isLight ? M3Colors.lightOnSurfaceVariant : M3Colors.darkOnSurfaceVariant,
    outline: isLight ? M3Colors.lightOutline : M3Colors.darkOutline,
    outlineVariant:
        isLight ? M3Colors.lightOutlineVariant : M3Colors.darkOutlineVariant,
    inverseSurface:
        isLight ? M3Colors.lightInverseSurface : M3Colors.darkInverseSurface,
    onInverseSurface:
        isLight ? M3Colors.lightInverseOnSurface : M3Colors.darkInverseOnSurface,
    inversePrimary:
        isLight ? M3Colors.lightInversePrimary : M3Colors.darkInversePrimary,
    surfaceTint: isLight ? M3Colors.lightSurfaceTint : M3Colors.darkSurfaceTint,
    surfaceBright:
        isLight ? M3Colors.lightSurfaceBright : M3Colors.darkSurfaceBright,
    surfaceDim: isLight ? M3Colors.lightSurfaceDim : M3Colors.darkSurfaceDim,
    surfaceContainerLowest: isLight
        ? M3Colors.lightSurfaceContainerLowest
        : M3Colors.darkSurfaceContainerLowest,
    surfaceContainerLow: isLight
        ? M3Colors.lightSurfaceContainerLow
        : M3Colors.darkSurfaceContainerLow,
    surfaceContainer: isLight
        ? M3Colors.lightSurfaceContainer
        : M3Colors.darkSurfaceContainer,
    surfaceContainerHigh: isLight
        ? M3Colors.lightSurfaceContainerHigh
        : M3Colors.darkSurfaceContainerHigh,
    surfaceContainerHighest: isLight
        ? M3Colors.lightSurfaceContainerHighest
        : M3Colors.darkSurfaceContainerHighest,
  );

  // Flutter 3.22+ 有 surfaceContainer* 角色；老版本用 surfaceVariant 近似
  final textTheme = _buildTextTheme(scheme);

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: brightness,
    scaffoldBackgroundColor: scheme.surface,
    canvasColor: scheme.surface,
    splashFactory: InkSparkle.splashFactory,

    // ---- 形状 ----
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(M3Shape.large)),
    ),

    // ---- 排版 ----
    textTheme: textTheme,
    primaryTextTheme: textTheme,

    // ---- 组件主题 ----
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent, // M3 不用色调叠加做顶栏
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: textTheme.titleMedium?.copyWith(
        color: scheme.onSurface,
        fontWeight: FontWeight.w500,
      ),
      systemOverlayStyle: isLight
          ? SystemUiOverlayStyle.dark.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: scheme.surface,
              systemNavigationBarIconBrightness: Brightness.dark,
            )
          : SystemUiOverlayStyle.light.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: scheme.surface,
              systemNavigationBarIconBrightness: Brightness.light,
            ),
    ),

    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainer, // M3 关键：底栏用 container
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 80,
      indicatorColor: scheme.secondaryContainer,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      indicatorShape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(M3Shape.full)),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? scheme.onSurface
              : scheme.onSurfaceVariant,
        ),
      ),
    ),

    // M3 按钮：纯色填充、无渐变；按下缩放是 Expressive 特征
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        disabledBackgroundColor: scheme.onSurface.withValues(alpha: 0.12),
        disabledForegroundColor: scheme.onSurface.withValues(alpha: 0.38),
        minimumSize: const Size(64, 40),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        elevation: 0,
      ),
    ),

    tonalButtonTheme: TonalButtonThemeData(
      style: TonalButton.styleFrom(
        backgroundColor: scheme.secondaryContainer,
        foregroundColor: scheme.onSecondaryContainer,
        minimumSize: const Size(64, 40),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        elevation: 0,
      ),
    ),

    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.primary,
        minimumSize: const Size(64, 40),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: const StadiumBorder(),
        side: BorderSide(color: scheme.outline, width: 1),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      ),
    ),

    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: scheme.primary,
        minimumSize: const Size(64, 40),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      ),
    ),

    // M3 FAB：primary-container 底
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primaryContainer,
      foregroundColor: scheme.onPrimaryContainer,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(M3Shape.extraLarge),
      ),
    ),

    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: scheme.onSurface,
        minimumSize: const Size(48, 48),
      ),
    ),

    // M3 列表项：透明底、无分隔线（靠间距分组）
    listTileTheme: ListTileThemeData(
      iconColor: scheme.onSurfaceVariant,
      textColor: scheme.onSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(M3Shape.medium),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      minVerticalPadding: 12,
    ),

    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      thickness: 1,
      space: 1,
    ),

    // M3 输入框：48dp 高，聚焦时 2px 主色描边
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(M3Shape.medium),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(M3Shape.medium),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(M3Shape.medium),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
      hintStyle: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14),
    ),

    // M3 开关：把手从小圆变大圆
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.onPrimary
            : scheme.outline,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? scheme.primary
            : scheme.surfaceContainerHighest,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? Colors.transparent
            : scheme.outline,
      ),
      trackOutlineWidth: const WidgetStatePropertyAll(2),
      thumbSize: const WidgetStatePropertyAll(Width(16, 24)),
    ),

    snackBarTheme: SnackBarThemeData(
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: TextStyle(color: scheme.onInverseSurface),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(M3Shape.medium),
      ),
    ),

    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(M3Shape.extraLarge),
        ),
      ),
    ),

    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(M3Shape.extraLarge),
      ),
    ),

    chipTheme: ChipThemeData(
      backgroundColor: scheme.surfaceContainer,
      selectedColor: scheme.secondaryContainer,
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: scheme.onSurfaceVariant,
      ),
      secondaryLabelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: scheme.onSecondaryContainer,
      ),
      side: BorderSide.none,
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    ),

    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}

/// M3 排版：字重降级、正文 16sp 起
TextTheme _buildTextTheme(ColorScheme scheme) {
  TextStyle s(double size, FontWeight w, {double? height, double? ls}) =>
      TextStyle(
        fontSize: size,
        fontWeight: w,
        color: scheme.onSurface,
        height: height,
        letterSpacing: ls,
      );

  return TextTheme(
    displayLarge: s(57, FontWeight.w400, height: 1.12, ls: -0.25),
    displayMedium: s(45, FontWeight.w400, height: 1.16, ls: 0),
    displaySmall: s(36, FontWeight.w400, height: 1.22),
    headlineLarge: s(32, FontWeight.w400, height: 1.25),
    headlineMedium: s(28, FontWeight.w400, height: 1.29),
    headlineSmall: s(24, FontWeight.w400, height: 1.33),
    titleLarge: s(22, FontWeight.w400, height: 1.36),
    titleMedium: s(16, FontWeight.w500, height: 1.5, ls: 0.15),
    titleSmall: s(14, FontWeight.w500, height: 1.43, ls: 0.1),
    bodyLarge: s(16, FontWeight.w400, height: 1.5, ls: 0.5),
    bodyMedium: s(14, FontWeight.w400, height: 1.43, ls: 0.25),
    bodySmall: s(12, FontWeight.w400, height: 1.33, ls: 0.4),
    labelLarge: s(14, FontWeight.w500, height: 1.43, ls: 0.1),
    labelMedium: s(12, FontWeight.w500, height: 1.33, ls: 0.5),
    labelSmall: s(11, FontWeight.w500, height: 1.45, ls: 0.5),
  );
}

/// Expressive 的按下缩放包装
///
/// M3 标准按钮按下只变透明度；Expressive 会缩放。
/// 用 [M3Motion.spatialFast] 曲线。
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.child,
    this.scale = 0.94,
    this.onTap,
    this.enableFeedback = true,
  });

  final Widget child;
  final double scale;
  final VoidCallback? onTap;
  final bool enableFeedback;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _pressed = false;

  void _set(bool v) {
    if (_pressed != v) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? widget.scale : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: M3Motion.spatialFast,
        child: widget.child,
      ),
    );
  }
}
