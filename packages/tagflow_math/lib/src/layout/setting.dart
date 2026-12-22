import 'package:tagflow_math/src/ast/nodes.dart';
import 'package:tagflow_math/src/layout/metrics.dart';

/// What a node inherits from the formula around it.
final class MathSetting {
  /// A setting in [style].
  const MathSetting(
    this.style, {
    this.isCramped = false,
    this.scale = 1,
    this.variant,
    this.color,
  });

  /// The TeX style.
  final MathStyle style;

  /// Whether superscripts are kept low, as under a root.
  final bool isCramped;

  /// The size set by commands such as `\large`.
  final double scale;

  /// The alphabet, or null for the usual ones.
  final MathVariant? variant;

  /// The color, or null for the color of the formula.
  final int? color;

  /// The font size in ems.
  double get size => scale * sizeOf(style);

  /// The size of [style] relative to text style.
  static double sizeOf(MathStyle style) => switch (style) {
    MathStyle.display || MathStyle.text => 1,
    MathStyle.script => 0.7,
    MathStyle.scriptScript => 0.5,
  };

  /// The parameters of the fonts at this size.
  FontParameters get parameters => switch (size) {
    >= 0.85 => FontParameters.text,
    >= 0.65 => FontParameters.script,
    _ => FontParameters.scriptScript,
  };

  /// The thickness of a fraction bar.
  double get ruleThickness => parameters.ruleThickness * size;

  /// The height of an `x`.
  double get xHeight => FontParameters.xHeight * size;

  /// The height of the axis.
  double get axisHeight => FontParameters.axisHeight * size;

  /// One eighteenth of an em.
  double get mu => parameters.quad / 18 * size;

  /// Whether this is display style.
  bool get isDisplay => style == MathStyle.display;

  /// Whether atoms are set close together, as in scripts.
  bool get isTight =>
      style == MathStyle.script || style == MathStyle.scriptScript;

  /// The setting of a superscript.
  MathSetting get superscript => withStyle(switch (style) {
    MathStyle.display || MathStyle.text => MathStyle.script,
    MathStyle.script || MathStyle.scriptScript => MathStyle.scriptScript,
  }, isCramped: isCramped);

  /// The setting of a subscript.
  MathSetting get subscript => superscript.cramped;

  /// The setting of a numerator.
  MathSetting get numerator => withStyle(switch (style) {
    MathStyle.display => MathStyle.text,
    MathStyle.text => MathStyle.script,
    MathStyle.script || MathStyle.scriptScript => MathStyle.scriptScript,
  }, isCramped: isCramped);

  /// The setting of a denominator.
  MathSetting get denominator => numerator.cramped;

  /// This setting with superscripts kept low.
  MathSetting get cramped => withStyle(style, isCramped: true);

  /// This setting in another [style].
  MathSetting withStyle(MathStyle style, {bool isCramped = false}) =>
      MathSetting(
        style,
        isCramped: isCramped,
        scale: scale,
        variant: variant,
        color: color,
      );

  /// This setting with another alphabet, color or scale.
  MathSetting copyWith({MathVariant? variant, int? color, double? scale}) =>
      MathSetting(
        style,
        isCramped: isCramped,
        scale: scale ?? this.scale,
        variant: variant ?? this.variant,
        color: color ?? this.color,
      );
}
