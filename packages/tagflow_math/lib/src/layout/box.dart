import 'package:tagflow_math/src/ast/nodes.dart';
import 'package:tagflow_math/src/layout/metrics.dart';

/// A piece of a typeset formula.
///
/// Sizes are in ems of the formula's font size, so one layout serves every
/// size. Colors are `0xAARRGGBB`, or null for the color of the formula.
sealed class MathBox {
  const MathBox({
    required this.width,
    required this.height,
    required this.depth,
  });

  /// The advance width.
  final double width;

  /// How far it reaches above the baseline.
  final double height;

  /// How far it reaches below the baseline.
  final double depth;

  /// The part of the width that a subscript tucks under.
  double get italic => 0;
}

/// One glyph of a bundled font.
final class GlyphBox extends MathBox {
  /// The [glyph] of [font] at [size] ems.
  ///
  /// Slanted glyphs are wider than their advance by the italic correction,
  /// unless [isWord] is set.
  factory GlyphBox(
    String glyph,
    MathFont font,
    GlyphMetrics metrics, {
    required double size,
    int? color,
    bool isWord = false,
  }) {
    final italic = isWord ? 0.0 : metrics.italic * size;
    return GlyphBox._(
      glyph,
      font,
      size: size,
      color: color,
      italic: italic,
      skew: metrics.skew * size,
      width: metrics.width * size + italic,
      height: metrics.height * size,
      depth: metrics.depth * size,
    );
  }

  const GlyphBox._(
    this.glyph,
    this.font, {
    required this.size,
    required this.color,
    required this.italic,
    required this.skew,
    required super.width,
    required super.height,
    required super.depth,
  });

  /// The character.
  final String glyph;

  /// Its font.
  final MathFont font;

  /// The font size.
  final double size;

  /// The color.
  final int? color;

  @override
  final double italic;

  /// How far right of the middle an accent goes.
  final double skew;
}

/// Characters that no bundled font has, set in the font of the text around
/// the formula.
final class FallbackTextBox extends MathBox {
  /// Shows [text] at [size] ems. [width] is measured.
  const FallbackTextBox(
    this.text, {
    required this.variant,
    required this.size,
    required super.width,
    this.color,
  }) : super(height: 0.8 * size, depth: 0.2 * size);

  /// The characters.
  final String text;

  /// The alphabet, for its weight and slant.
  final MathVariant variant;

  /// The font size.
  final double size;

  /// The color.
  final int? color;
}

/// A filled rectangle, such as a fraction bar.
final class RuleBox extends MathBox {
  /// A rectangle that sits on the baseline.
  const RuleBox({required super.width, required super.height, this.color})
    : super(depth: 0);

  /// The color.
  final int? color;
}

/// The border of `\boxed`.
final class FrameBox extends MathBox {
  /// A frame with lines [thickness] wide, inside its edges.
  const FrameBox({
    required super.width,
    required super.height,
    required super.depth,
    required this.thickness,
    this.color,
  });

  /// The width of the lines.
  final double thickness;

  /// The color.
  final int? color;
}

/// The strokes of `\cancel`, from corner to corner.
final class StrokeBox extends MathBox {
  /// Strokes [thickness] wide.
  const StrokeBox({
    required super.width,
    required super.height,
    required super.depth,
    required this.thickness,
    required this.isRising,
    this.color,
  });

  /// The width of the stroke.
  final double thickness;

  /// Whether it goes from the bottom left to the top right.
  final bool isRising;

  /// The color.
  final int? color;
}

/// Which part of a stretched outline keeps its shape.
enum OutlineAnchor {
  /// The left end; the right end is cut to the width.
  left,

  /// The middle; both ends are cut.
  middle,

  /// The right end; the left end is cut.
  right,

  /// Nothing: the outline is scaled to the box.
  fill,
}

/// A stretchy shape drawn from an outline, such as a radical sign.
///
/// The outline sits with its top left corner at the top left of the box.
final class OutlineBox extends MathBox {
  /// Draws [data], SVG path data with 1000 units to the em.
  const OutlineBox(
    this.data, {
    required super.width,
    required super.height,
    required super.depth,
    required this.size,
    this.anchor = OutlineAnchor.left,
    this.dataWidth = 400000,
    this.dataHeight = 1000,
    this.start = 0,
    this.end = double.infinity,
    this.rule,
    this.color,
  });

  /// The path data.
  final String data;

  /// The scale of the outline, in ems.
  final double size;

  /// The part that keeps its shape.
  final OutlineAnchor anchor;

  /// The width of the outline in its own units.
  final double dataWidth;

  /// The height of the outline in its own units, for [OutlineAnchor.fill].
  final double dataHeight;

  /// Where the outline is cut on the left.
  final double start;

  /// Where the outline is cut on the right, at most [width].
  final double end;

  /// The line along the top of a radical, drawn as sharply as a [RuleBox]:
  /// where it starts, and how thick it is.
  final ({double start, double thickness})? rule;

  /// The color.
  final int? color;
}

/// A box placed in a [GroupBox].
final class PlacedBox {
  /// Puts [box] at [dx] and [dy], with y down from the group's baseline.
  const PlacedBox(this.box, {this.dx = 0, this.dy = 0});

  /// The box.
  final MathBox box;

  /// The distance from the left edge of the group.
  final double dx;

  /// The distance of its baseline below the group's.
  final double dy;
}

/// Boxes placed relative to one baseline.
final class GroupBox extends MathBox {
  /// A group with a set size.
  const GroupBox(
    this.children, {
    required super.width,
    required super.height,
    required super.depth,
    this.italic = 0,
  });

  /// A group that is as tall as what it holds, and [width] wide or as wide as
  /// what it holds.
  factory GroupBox.around(
    List<PlacedBox> children, {
    double? width,
    double italic = 0,
  }) {
    var right = 0.0;
    var height = double.negativeInfinity;
    var depth = double.negativeInfinity;
    for (final PlacedBox(:box, :dx, :dy) in children) {
      if (dx + box.width > right) right = dx + box.width;
      if (box.height - dy > height) height = box.height - dy;
      if (box.depth + dy > depth) depth = box.depth + dy;
    }
    return GroupBox(
      children,
      width: width ?? right,
      height: children.isEmpty ? 0 : height,
      depth: children.isEmpty ? 0 : depth,
      italic: italic,
    );
  }

  /// Boxes side by side on the baseline.
  factory GroupBox.row(List<MathBox> boxes) {
    var x = 0.0;
    var height = 0.0;
    var depth = 0.0;
    final children = <PlacedBox>[];
    for (final box in boxes) {
      children.add(PlacedBox(box, dx: x));
      x += box.width;
      if (box.height > height) height = box.height;
      if (box.depth > depth) depth = box.depth;
    }
    return GroupBox(children, width: x, height: height, depth: depth);
  }

  /// Empty space.
  const GroupBox.space(double width)
    : this(const [], width: width, height: 0, depth: 0);

  /// The boxes.
  final List<PlacedBox> children;

  @override
  final double italic;
}
