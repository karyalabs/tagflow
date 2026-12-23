import 'package:tagflow_math/src/ast/nodes.dart';

/// A letter with an accent, which the fonts draw as two glyphs.
typedef AccentedLetter = ({String base, MathAccentKind accent});

/// The accented letters of Latin alphabets, for words in `\text`.
final Map<String, AccentedLetter> accentedLetters = {
  for (final MapEntry(key: accent, value: letters) in _letters.entries)
    for (final pair in letters.split(' '))
      pair[0]: (base: pair[1], accent: accent),
};

/// The letter that puts [accent] on [base], or null when there is none.
String? accentedLetter(String base, MathAccentKind accent) =>
    _composed[(base: _dotless[base] ?? base, accent: accent)];

final Map<AccentedLetter, String> _composed = {
  for (final MapEntry(:key, :value) in accentedLetters.entries) value: key,
};

const _dotless = {'i': 'ı', 'j': 'ȷ'};

/// Each accented letter, followed by the letter it goes on.
const _letters = {
  MathAccentKind.acute:
      'áa ée íı óo úu ýy ćc ĺl ńn ŕr śs źz '
      'ÁA ÉE ÍI ÓO ÚU ÝY ĆC ĹL ŃN ŔR ŚS ŹZ',
  MathAccentKind.grave: 'àa èe ìı òo ùu ÀA ÈE ÌI ÒO ÙU',
  MathAccentKind.hat:
      'âa êe îı ôo ûu ĉc ĝg ĥh ĵȷ ŝs ŵw ŷy '
      'ÂA ÊE ÎI ÔO ÛU ĈC ĜG ĤH ĴJ ŜS ŴW ŶY',
  MathAccentKind.tilde: 'ãa ĩı ñn õo ũu ÃA ĨI ÑN ÕO ŨU',
  MathAccentKind.doubleDot: 'äa ëe ïı öo üu ÿy ÄA ËE ÏI ÖO ÜU ŸY',
  MathAccentKind.ring: 'åa ůu ÅA ŮU',
  MathAccentKind.check: 'čc ěe ňn řr šs žz ČC ĎD ĚE ŇN ŘR ŠS ŤT ŽZ',
  MathAccentKind.breve: 'ăa ğg ŏo ŭu ĂA ĞG ŎO ŬU',
  MathAccentKind.bar: 'āa ēe īı ōo ūu ĀA ĒE ĪI ŌO ŪU',
  MathAccentKind.dot: 'ċc ėe ġg żz ĊC ĖE ĠG İI ŻZ',
};
