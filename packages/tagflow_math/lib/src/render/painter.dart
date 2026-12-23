import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:tagflow_math/src/ast/nodes.dart';
import 'package:tagflow_math/src/layout/box.dart';
import 'package:tagflow_math/src/layout/outline.dart';

/// Paints [MathBox]es at one font size and color, and keeps the glyphs and
/// outlines it has made for the next frame.
final class MathPainter {
  /// A painter for [fontSize] in logical pixels.
  MathPainter({
    required this.fontSize,
    required this.color,
    required this.fallbackStyle,
    required this.devicePixelRatio,
  });

  /// The size of an em.
  final double fontSize;

  /// The color of everything without a color of its own.
  final Color color;

  /// The font for characters that no bundled font has.
  final TextStyle fallbackStyle;

  /// Used to draw thin lines sharply.
  final double devicePixelRatio;

  final Map<(Object, String, double, int?), ui.Paragraph> _paragraphs = {};
  final Map<OutlineBox, Path> _outlines = {};

  /// Frees the glyphs.
  void dispose() {
    for (final paragraph in _paragraphs.values) {
      paragraph.dispose();
    }
    _paragraphs.clear();
    _outlines.clear();
  }

  /// Paints [box] with its baseline starting at [origin].
  void paint(Canvas canvas, MathBox box, Offset origin) {
    switch (box) {
      case GroupBox(:final children):
        for (final PlacedBox(:box, :dx, :dy) in children) {
          paint(canvas, box, origin + Offset(dx, dy) * fontSize);
        }
      case GlyphBox():
        _paintText(
          canvas,
          _paragraphs[(box.font, box.glyph, box.size, box.color)] ??= _glyph(
            box,
          ),
          origin,
        );
      case FallbackTextBox():
        _paintText(
          canvas,
          _paragraphs[(
            box.variant,
            box.text,
            box.size,
            box.color,
          )] ??= _paragraph(
            box.text,
            fallbackTextStyle(
              fallbackStyle,
              box.variant,
              box.size * fontSize,
            ).copyWith(color: _color(box.color)),
          ),
          origin,
        );
      case RuleBox():
        _paintRule(canvas, _rect(box, origin), box.color);
      case FrameBox():
        _paintFrame(canvas, box, _rect(box, origin));
      case StrokeBox():
        final rect = _rect(box, origin);
        canvas.drawLine(
          box.isRising ? rect.bottomLeft : rect.topLeft,
          box.isRising ? rect.topRight : rect.bottomRight,
          _fill(box.color)
            ..style = PaintingStyle.stroke
            ..strokeWidth = _lineWidth(box.thickness),
        );
      case OutlineBox():
        _paintOutline(canvas, box, _rect(box, origin));
    }
  }

  Rect _rect(MathBox box, Offset origin) => Rect.fromLTRB(
    origin.dx,
    origin.dy - box.height * fontSize,
    origin.dx + box.width * fontSize,
    origin.dy + box.depth * fontSize,
  );

  Color _color(int? argb) => argb == null ? color : Color(argb);

  Paint _fill(int? argb) => Paint()..color = _color(argb);

  // Text ---------------------------------------------------------------------

  void _paintText(Canvas canvas, ui.Paragraph paragraph, Offset origin) =>
      canvas.drawParagraph(
        paragraph,
        origin.translate(0, -paragraph.alphabeticBaseline),
      );

  ui.Paragraph _glyph(GlyphBox box) => _paragraph(
    box.glyph,
    TextStyle(
      inherit: false,
      fontFamily: box.font.family,
      package: 'tagflow_math',
      fontSize: box.size * fontSize,
      color: _color(box.color),
    ),
  );

  static ui.Paragraph _paragraph(String text, TextStyle style) {
    final builder =
        ui.ParagraphBuilder(ui.ParagraphStyle(textDirection: TextDirection.ltr))
          ..pushStyle(style.getTextStyle())
          ..addText(text);
    return builder.build()
      ..layout(const ui.ParagraphConstraints(width: double.infinity));
  }

