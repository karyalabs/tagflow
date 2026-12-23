import 'package:flutter/widgets.dart';
import 'package:tagflow/tagflow.dart' show CalloutTone;
import 'package:tagflow_flutter/src/code_theme.dart';
import 'package:tagflow_flutter/src/theme.dart';

/// The colors a [TagflowTheme.from] theme is mixed from.
///
/// [light] and [dark] follow GitHub's Markdown colors. Start from one and
/// change what an app's own design sets:
///
/// ```dart
/// final sepia = TagflowPalette.light.copyWith(
///   ink: const Color(0xFF433422),
///   accent: const Color(0xFF9A5B13),
/// );
/// ```
@immutable
class TagflowPalette {
  /// Creates a palette.
  const TagflowPalette({
    required this.ink,
    required this.muted,
    required this.line,
    required this.wash,
    required this.accent,
    required this.tones,
    this.code = TagflowCodeTheme.light,
  });

  /// Dark text on a light page.
  static const light = TagflowPalette(
    ink: Color(0xFF1F2328),
    muted: Color(0xFF59636E),
    line: Color(0xFFD1D9E0),
    wash: Color(0xFFEFF2F5),
    accent: Color(0xFF0969DA),
    tones: {
      CalloutTone.note: Color(0xFF0969DA),
      CalloutTone.tip: Color(0xFF1A7F37),
      CalloutTone.important: Color(0xFF8250DF),
      CalloutTone.warning: Color(0xFF9A6700),
      CalloutTone.caution: Color(0xFFD1242F),
    },
  );

  /// Light text on a dark page.
  static const dark = TagflowPalette(
    ink: Color(0xFFE6EDF3),
    muted: Color(0xFF9198A1),
    line: Color(0xFF3D444D),
    wash: Color(0xFF262C36),
    accent: Color(0xFF4493F8),
    tones: {
      CalloutTone.note: Color(0xFF4493F8),
      CalloutTone.tip: Color(0xFF7EE787),
      CalloutTone.important: Color(0xFFAB7DF8),
      CalloutTone.warning: Color(0xFFE3B341),
      CalloutTone.caution: Color(0xFFF85149),
    },
    code: TagflowCodeTheme.dark,
  );

  /// Text.
  final Color ink;

  /// Secondary text, such as labels and placeholders.
  final Color muted;

  /// Rules: dividers, table borders and the edge of quotes.
  final Color line;

  /// The background of code, table headers and placeholders.
  final Color wash;

  /// Links and checked boxes.
  final Color accent;

  /// The color of callouts, by tone.
  final Map<CalloutTone, Color> tones;

  /// The colors of highlighted code.
  final TagflowCodeTheme code;

  /// A copy with the given colors replaced.
  TagflowPalette copyWith({
    Color? ink,
    Color? muted,
    Color? line,
    Color? wash,
    Color? accent,
    Map<CalloutTone, Color>? tones,
    TagflowCodeTheme? code,
  }) => TagflowPalette(
    ink: ink ?? this.ink,
    muted: muted ?? this.muted,
    line: line ?? this.line,
    wash: wash ?? this.wash,
    accent: accent ?? this.accent,
    tones: tones ?? this.tones,
    code: code ?? this.code,
  );
}
