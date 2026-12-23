import 'package:flutter/widgets.dart';
import 'package:tagflow/tagflow.dart' show Mark;
import 'package:tagflow_flutter/src/theme.dart';

/// [style] as the person reading wants it: its size at the ambient text
/// scale, and bold when the platform asks for bold text. Show the result
/// with [TextScaler.noScaling].
///
/// Scaling the style rather than the text keeps widgets inside the text
/// from being scaled twice.
TextStyle resolveStyle(BuildContext context, TextStyle style) {
  final size = style.fontSize;
  final weight = style.fontWeight ?? FontWeight.normal;
  return style.copyWith(
    fontSize: size == null
        ? null
        : MediaQuery.textScalerOf(context).scale(size),
    fontWeight:
        MediaQuery.boldTextOf(context) && weight.value < FontWeight.bold.value
        ? FontWeight.bold
        : null,
  );
}

/// How a theme styles marked text.
extension MarkedTextStyle on TagflowTheme {
  /// The style of text with [marks] among text of the style [around].
  TextStyle styleOf(Set<Mark> marks, TextStyle around, {required bool isLink}) {
    var style = around;
    final decorations = <TextDecoration>[?around.decoration];
    for (final mark in marks) {
      switch (mark) {
        case Mark.strong:
          style = style.copyWith(fontWeight: FontWeight.bold);
        case Mark.emphasis:
          style = style.copyWith(fontStyle: FontStyle.italic);
        case Mark.underline:
          decorations.add(TextDecoration.underline);
        case Mark.strikethrough:
          decorations.add(TextDecoration.lineThrough);
        case Mark.code:
          style = codeStyleIn(style);
        case Mark.math:
          break;
        case Mark.superscript || Mark.subscript:
          // A line height of one keeps the line as tall as its other text.
          style = style.copyWith(
            fontSize: (style.fontSize ?? 14) * 0.75,
            height: 1,
          );
      }
    }
    if (isLink) {
      style = style.merge(linkStyle);
      if (linkStyle.decoration case final decoration?) {
        decorations.add(decoration);
      }
    }
    if (decorations.isEmpty) return style;
    return style.copyWith(decoration: TextDecoration.combine(decorations));
  }

  /// The style of code in text of the style [around].
  ///
  /// The code style of the theme goes with its paragraphs, so in a heading
  /// code is as much smaller than the heading as it is than a paragraph.
  TextStyle codeStyleIn(TextStyle around) {
    final (size, body) = (inlineCodeStyle.fontSize, paragraphStyle.fontSize);
    final merged = around.merge(inlineCodeStyle);
    return size == null || body == null
        ? merged
        : merged.copyWith(fontSize: (around.fontSize ?? body) * size / body);
  }
}