  // Lines --------------------------------------------------------------------

  /// At least one device pixel, and a whole number of them.
  double _lineWidth(double thickness) {
    final pixels = (thickness * fontSize * devicePixelRatio).round();
    return max(1, pixels) / devicePixelRatio;
  }

  double _snap(double value) =>
      (value * devicePixelRatio).roundToDouble() / devicePixelRatio;

  void _paintRule(Canvas canvas, Rect rect, int? argb) {
    final isHorizontal = rect.width >= rect.height;
    final thickness = isHorizontal ? rect.height : rect.width;
    // Bars of delimiters are thick enough to look sharp as they are, and
    // have to meet the glyphs at their ends.
    if (!isHorizontal && thickness * devicePixelRatio > 1.5) {
      canvas.drawRect(rect, _fill(argb));
      return;
    }
    final line = _lineWidth(thickness / fontSize);
    canvas.drawRect(
      isHorizontal
          ? Rect.fromLTWH(
              rect.left,
              _snap(rect.center.dy - line / 2),
              rect.width,
              line,
            )
          : Rect.fromLTWH(
              _snap(rect.center.dx - line / 2),
              rect.top,
              line,
              rect.height,
            ),
      _fill(argb),
    );
  }

  void _paintFrame(Canvas canvas, FrameBox box, Rect rect) {
    final outer = Rect.fromLTRB(
      _snap(rect.left),
      _snap(rect.top),
      _snap(rect.right),
      _snap(rect.bottom),
    );
    final line = _lineWidth(box.thickness);
    canvas.drawRect(
      outer.deflate(line / 2),
      _fill(box.color)
        ..style = PaintingStyle.stroke
        ..strokeWidth = line,
    );
  }

  // Outlines -----------------------------------------------------------------

  void _paintOutline(Canvas canvas, OutlineBox box, Rect rect) {
    final path = _outlines[box] ??= _outline(box);
    final rule = box.rule;
    if (rule == null) {
      canvas.drawPath(path.shift(rect.topLeft), _fill(box.color));
      return;
    }
    // The line of a radical is drawn again on whole pixels, over the one in
    // the outline.
    final top = _snap(rect.top);
    canvas
      ..drawPath(path.shift(Offset(rect.left, top)), _fill(box.color))
      ..drawRect(
        Rect.fromLTRB(
          rect.left + rule.start * fontSize,
          top,
          rect.right,
          top + _lineWidth(rule.thickness),
        ),
        _fill(box.color),
      );
  }

  Path _outline(OutlineBox box) {
    final width = box.width * fontSize;
    final unit = box.size * fontSize / 1000;
    if (box.anchor == OutlineAnchor.fill) {
      final height = (box.height + box.depth) * fontSize;
      return outlinePath(
        box.data,
        x: (x) => x / box.dataWidth * width,
        y: (y) => y / box.dataHeight * height,
      );
    }
    final free = width - box.dataWidth * unit;
    final shift = switch (box.anchor) {
      OutlineAnchor.right => free,
      OutlineAnchor.middle => free / 2,
      OutlineAnchor.left || OutlineAnchor.fill => 0,
    };
    // Long shapes end in straight lines, so cutting them short is a matter
    // of moving the points at the far end.
    final start = box.start * fontSize;
    final end = min(box.end * fontSize, width);
    return outlinePath(
      box.data,
      x: (x) => clampDouble(x * unit + shift, start, max(start, end)),
      y: (y) => y * unit,
    );
  }
}

/// The style of characters that no bundled font has.
TextStyle fallbackTextStyle(
  TextStyle style,
  MathVariant variant,
  double fontSize,
) => TextStyle(
  inherit: false,
  fontFamily: style.fontFamily,
  fontFamilyFallback: style.fontFamilyFallback,
  fontSize: fontSize,
  fontWeight: variant == MathVariant.bold ? FontWeight.bold : null,
  fontStyle: variant == MathVariant.italic ? FontStyle.italic : null,
);
