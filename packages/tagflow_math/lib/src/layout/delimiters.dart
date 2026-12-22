// Delimiter and radical outlines are adapted from KaTeX (MIT, see LICENSE).

import 'dart:math';

import 'package:tagflow_math/src/ast/nodes.dart';
import 'package:tagflow_math/src/layout/box.dart';
import 'package:tagflow_math/src/layout/metrics.dart';
import 'package:tagflow_math/src/layout/setting.dart';

/// The heights of `\big` to `\Bigg` and of the fonts for each.
const _sizeHeights = <double>[0, 1.2, 1.8, 2.4, 3];

const _sizeFonts = [
  MathFont.mainRegular,
  MathFont.size1Regular,
  MathFont.size2Regular,
  MathFont.size3Regular,
  MathFont.size4Regular,
];

/// The space where an invisible delimiter would be.
const nullDelimiterWidth = 0.12;

/// The [glyph] at one of four fixed sizes, as after `\big`.
MathBox sizedDelimiter(String glyph, int size, MathSetting setting) {
  final metrics = _sizeFonts[size].metricsOf(glyph);
  if (_growth(glyph) == _Growth.stack || metrics == null) {
    return _stacked(glyph, _sizeHeights[size] * setting.scale, setting);
  }
  return GlyphBox(
    glyph,
    _sizeFonts[size],
    metrics,
    size: setting.scale,
    color: setting.color,
  );
}

/// The [glyph] at least [total] ems tall if it can be, centered on the axis.
MathBox delimiterOfHeight(String glyph, double total, MathSetting setting) {
  final growth = _growth(glyph);
  const small = [MathStyle.scriptScript, MathStyle.script, MathStyle.text];
  final first = switch (setting.style) {
    MathStyle.scriptScript => 0,
    MathStyle.script => 1,
    MathStyle.display || MathStyle.text => 2,
  };

  GlyphBox? largest;
  bool fits(MathFont font, double size) {
    final metrics = font.metricsOf(glyph);
    if (metrics == null) return false;
    largest = GlyphBox(glyph, font, metrics, size: size, color: setting.color);
    return largest!.height + largest!.depth > total;
  }

  for (final style in small.skip(first)) {
    if (fits(MathFont.mainRegular, setting.scale * MathSetting.sizeOf(style))) {
      return _centered(largest!, setting);
    }
  }
  if (growth != _Growth.stack) {
    for (final font in _sizeFonts.skip(1)) {
      if (fits(font, setting.scale)) return _centered(largest!, setting);
    }
  }
  if (growth == _Growth.sizes && largest != null) {
    return _centered(largest!, setting);
  }
  return _stacked(glyph, total, setting, isCentered: true);
}

/// The [glyph] around a formula [height] tall and [depth] deep, as after
/// `\left`.
MathBox delimiterAround(
  String glyph,
  double height,
  double depth,
  MathSetting setting,
) {
  // From make_left_right in tex.web: cover 90.1% of the formula, and fall
  // short by at most 5pt.
  final distance = max(height - setting.axisHeight, depth + setting.axisHeight);
  final total = max(distance / 500 * 901, 2 * distance - 0.5 * setting.scale);
  return delimiterOfHeight(glyph, total, setting);
}

/// Moves a glyph whose axis is that of its own size onto the axis here.
MathBox _centered(GlyphBox glyph, MathSetting setting) {
  final shift = (glyph.size - setting.size) * FontParameters.axisHeight;
  if (shift.abs() < 1e-6) return glyph;
  return GroupBox.around([PlacedBox(glyph, dy: shift)]);
}

/// How a delimiter grows.
enum _Growth {
  /// Through the font sizes, up to the largest.
  sizes,

  /// Through the font sizes, then from pieces.
  sizesThenStack,

  /// From pieces, past its normal size.
  stack,
}

