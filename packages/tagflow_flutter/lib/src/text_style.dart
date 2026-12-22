import 'package:flutter/widgets.dart';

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
