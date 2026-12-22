import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/widgets.dart';
import 'package:tagflow/code.dart' show TokenKind;

/// The colors of highlighted code: a style for each [TokenKind].
///
/// Each style is merged onto the theme's code block style, so it usually
/// sets only a color, a weight or a background. Font sizes are left to the
/// code block style, which follows the text scale. A kind with no style
/// renders as plain code.
///
/// ```dart
/// theme.copyWith(
///   codeTheme: TagflowCodeTheme.dark.merge({
///     TokenKind.comment: const TextStyle(fontStyle: FontStyle.italic),
///   }),
/// )
/// ```
@immutable
final class TagflowCodeTheme {
  /// Creates a code theme from a style per token kind.
  const TagflowCodeTheme(this.styles);

  /// Unstyled code: highlighting off while a highlighter still runs.
  static const plain = TagflowCodeTheme({});

  /// GitHub's light palette.
  static const light = TagflowCodeTheme({
    TokenKind.keyword: TextStyle(color: Color(0xFFCF222E)),
    TokenKind.type: TextStyle(color: Color(0xFF953800)),
    TokenKind.function: TextStyle(color: Color(0xFF8250DF)),
    TokenKind.variable: TextStyle(color: Color(0xFF953800)),
    TokenKind.constant: TextStyle(color: Color(0xFF0550AE)),
    TokenKind.string: TextStyle(color: Color(0xFF0A3069)),
    TokenKind.number: TextStyle(color: Color(0xFF0550AE)),
    TokenKind.comment: TextStyle(color: Color(0xFF59636E)),
    TokenKind.operator: TextStyle(color: Color(0xFFCF222E)),
    TokenKind.tag: TextStyle(color: Color(0xFF116329)),
    TokenKind.attribute: TextStyle(color: Color(0xFF0550AE)),
    TokenKind.meta: TextStyle(color: Color(0xFF8250DF)),
    TokenKind.heading: TextStyle(
      color: Color(0xFF0550AE),
      fontWeight: FontWeight.w600,
    ),
    TokenKind.inserted: TextStyle(
      color: Color(0xFF116329),
      backgroundColor: Color(0xFFDAFBE1),
    ),
    TokenKind.deleted: TextStyle(
      color: Color(0xFF82071E),
      backgroundColor: Color(0xFFFFEBE9),
    ),
  });

  /// GitHub's dark palette.
  static const dark = TagflowCodeTheme({
    TokenKind.keyword: TextStyle(color: Color(0xFFFF7B72)),
    TokenKind.type: TextStyle(color: Color(0xFFFFA657)),
    TokenKind.function: TextStyle(color: Color(0xFFD2A8FF)),
    TokenKind.variable: TextStyle(color: Color(0xFFFFA657)),
    TokenKind.constant: TextStyle(color: Color(0xFF79C0FF)),
    TokenKind.string: TextStyle(color: Color(0xFFA5D6FF)),
    TokenKind.number: TextStyle(color: Color(0xFF79C0FF)),
    TokenKind.comment: TextStyle(color: Color(0xFF9198A1)),
    TokenKind.operator: TextStyle(color: Color(0xFFFF7B72)),
    TokenKind.tag: TextStyle(color: Color(0xFF7EE787)),
    TokenKind.attribute: TextStyle(color: Color(0xFF79C0FF)),
    TokenKind.meta: TextStyle(color: Color(0xFFD2A8FF)),
    TokenKind.heading: TextStyle(
      color: Color(0xFF79C0FF),
      fontWeight: FontWeight.w600,
    ),
    TokenKind.inserted: TextStyle(
      color: Color(0xFFAFF5B4),
      backgroundColor: Color(0xFF033A16),
    ),
    TokenKind.deleted: TextStyle(
      color: Color(0xFFFFDCD7),
      backgroundColor: Color(0xFF67060C),
    ),
  });

  /// The style of each token kind.
  final Map<TokenKind, TextStyle> styles;

  /// The style of tokens of [kind], or null to render them plain.
  TextStyle? styleOf(TokenKind kind) => styles[kind];

  /// A copy with [overrides] merged onto the styles of their kinds.
  TagflowCodeTheme merge(Map<TokenKind, TextStyle> overrides) =>
      TagflowCodeTheme({
        ...styles,
        for (final MapEntry(key: kind, value: style) in overrides.entries)
          kind: styles[kind]?.merge(style) ?? style,
      });

  /// The theme [t] of the way from this to [other].
  TagflowCodeTheme lerp(TagflowCodeTheme other, double t) => TagflowCodeTheme({
    for (final kind in TokenKind.values)
      if (styles[kind] != null || other.styles[kind] != null)
        kind: TextStyle.lerp(styles[kind], other.styles[kind], t)!,
  });

  @override
  bool operator ==(Object other) =>
      other is TagflowCodeTheme && mapEquals(other.styles, styles);

  @override
  int get hashCode => Object.hashAllUnordered(
    styles.entries.map((entry) => Object.hash(entry.key, entry.value)),
  );
}