_Growth _growth(String glyph) => switch (glyph) {
  '⟨' || '⟩' || '/' || r'\' => _Growth.sizes,
  '(' ||
  ')' ||
  '[' ||
  ']' ||
  '{' ||
  '}' ||
  '⌊' ||
  '⌋' ||
  '⌈' ||
  '⌉' => _Growth.sizesThenStack,
  _ => _Growth.stack,
};

// Stacked delimiters --------------------------------------------------------

/// A delimiter at least [total] ems tall, made of pieces.
MathBox _stacked(
  String glyph,
  double total,
  MathSetting setting, {
  bool isCentered = false,
}) {
  final unit = setting.scale;
  final axis = isCentered
      ? setting.axisHeight
      : FontParameters.axisHeight * unit;

  final outline = _tallOutline(glyph);
  if (outline != null) {
    final middle = max(0, total / unit - outline.ends).toDouble();
    final height = (outline.ends + middle) * unit;
    return OutlineBox(
      outline.build((middle * 1000).round()),
      size: unit,
      width: outline.width * unit,
      height: height / 2 + axis,
      depth: height / 2 - axis,
      color: setting.color,
    );
  }

  final pieces = _pieces(glyph);
  if (pieces == null) {
    // Not a delimiter that TeX can stretch.
    return GroupBox.around([
      if (MathFont.mainRegular.metricsOf(glyph) case final metrics?)
        PlacedBox(
          GlyphBox(
            glyph,
            MathFont.mainRegular,
            metrics,
            size: setting.size,
            color: setting.color,
          ),
        ),
    ]);
  }

  GlyphBox piece(String glyph) => GlyphBox(
    glyph,
    pieces.font,
    pieces.font.metricsOf(glyph)!,
    size: unit,
    color: setting.color,
  );
  final parts = [
    piece(pieces.top),
    if (pieces.middle case final middle?) piece(middle),
    piece(pieces.bottom),
  ];
  final ends = parts.fold<double>(
    0,
    (sum, part) => sum + part.height + part.depth,
  );
  final gaps = parts.length - 1;
  final gap = max(0, total - ends) / gaps;
  final height = ends + gap * gaps;

  // The bars overlap the ends a little, so that no seam shows.
  final lap = 0.008 * unit;
  final children = <PlacedBox>[];
  var y = -(height / 2 + axis);
  for (final (index, part) in parts.indexed) {
    children.add(PlacedBox(part, dy: y + part.height));
    y += part.height + part.depth;
    if (index == gaps) break;
    for (final (start, end) in pieces.bars) {
      children.add(
        PlacedBox(
          RuleBox(
            width: (end - start) * unit,
            height: gap + 2 * lap,
            color: setting.color,
          ),
          dx: start * unit,
          dy: y + gap + lap,
        ),
      );
    }
    y += gap;
  }
  return GroupBox(
    children,
    width: parts.first.width,
    height: height / 2 + axis,
    depth: height / 2 - axis,
  );
}

typedef _Pieces = ({
  String top,
  String? middle,
  String bottom,
  MathFont font,

  /// The left and right edges of the bars between the pieces, in ems.
  List<(double, double)> bars,
});

const _braceBar = [(0.384, 0.504)];
const _arrowBar = [(0.312, 0.355)];
const _doubleArrowBars = [(0.257, 0.3), (0.478, 0.521)];

_Pieces? _pieces(String glyph) {
  _Pieces brace(String top, String? middle, String bottom) => (
    top: top,
    middle: middle,
    bottom: bottom,
    font: MathFont.size4Regular,
    bars: _braceBar,
  );
  _Pieces arrow(String top, String bottom, List<(double, double)> bars) => (
    top: top,
    middle: null,
    bottom: bottom,
    font: MathFont.size1Regular,
    bars: bars,
  );
  return switch (glyph) {
    '{' => brace('⎧', '⎨', '⎩'),
    '}' => brace('⎫', '⎬', '⎭'),
    '⟮' => brace('⎧', null, '⎩'),
    '⟯' => brace('⎫', null, '⎭'),
    '⎰' => brace('⎧', null, '⎭'),
    '⎱' => brace('⎫', null, '⎩'),
    '↑' => arrow('↑', '⏐', _arrowBar),
    '↓' => arrow('⏐', '↓', _arrowBar),
    '↕' => arrow('↑', '↓', _arrowBar),
    '⇑' => arrow('⇑', '‖', _doubleArrowBars),
    '⇓' => arrow('‖', '⇓', _doubleArrowBars),
    '⇕' => arrow('⇑', '⇓', _doubleArrowBars),
    _ => null,
  };
}

