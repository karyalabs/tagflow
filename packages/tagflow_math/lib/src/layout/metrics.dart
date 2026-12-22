import 'package:tagflow_math/src/layout/metrics.g.dart';

/// The bundled fonts.
///
/// Each file is a family of its own. The files do not mark their slant, and
/// the engine picks a face by the file's marks rather than by the pubspec, so
/// a shared family would mix upright and italic up.
enum MathFont {
  /// Upright letters, digits and most symbols.
  mainRegular('KaTeX_Main-Regular'),

  /// The bold cut of [mainRegular].
  mainBold('KaTeX_Main-Bold'),

  /// The italic cut of [mainRegular], for words.
  mainItalic('KaTeX_Main-Italic'),

  /// Slanted letters and Greek, spaced for math.
  mathItalic('KaTeX_Math-Italic'),

  /// The bold cut of [mathItalic].
  mathBoldItalic('KaTeX_Math-BoldItalic'),

  /// Rarer symbols and blackboard bold.
  amsRegular('KaTeX_AMS-Regular'),

  /// `\mathcal`.
  caligraphicRegular('KaTeX_Caligraphic-Regular'),

  /// `\mathfrak`.
  frakturRegular('KaTeX_Fraktur-Regular'),

  /// `\mathsf`.
  sansSerifRegular('KaTeX_SansSerif-Regular'),

  /// `\mathscr`.
  scriptRegular('KaTeX_Script-Regular'),

  /// `\mathtt`.
  typewriterRegular('KaTeX_Typewriter-Regular'),

  /// Delimiters and operators, one step larger.
  size1Regular('KaTeX_Size1-Regular'),

  /// Two steps larger.
  size2Regular('KaTeX_Size2-Regular'),

  /// Three steps larger.
  size3Regular('KaTeX_Size3-Regular'),

  /// Four steps larger, with the pieces of stacked delimiters.
  size4Regular('KaTeX_Size4-Regular');

  const MathFont(this.family);

  /// The family name in this package's pubspec.
  final String family;

  /// The metrics of [glyph], or null when the font does not have it.
  GlyphMetrics? metricsOf(String glyph) =>
      (_metrics[this] ??= _unpack(packedMetrics[this]!))[glyph.runes.first];

  static final Map<MathFont, Map<int, GlyphMetrics>> _metrics = {};

  static Map<int, GlyphMetrics> _unpack(String packed) {
    double size(String field) =>
        field.isEmpty ? 0 : int.parse(field, radix: 36) / 10000;
    return {
      for (final entry in packed.split(';'))
        if (entry.split(',') case [
          final code,
          final height,
          final depth,
          final italic,
          final skew,
          final width,
        ])
          int.parse(code, radix: 36): GlyphMetrics(
            height: size(height),
            depth: size(depth),
            italic: size(italic),
            skew: size(skew),
            width: size(width),
          ),
    };
  }
}

/// The size of a glyph in ems.
final class GlyphMetrics {
  /// Metrics in ems.
  const GlyphMetrics({
    required this.height,
    required this.depth,
    required this.italic,
    required this.skew,
    required this.width,
  });

  /// How far it reaches above the baseline.
  final double height;

  /// How far it reaches below the baseline.
  final double depth;

  /// How far a slanted glyph leans out of its box on the right.
  final double italic;

  /// How far right of the middle an accent goes.
  final double skew;

  /// The advance width.
  final double width;
}

/// The font parameters TeX positions formulas with, named after appendix G
/// of The TeXbook. Values are from cmsy and cmex, in ems of the size at hand.
enum FontParameters {
  /// For display and text style.
  text(
    quad: 1,
    num1: 0.677,
    num2: 0.394,
    num3: 0.444,
    denom1: 0.686,
    denom2: 0.345,
    sup1: 0.413,
    sup2: 0.363,
    sup3: 0.289,
    sub1: 0.15,
    sub2: 0.247,
    supDrop: 0.386,
    subDrop: 0.05,
    delim1: 2.39,
    delim2: 1.01,
    ruleThickness: 0.04,
    bigOpSpacing4: 0.6,
    bigOpSpacing5: 0.1,
  ),

  /// For script style.
  script(
    quad: 1.171,
    num1: 0.732,
    num2: 0.384,
    num3: 0.471,
    denom1: 0.752,
    denom2: 0.344,
    sup1: 0.503,
    sup2: 0.431,
    sup3: 0.286,
    sub1: 0.143,
    sub2: 0.286,
    supDrop: 0.353,
    subDrop: 0.071,
    delim1: 1.7,
    delim2: 1.157,
    ruleThickness: 0.049,
    bigOpSpacing4: 0.611,
    bigOpSpacing5: 0.143,
  ),

  /// For scriptscript style.
  scriptScript(
    quad: 1.472,
    num1: 0.925,
    num2: 0.387,
    num3: 0.504,
    denom1: 1.025,
    denom2: 0.532,
    sup1: 0.504,
    sup2: 0.404,
    sup3: 0.294,
    sub1: 0.2,
    sub2: 0.4,
    supDrop: 0.494,
    subDrop: 0.1,
    delim1: 1.98,
    delim2: 1.42,
    ruleThickness: 0.049,
    bigOpSpacing4: 0.611,
    bigOpSpacing5: 0.143,
  );

  const FontParameters({
    required this.quad,
    required this.num1,
    required this.num2,
    required this.num3,
    required this.denom1,
    required this.denom2,
    required this.sup1,
    required this.sup2,
    required this.sup3,
    required this.sub1,
    required this.sub2,
    required this.supDrop,
    required this.subDrop,
    required this.delim1,
    required this.delim2,
    required this.ruleThickness,
    required this.bigOpSpacing4,
    required this.bigOpSpacing5,
  });

  /// The width of an em, which is 18 mu.
  final double quad;

  /// Numerator shift in display style.
  final double num1;

  /// Numerator shift over a bar.
  final double num2;

  /// Numerator shift without a bar.
  final double num3;

  /// Denominator shift in display style.
  final double denom1;

  /// Denominator shift otherwise.
  final double denom2;

  /// Superscript shift in display style.
  final double sup1;

  /// Superscript shift otherwise.
  final double sup2;

  /// Superscript shift in cramped styles.
  final double sup3;

  /// Subscript shift without a superscript.
  final double sub1;

  /// Subscript shift with a superscript.
  final double sub2;

  /// How far a superscript drops below the top of a large base.
  final double supDrop;

  /// How far a subscript drops below the bottom of a large base.
  final double subDrop;

  /// The size of delimiters around a display fraction.
  final double delim1;

  /// The size of delimiters around other fractions.
  final double delim2;

  /// The thickness of a fraction bar.
  final double ruleThickness;

  /// The least distance from an operator to the baseline of a lower limit.
  final double bigOpSpacing4;

  /// Space outside the limits of an operator.
  final double bigOpSpacing5;

  /// The least gap between an operator and its upper limit.
  static const bigOpSpacing1 = 0.111;

  /// The least gap between an operator and its lower limit.
  static const bigOpSpacing2 = 0.166;

  /// The least distance from an operator to the bottom of an upper limit.
  static const bigOpSpacing3 = 0.2;

  /// The height of an `x`.
  static const xHeight = 0.431;

  /// The height of the axis that fractions and operators are centered on.
  static const axisHeight = 0.25;
}
