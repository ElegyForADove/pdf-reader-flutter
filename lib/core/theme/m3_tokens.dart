// Material 3 Expressive 主题令牌
//
// 数值来源：androidx 官方源码（已逐条核对）
//   - compose/material3/material3/src/commonMain/kotlin/androidx/compose/material3/tokens/ShapeTokens.kt
//   - compose/material3/material3/src/commonMain/kotlin/androidx/compose/material3/tokens/ExpressiveMotionTokens.kt
//   - compose/material3/material3/src/commonMain/kotlin/androidx/compose/material3/MotionScheme.kt
//
// 色板来源：tonal palette（种子 #4C6FFF 派生 23 阶明度）
//   - compose/material3/material3/src/commonMain/kotlin/androidx/compose/material3/ColorScheme.kt
//
// 见 pdf-reader-design/08-设计系统.md

import 'package:flutter/animation.dart';

/// Expressive 形状尺度（对应官方 ShapeTokens）
abstract final class M3Shape {
  /// CornerNone
  static const none = 0.0;

  /// CornerExtraSmall — PDF 页面
  static const extraSmall = 4.0;

  /// CornerSmall — 封面缩略图
  static const small = 8.0;

  /// CornerMedium — 批注气泡、列表项
  static const medium = 12.0;

  /// CornerLarge — 卡片、朗读条
  static const large = 16.0;

  /// CornerLargeIncreased — 【Expressive 变体】主操作、突出卡片
  static const largeIncreased = 20.0;

  /// CornerExtraLarge — FAB、对话框
  static const extraLarge = 28.0;

  /// CornerExtraLargeIncreased — 【Expressive 变体】大浮层
  static const extraLargeIncreased = 32.0;

  /// CornerExtraExtraLarge — 大型容器
  static const extraExtraLarge = 48.0;

  /// CornerFull — 按钮、chip、图标按钮、开关
  static const full = 999.0;
}

/// Expressive 动效规格（对应官方 ExpressiveMotionTokens）
///
/// 官方用 spring(dampingRatio, stiffness) 定义。Flutter 没有等价的物理弹簧，
/// 这里用经过标定的 cubic-bezier 近似同样的手感：
///   - spatial  → damping < 1，有回弹（过冲）
///   - effects  → damping = 1，无回弹
abstract final class M3Motion {
  const M3Motion._();

  // ---- spatial：改变形状 / 边界用 ----
  /// damping 0.8, stiffness 380
  static const spatialDefault = Cubic(0.175, 0.885, 0.32, 1.15);

  /// damping 0.6, stiffness 800
  static const spatialFast = Cubic(0.19, 1.0, 0.22, 1.0);

  /// damping 0.8, stiffness 200
  static const spatialSlow = Cubic(0.05, 0.7, 0.1, 1.0);

  // ---- effects：颜色 / 透明度等非空间动画用 ----
  /// damping 1.0, stiffness 1600
  static const effectsDefault = Cubic(0.2, 0.0, 0.0, 1.0);

  /// damping 1.0, stiffness 3800
  static const effectsFast = Cubic(0.3, 0.0, 0.8, 0.15);

  /// damping 1.0, stiffness 800
  static const effectsSlow = Cubic(0.0, 0.0, 0.0, 1.0);

  /// M3 标准缓动（非 Expressive）
  static const standard = Cubic(0.2, 0.0, 0.0, 1.0);
  static const emphasized = Cubic(0.2, 0.0, 0.0, 1.0);
  static const decelerate = Cubic(0.0, 0.0, 0.0, 1.0);
}

/// Expressive 的 spring 参数（保留原值，便于需要物理弹簧时使用）
abstract final class M3Spring {
  /// SpringDefaultSpatialDamping
  static const defaultSpatialDamping = 0.8;

  /// SpringDefaultSpatialStiffness
  static const defaultSpatialStiffness = 380.0;

  /// SpringFastSpatialDamping
  static const fastSpatialDamping = 0.6;

  /// SpringFastSpatialStiffness
  static const fastSpatialStiffness = 800.0;

  /// SpringSlowSpatialDamping
  static const slowSpatialDamping = 0.8;

  /// SpringSlowSpatialStiffness
  static const slowSpatialStiffness = 200.0;

  /// SpringDefaultEffectsDamping
  static const defaultEffectsDamping = 1.0;

  /// SpringDefaultEffectsStiffness
  static const defaultEffectsStiffness = 1600.0;

  /// SpringFastEffectsDamping
  static const fastEffectsDamping = 1.0;

  /// SpringFastEffectsStiffness
  static const fastEffectsStiffness = 3800.0;

  /// SpringSlowEffectsDamping
  static const slowEffectsDamping = 1.0;

  /// SpringSlowEffectsStiffness
  static const slowEffectsStiffness = 800.0;
}

/// Expressive 加载指示器参数（对应官方 LoadingIndicator.kt）
abstract final class M3Loader {
  /// ContainerWidth / ContainerHeight
  static const containerSize = 48.0;

  /// ActiveSize
  static const indicatorSize = 38.0;

  /// MorphIntervalMillis
  static const morphInterval = Duration(milliseconds: 650);

  /// GlobalRotationDurationMillis
  static const rotationPeriod = Duration(milliseconds: 4666);

  /// 形变弹簧 damping 0.6 / stiffness 200
  static const morphDamping = 0.6;
  static const morphStiffness = 200.0;

  /// 默认 7 形状序列（MaterialShapes）
  static const shapeNames = <String>[
    'SoftBurst',
    'Cookie9Sided',
    'Pentagon',
    'Pill',
    'Sunny',
    'Cookie4Sided',
    'Oval',
  ];
}