typedef _TallOutline = ({
  double width,

  /// The height of the fixed ends together, in ems.
  double ends,

  /// Path data with a straight part [middle] units long.
  String Function(int middle) build,
});

_TallOutline? _tallOutline(String glyph) => switch (glyph) {
  '∣' => (width: 0.333, ends: 1.2, build: _bar),
  '∥' => (width: 0.556, ends: 1.2, build: (m) => _bar(m) + _bar(m, 222)),
  '[' => (
    width: 0.667,
    ends: 3.6,
    build: (m) =>
        'M403 1759 V84 H666 V0 H319 V1759 v$m v1759 v84 h347 v-84 H403z',
  ),
  ']' => (
    width: 0.667,
    ends: 3.6,
    build: (m) => 'M347 1759 V0 H0 V84 H263 V1759 v$m v1759 H0 v84 H347z',
  ),
  '⌊' => (
    width: 0.667,
    ends: 2.4,
    build: (m) => 'M319 602 V0 H403 V602 v$m v1715 h263 v84 H319z',
  ),
  '⌋' => (
    width: 0.667,
    ends: 2.4,
    build: (m) => 'M263 602 V0 H347 V602 v$m v1799 H0 v-84 H263z',
  ),
  '⌈' => (
    width: 0.667,
    ends: 2.4,
    build: (m) => 'M403 1759 V84 H666 V0 H319 V1759 v$m v602 h84z',
  ),
  '⌉' => (
    width: 0.667,
    ends: 2.4,
    build: (m) => 'M347 1759 V0 H0 V84 H263 V1759 v$m v602 h84z',
  ),
  '(' => (width: 0.875, ends: 3.6, build: _leftParenthesis),
  ')' => (width: 0.875, ends: 3.6, build: _rightParenthesis),
  _ => null,
};

String _bar(int middle, [int x = 0]) =>
    'M${145 + x} 15 v585 v$middle v585 c2.667,10,9.667,15,21,15 '
    'c10,0,16.667,-5,20,-15 v-585 v${-middle} v-585 '
    'c-2.667,-10,-9.667,-15,-21,-15 c-10,0,-16.667,5,-20,15z';

String _leftParenthesis(int middle) =>
    'M863,9c0,-2,-2,-5,-6,-9c0,0,-17,0,-17,0c-12.7,0,-19.3,0.3,-20,1 '
    'c-5.3,5.3,-10.3,11,-15,17c-242.7,294.7,-395.3,682,-458,1162 '
    'c-21.3,163.3,-33.3,349,-36,557 l0,${middle + 84} '
    'c0.2,6,0,26,0,60c2,159.3,10,310.7,24,454c53.3,528,210,949.7,470,1265 '
    'c4.7,6,9.7,11.7,15,17c0.7,0.7,7,1,19,1c0,0,18,0,18,0c4,-4,6,-7,6,-9 '
    'c0,-2.7,-3.3,-8.7,-10,-18c-135.3,-192.7,-235.5,-414.3,-300.5,-665 '
    'c-65,-250.7,-102.5,-544.7,-112.5,-882c-2,-104,-3,-167,-3,-189 '
    'l0,-${middle + 92}c0,-162.7,5.7,-314,17,-454 '
    'c20.7,-272,63.7,-513,129,-723c65.3,-210,155.3,-396.3,270,-559 '
    'c6.7,-9.3,10,-15.3,10,-18z';

