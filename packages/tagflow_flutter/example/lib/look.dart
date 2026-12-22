import 'package:flutter/widgets.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';

/// The looks the app can switch between, each one a [TagflowTheme] made
/// from a few choices with [TagflowTheme.from].
enum Look {
  /// The default palette, set in Inter.
  plain('Plain', fontFamily: 'Inter'),

  /// A serif on warm paper, for long reading.
  book('Book', fontFamily: 'Literata'),

  /// Small and tight with monospace headings, for reference material.
  dense('Dense', fontFamily: 'JetBrains Mono');

  const Look(this.label, {required this.fontFamily});

  final String label;

  /// The font that sets this look apart.
  final String fontFamily;

  TagflowTheme theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    const code = TextStyle(fontFamily: 'JetBrains Mono');
    return switch (this) {
      plain => TagflowTheme.from(
        palette: dark ? TagflowPalette.dark : TagflowPalette.light,
        body: const TextStyle(fontFamily: 'Inter', height: 1.6),
        heading: const TextStyle(letterSpacing: -0.4),
        code: code,
      ),
      book => TagflowTheme.from(
        palette: dark ? _lamplight : _paper,
        body: const TextStyle(
          fontFamily: 'Literata',
          fontSize: 18,
          height: 1.65,
        ),
        code: code,
        headingScale: const [2, 1.4, 1.2, 1, 1, 0.9],
      ),
      dense => TagflowTheme.from(
        palette: dark ? _terminal : _manual,
        body: const TextStyle(fontFamily: 'Inter', fontSize: 14, height: 1.5),
        heading: const TextStyle(fontFamily: 'JetBrains Mono'),
        code: code,
        headingScale: const [1.4, 1.15, 1, 1, 1, 0.9],
      ).copyWith(headingSpacing: 18),
    };
  }

  /// The color behind the content.
  Color page(Brightness brightness) => switch ((this, brightness)) {
    (plain || dense, Brightness.light) => const Color(0xFFFFFFFF),
    (book, Brightness.light) => const Color(0xFFFBF6EC),
    (plain, Brightness.dark) => const Color(0xFF0D1117),
    (book, Brightness.dark) => const Color(0xFF1B1712),
    (dense, Brightness.dark) => const Color(0xFF0A0E10),
  };
}

final _paper = TagflowPalette.light.copyWith(
  ink: const Color(0xFF33291C),
  muted: const Color(0xFF75654F),
  line: const Color(0xFFE0D4BD),
  wash: const Color(0xFFF3EBDB),
  accent: const Color(0xFF9A4A1C),
);

final _lamplight = TagflowPalette.dark.copyWith(
  ink: const Color(0xFFE6DAC6),
  muted: const Color(0xFFA69781),
  line: const Color(0xFF40372C),
  wash: const Color(0xFF29231B),
  accent: const Color(0xFFE3A56C),
);

final _manual = TagflowPalette.light.copyWith(
  ink: const Color(0xFF15191C),
  line: const Color(0xFFD8DEE2),
  wash: const Color(0xFFF1F4F5),
  accent: const Color(0xFF08756A),
);

final _terminal = TagflowPalette.dark.copyWith(
  ink: const Color(0xFFD5DDE1),
  line: const Color(0xFF283237),
  wash: const Color(0xFF141B1F),
  accent: const Color(0xFF4FD1C0),
);
