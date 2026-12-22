import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart' show TagflowSelectable;
import 'package:tagflow_math/src/ast/nodes.dart';
import 'package:tagflow_math/src/layout/box.dart';
import 'package:tagflow_math/src/layout/typesetter.dart';
import 'package:tagflow_math/src/parser/parser.dart';
import 'package:tagflow_math/src/render/painter.dart';
import 'package:tagflow_math/src/render/render_math.dart';
import 'package:tagflow_math/src/speech/speech.dart';

/// Shows LaTeX math.
///
/// ```dart
/// TagflowMath(r'x = \frac{-b \pm \sqrt{b^2 - 4ac}}{2a}', display: true)
/// ```
///
/// Source that cannot be read never throws; it is shown as it was written.
/// Screen readers get a spoken form of the formula unless there is a
/// [semanticsLabel].
///
/// Selected with the text around it, it copies as its LaTeX source.
///
/// The widget reports its baseline, so it lines up with text. For math in a
/// sentence, [span] also lets long formulas wrap.
class TagflowMath extends StatefulWidget {
  /// Shows [tex], without its `$` signs.
  const TagflowMath(
    this.tex, {
    this.display = false,
    this.style,
    this.textScaler,
    this.alignment = Alignment.center,
    this.semanticsLabel,
    super.key,
  });

  /// The LaTeX source.
  final String tex;

  /// Whether the formula stands on its own line.
  ///
  /// It is then set larger, with limits above and below its operators, and
  /// takes the full width. A formula that is too wide scrolls. Otherwise it is
  /// as wide as the formula, and one that is too wide is scaled down.
  final bool display;

  /// The color and font size, over those of the [DefaultTextStyle].
  ///
  /// Math letters are drawn 1.21 times as large as [TextStyle.fontSize],
  /// which gives them the height of the letters in most text fonts.
  final TextStyle? style;

  /// How to scale the font size, or null for the scale of the [MediaQuery].
  final TextScaler? textScaler;

  /// Where a [display] formula goes in the width it has.
  final AlignmentGeometry alignment;

  /// What screen readers say, or null for a description of the formula in
  /// English.
  final String? semanticsLabel;

  /// The formula as part of a [Text.rich], where lines may break after its
  /// relations and binary operators.
  ///
  /// Pass the [style] of the text around it. Text scales the widgets inside
  /// it, so the span does not scale itself unless given a [textScaler].
  static InlineSpan span(
    String tex, {
    TextStyle? style,
    TextScaler textScaler = TextScaler.noScaling,
    String? semanticsLabel,
  }) {
    final pieces = _typesetter(style).layoutPieces(parseMath(tex));
    // Keeps the pieces in order in text that reads from the right.
    final isIsolated = pieces.length > 1;
    return TextSpan(
      children: [
        if (isIsolated) const TextSpan(text: Unicode.LRI),
        for (final (index, piece) in pieces.indexed)
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            // Copied as its source, by the first piece for all of them.
            child: TagflowSelectable(
              text: index == 0 ? '\$$tex\$' : '',
              child: _Formula(
                piece.box,
                style: style,
                textScaler: textScaler,
                isLabelSpoken: semanticsLabel == null,
                label: semanticsLabel == null
                    ? describeMath(piece.source)
                    : index == 0
                    ? semanticsLabel
                    : null,
              ),
            ),
          ),
        if (isIsolated) const TextSpan(text: Unicode.PDI),
      ],
    );
  }

  @override
  State<TagflowMath> createState() => _TagflowMathState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(StringProperty('tex', tex))
      ..add(FlagProperty('display', value: display, ifTrue: 'display'));
  }
}

class _TagflowMathState extends State<TagflowMath> {
  late MathNode _node = parseMath(widget.tex);
  late String _spoken = describeMath(_node);
  MathBox? _box;
  TextStyle? _boxStyle;

  @override
  void didUpdateWidget(TagflowMath oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tex != widget.tex) {
      _node = parseMath(widget.tex);
      _spoken = describeMath(_node);
      _box = null;
    }
    if (oldWidget.display != widget.display) _box = null;
  }

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(widget.style);
    if (style.fontFamily != _boxStyle?.fontFamily) _box = null;
    _boxStyle = style;
    final formula = _Formula(
      _box ??= _typesetter(style).layout(_node, isDisplay: widget.display),
      style: style,
      textScaler: widget.textScaler,
      isLabelSpoken: widget.semanticsLabel == null,
      label: widget.semanticsLabel ?? _spoken,
    );
    if (!widget.display) {
      return TagflowSelectable(text: '\$${widget.tex}\$', child: formula);
    }
    return Align(
      alignment: widget.alignment,
      heightFactor: 1,
      // Math reads from the left everywhere, so scrolling starts there.
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: TagflowSelectable(
            text: '\$\$${widget.tex}\$\$',
            child: formula,
          ),
        ),
      ),
    );
  }
}

Typesetter _typesetter(TextStyle? style) => Typesetter(
  measureText: (text, variant) {
    const size = 100.0;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: fallbackTextStyle(style ?? const TextStyle(), variant, size),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = painter.width / size;
    painter.dispose();
    return width;
  },
);

/// A typeset formula in the style of the text around it, with its label.
class _Formula extends StatelessWidget {
  const _Formula(
    this.box, {
    required this.style,
    required this.textScaler,
    required this.label,
    required this.isLabelSpoken,
  });

  final MathBox box;
  final TextStyle? style;
  final TextScaler? textScaler;
  final String? label;

  /// Whether the label describes the formula, rather than coming from the
  /// app.
  final bool isLabelSpoken;

  /// Makes Computer Modern, with its small letters, match common text fonts.
  /// The same as in KaTeX.
  static const _letterScale = 1.21;

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.merge(this.style);
    final scaler = textScaler ?? MediaQuery.textScalerOf(context);
    final math = _MathBox(
      box: box,
      fontSize: scaler.scale(style.fontSize ?? kDefaultFontSize) * _letterScale,
      color: style.color ?? const Color(0xFF000000),
      fallbackStyle: style,
      devicePixelRatio: MediaQuery.maybeDevicePixelRatioOf(context) ?? 1,
    );
    if (label == null || label!.isEmpty) return math;
    return Semantics(
      label: label,
      // The spoken form is English.
      textDirection: isLabelSpoken
          ? TextDirection.ltr
          : Directionality.maybeOf(context) ?? TextDirection.ltr,
      child: math,
    );
  }
}

class _MathBox extends LeafRenderObjectWidget {
  const _MathBox({
    required this.box,
    required this.fontSize,
    required this.color,
    required this.fallbackStyle,
    required this.devicePixelRatio,
  });

  final MathBox box;
  final double fontSize;
  final Color color;
  final TextStyle fallbackStyle;
  final double devicePixelRatio;

  @override
  RenderMath createRenderObject(BuildContext context) => RenderMath(
    box: box,
    fontSize: fontSize,
    color: color,
    fallbackStyle: fallbackStyle,
    devicePixelRatio: devicePixelRatio,
  );

  @override
  void updateRenderObject(BuildContext context, RenderMath renderObject) {
    renderObject
      ..box = box
      ..fontSize = fontSize
      ..color = color
      ..fallbackStyle = fallbackStyle
      ..devicePixelRatio = devicePixelRatio;
  }
}