String _rightParenthesis(int middle) =>
    'M76,0c-16.7,0,-25,3,-25,9c0,2,2,6.3,6,13c21.3,28.7,42.3,60.3,63,95 '
    'c96.7,156.7,172.8,332.5,228.5,527.5c55.7,195,92.8,416.5,111.5,664.5 '
    'c11.3,139.3,17,290.7,17,454c0,28,1.7,43,3.3,45l0,${middle + 9} '
    'c-3,4,-3.3,16.7,-3.3,38c0,162,-5.7,313.7,-17,455 '
    'c-18.7,248,-55.8,469.3,-111.5,664c-55.7,194.7,-131.8,370.3,-228.5,527 '
    'c-20.7,34.7,-41.7,66.3,-63,95c-2,3.3,-4,7,-6,11c0,7.3,5.7,11,17,11 '
    'c0,0,11,0,11,0c9.3,0,14.3,-0.3,15,-1c5.3,-5.3,10.3,-11,15,-17 '
    'c242.7,-294.7,395.3,-681.7,458,-1161c21.3,-164.7,33.3,-350.7,36,-558 '
    'l0,-${middle + 144}c-2,-159.3,-10,-310.7,-24,-454 '
    'c-53.3,-528,-210,-949.7,-470,-1265c-4.7,-6,-9.7,-11.7,-15,-17 '
    'c-0.7,-0.7,-6.7,-1,-18,-1z';

// Radicals ------------------------------------------------------------------

/// A radical sign with its line, and where the formula under it starts.
typedef Radical = ({OutlineBox box, double advance, double ruleThickness});

/// A radical sign at least [total] ems tall over a formula [bodyWidth] wide.
/// Its bottom is on the baseline.
Radical radicalOfHeight(double total, double bodyWidth, MathSetting setting) {
  final size = setting.size;
  final needed = total / size;
  final (
    String data,
    double height,
    double advance,
    double corner,
  ) = switch (needed) {
    < 1 => (_radicalMain, 1, 0.833, 0.86),
    < 1.2 => (_radicalSize1, 1.2, 1, 1.02),
    < 1.8 => (_radicalSize2, 1.8, 1, 1.01),
    < 2.4 => (_radicalSize3, 2.4, 1, 1.01),
    < 3 => (_radicalSize4, 3, 1, 1.01),
    _ => (_radicalTall((needed * 1000).floor()), needed, 1.056, 0.75),
  };
  final width = advance * size + bodyWidth;
  final ruleThickness = _radicalRule * size;
  return (
    box: OutlineBox(
      data,
      size: size,
      width: width,
      height: height * size,
      depth: 0,
      end: width,
      rule: (start: corner * size, thickness: ruleThickness),
      color: setting.color,
    ),
    advance: advance * size,
    ruleThickness: ruleThickness,
  );
}

const _radicalRule = 0.04;

const _radicalMain =
    'M95,622c-2.7,0,-7.17,-2.7,-13.5,-8c-5.8,-5.3,-9.5,-10,-9.5,-14 '
    'c0,-2,0.3,-3.3,1,-4c1.3,-2.7,23.83,-20.7,67.5,-54 '
    'c44.2,-33.3,65.8,-50.3,66.5,-51c1.3,-1.3,3,-2,5,-2 '
    'c4.7,0,8.7,3.3,12,10s173,378,173,378c0.7,0,35.3,-71,104,-213 '
    'c68.7,-142,137.5,-285,206.5,-429c69,-144,104.5,-217.7,106.5,-221 '
    'c5.3,-9.3,12,-14,20,-14H400000v40H845.2724 '
    's-225.272,467,-225.272,467s-235,486,-235,486c-2.7,4.7,-9,7,-19,7 '
    'c-6,0,-10,-1,-12,-3s-194,-422,-194,-422s-65,47,-65,47z';

