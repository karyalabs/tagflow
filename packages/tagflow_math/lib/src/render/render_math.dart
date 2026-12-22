import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:tagflow_math/src/layout/box.dart';
import 'package:tagflow_math/src/render/painter.dart';

/// Shows one typeset formula and reports its baseline.
///
/// A formula that is too wide is scaled down to fit, to half its size at
/// most.
final class RenderMath extends RenderBox
    with RelayoutWhenSystemFontsChangeMixin {
  /// Shows [box] at [fontSize].
  RenderMath({
    required this._box,
    required this._fontSize,
    required this._color,
    required this._fallbackStyle,
    required this._devicePixelRatio,
  });

  /// The formula.
  MathBox get box => _box;
  MathBox _box;
  set box(MathBox value) {
    if (value == _box) return;
    _box = value;
    _dropPainter();
    markNeedsLayout();
  }

  /// The size of an em in logical pixels.
  double get fontSize => _fontSize;
  double _fontSize;
  set fontSize(double value) {
    if (value == _fontSize) return;
    _fontSize = value;
    markNeedsLayout();
  }

  /// The color of the formula.
  Color get color => _color;
  Color _color;
  set color(Color value) {
    if (value == _color) return;
    _color = value;
    _repaint();
  }

  /// The font for characters that no bundled font has.
  TextStyle get fallbackStyle => _fallbackStyle;
  TextStyle _fallbackStyle;
  set fallbackStyle(TextStyle value) {
    if (value == _fallbackStyle) return;
    _fallbackStyle = value;
    _repaint();
  }

  /// The number of device pixels in a logical one.
  double get devicePixelRatio => _devicePixelRatio;
  double _devicePixelRatio;
  set devicePixelRatio(double value) {
    if (value == _devicePixelRatio) return;
    _devicePixelRatio = value;
    _repaint();
  }

  void _repaint() {
    _dropPainter();
    markNeedsPaint();
  }

  /// The font size after scaling down to [maxWidth].
  double _fittedFontSize(double maxWidth) {
    final width = _box.width * _fontSize;
    return width > maxWidth && width > 0
        ? _fontSize * max(0.5, maxWidth / width)
        : _fontSize;
  }

  Size _sizeAt(double fontSize) =>
      Size(max(0, _box.width), max(0, _box.height + _box.depth)) * fontSize;

  @override
  double computeMinIntrinsicWidth(double height) => _sizeAt(_fontSize).width;

  @override
  double computeMaxIntrinsicWidth(double height) => _sizeAt(_fontSize).width;

  @override
  double computeMinIntrinsicHeight(double width) =>
      _sizeAt(_fittedFontSize(width)).height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _sizeAt(_fittedFontSize(width)).height;

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(_sizeAt(_fittedFontSize(constraints.maxWidth)));

  @override
  void performLayout() => size = computeDryLayout(constraints);

  @override
  double computeDistanceToActualBaseline(TextBaseline baseline) =>
      _box.height * _fittedFontSize(constraints.maxWidth);

  @override
  double computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) => _box.height * _fittedFontSize(constraints.maxWidth);

  @override
  bool hitTestSelf(Offset position) => true;

  MathPainter? _painter;

  void _dropPainter() {
    _painter?.dispose();
    _painter = null;
  }

  @override
  void systemFontsDidChange() {
    _dropPainter();
    super.systemFontsDidChange();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final fontSize = _fittedFontSize(constraints.maxWidth);
    if (_painter?.fontSize != fontSize) _dropPainter();
    (_painter ??= MathPainter(
      fontSize: fontSize,
      color: _color,
      fallbackStyle: _fallbackStyle,
      devicePixelRatio: _devicePixelRatio,
    )).paint(context.canvas, _box, offset.translate(0, _box.height * fontSize));
  }

  @override
  void dispose() {
    _dropPainter();
    super.dispose();
  }
}