const _radicalSize1 =
    'M263,601c0.7,0,18,39.7,52,119c34,79.3,68.167,158.7,102.5,238 '
    'c34.3,79.3,51.8,119.3,52.5,120c340,-704.7,510.7,-1060.3,512,-1067 '
    'c4.7,-7.3,11,-11,19,-11H400000v40H1012.3 '
    's-271.3,567,-271.3,567c-38.7,80.7,-84,175,-136,283 '
    'c-52,108,-89.167,185.3,-111.5,232c-22.3,46.7,-33.8,70.3,-34.5,71 '
    'c-4.7,4.7,-12.3,7,-23,7s-12,-1,-12,-1s-109,-253,-109,-253 '
    'c-72.7,-168,-109.3,-252,-110,-252c-10.7,8,-22,16.7,-34,26 '
    'c-22,17.3,-33.3,26,-34,26s-26,-26,-26,-26s76,-59,76,-59s76,-60,76,-60z';

const _radicalSize2 =
    'M983 10c4,-6.7,10,-10,18,-10 H400000v40H1013.1 '
    's-83.4,268,-264.1,840c-180.7,572,-277,876.3,-289,913 '
    'c-4.7,4.7,-12.7,7,-24,7s-12,0,-12,0c-1.3,-3.3,-3.7,-11.7,-7,-25 '
    'c-35.3,-125.3,-106.7,-373.3,-214,-744c-10,12,-21,25,-33,39s-32,39,-32,39 '
    'c-6,-5.3,-15,-14,-27,-26s25,-30,25,-30c26.7,-32.7,52,-63,76,-91 '
    's52,-60,52,-60s208,722,208,722c56,-175.3,126.3,-397.3,211,-666 '
    'c84.7,-268.7,153.8,-488.2,207.5,-658.5 '
    'c53.7,-170.3,84.5,-266.8,92.5,-289.5z';

const _radicalSize3 =
    'M424,2398c-1.3,-0.7,-38.5,-172,-111.5,-514 '
    'c-73,-342,-109.8,-513.3,-110.5,-514c0,-2,-10.7,14.3,-32,49 '
    'c-4.7,7.3,-9.8,15.7,-15.5,25c-5.7,9.3,-9.8,16,-12.5,20s-5,7,-5,7 '
    'c-4,-3.3,-8.3,-7.7,-13,-13s-13,-13,-13,-13s76,-122,76,-122 '
    's77,-121,77,-121 '
    's209,968,209,968c0,-2,84.7,-361.7,254,-1079 '
    'c169.3,-717.3,254.7,-1077.7,256,-1081c4,-6.7,10,-10,18,-10 '
    'H400000v40H1014.6s-87.3,378.7,-272.6,1166 '
    'c-185.3,787.3,-279.3,1182.3,-282,1185c-2,6,-10,9,-24,9 '
    'c-8,0,-12,-0.7,-12,-2z';

const _radicalSize4 =
    'M473,2713c339.3,-1799.3,509.3,-2700,510,-2702 '
    'c3.3,-7.3,9.3,-11,18,-11 H400000v40H1017.7 '
    's-90.5,478,-276.2,1466c-185.7,988,-279.5,1483,-281.5,1485 '
    'c-2,6,-10,9,-24,9c-8,0,-12,-0.7,-12,-2c0,-1.3,-5.3,-32,-16,-92 '
    'c-50.7,-293.3,-119.7,-693.3,-207,-1200c0,-1.3,-5.3,8.7,-16,30 '
    'c-10.7,21.3,-21.3,42.7,-32,64s-16,33,-16,33s-26,-26,-26,-26 '
    's76,-153,76,-153s77,-151,77,-151c0.7,0.7,35.7,202,105,604 '
    'c67.3,400.7,102,602.7,104,606z';

String _radicalTall(int height) =>
    'M702 0H400000v40H742v${height - 54}l-4 4-4 4 '
    'c-.667.7 -2 1.5-4 2.5s-4.167 1.833-6.5 2.5-5.5 1-9.5 1 '
    'h-12l-28-84c-16.667-52-96.667 -294.333-240-727l-212 -643 -85 170 '
    'c-4-3.333-8.333-7.667-13 -13l-13-13l77-155 77-156 '
    'c66 199.333 139 419.667 219 661 l218 661z';
