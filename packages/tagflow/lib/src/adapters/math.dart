import 'package:markdown/markdown.dart' as md;
import 'package:meta/meta.dart';

/// The ways math is delimited in text.
@internal
enum MathDelimiter {
  /// `` $`...`$ ``, GitHub's form for TeX that `$...$` cannot hold.
  tickedDollars(r'$`', r'`$'),

  /// `$$...$$`, display math.
  doubleDollars(r'$$', r'$$', isDisplay: true),

  /// `$...$`, inline math.
  dollars(r'$', r'$'),

  /// `\(...\)`, inline math.
  parentheses(r'\(', r'\)'),

  /// `\[...\]`, display math.
  brackets(r'\[', r'\]', isDisplay: true);

  const MathDelimiter(this.open, this.close, {this.isDisplay = false});

  /// The opening delimiter.
  final String open;

  /// The closing delimiter.
  final String close;

  /// Whether the math stands on its own, rather than in a line of text.
  final bool isDisplay;

  /// The TeX in [text] when these delimiters are around all of it.
  String? unwrap(String text) =>
      text.length >= open.length + close.length &&
          text.startsWith(open) &&
          text.endsWith(close)
      ? trimTex(text.substring(open.length, text.length - close.length))
      : null;

  /// Whether all of [source] is one piece of math in these delimiters.
  bool readsWhole(String source) {
    final end = _closeIn(source, open.length);
    return end == source.length - close.length && _accepts(source, 0, end);
  }

  /// The offset of the first closing delimiter in [source] at or after
  /// [from], or -1.
  ///
  /// A backslash keeps the character after it from closing. [dollars] also
  /// stop at a backtick, which they cannot hold.
  int _closeIn(String source, int from) {
    if (this == tickedDollars) return source.indexOf(close, from);
    for (var i = from; i < source.length; i++) {
      if (source.startsWith(close, i)) return i;
      final char = source[i];
      if (char == r'\') i++;
      if (char == '`' && this == dollars) return i;
    }
    return -1;
  }

  /// Whether the text between an opener at [start] and the first closing
  /// delimiter after it, at [end], is math.
  bool _accepts(String source, int start, int end) {
    final content = source.substring(start + open.length, end);
    if (content.trim().isEmpty) return false;
    final after = end + close.length;
    final next = after < source.length ? source[after] : '';
    return switch (this) {
      tickedDollars || parentheses => true,
      dollars => _dollarsHold(source, start, end),
      // Not part of a longer run of dollars, such as a price range.
      doubleDollars =>
        next != r'$' &&
            !content.startsWith(r'$') &&
            (start == 0 || source[start - 1] != r'$'),
      // Escaped brackets are also how Markdown writes literal ones, as in
      // `\[1\]` or `\[link\](url)`.
      brackets => next != '(' && !_word.hasMatch(content),
    };
  }
}

/// Whether the dollars at [start] and [end] in [source], with no other dollar
/// between them, are around math.
///
/// The rules of pandoc, which keep prices as text, made a little stricter
/// for shell variables and ticker symbols: no space inside the dollars, and
/// nothing after them that [mayFollowDollar] rejects.
bool _dollarsHold(String source, int start, int end) =>
    end > start + 1 &&
    source[end] == r'$' &&
    !_isSpace(source[start + 1]) &&
    // A space after a backslash is a TeX space, not one around the math.
    (!_isSpace(source[end - 1]) || source[end - 2] == r'\') &&
    mayFollowDollar(source, end + 1);

/// Whether what is at [offset] in [source] may directly follow the closing
/// dollar of `$...$`.
///
/// An ASCII letter or digit or a `{` may not, so that `$HOME/bin:$PATH`,
/// `$HOME/${USER}` and `$AAPL/$TSLA` stay text, except for the endings
/// people put on math: `$n$th`, `$k$s`. Letters of scripts written without
/// spaces, as in `$x$是`, are fine.
@internal
bool mayFollowDollar(String source, int offset) =>
    offset >= source.length ||
    !_startsWord.hasMatch(source[offset]) ||
    _ending.matchAsPrefix(source, offset) != null;

/// Whether [rest], all there is after a dollar so far, may still grow into
/// an ending that [mayFollowDollar] allows, or into a longer word.
@internal
bool mayBecomeEnding(String rest) =>
    _endings.any((ending) => ending.startsWith(rest));

const _endings = ['th', 'st', 'nd', 'rd', 's'];
final _startsWord = RegExp('[A-Za-z0-9{]');
final _ending = RegExp('(?:${_endings.join('|')})(?![A-Za-z0-9])');

bool _isSpace(String char) => char.trim().isEmpty;

final _word = RegExp(r'^\s*\w*\s*$');

/// Whether [text] starts with an ASCII digit.
@internal
bool isDigit(String text) => text.isNotEmpty && text.codeUnitAt(0) ^ 0x30 <= 9;

/// [tex] without the whitespace around it, which means nothing in TeX,
/// except the space of a trailing `\ `.
@internal
String trimTex(String tex) {
  final trimmed = tex.trim();
  return endsInBackslash(trimmed) && !tex.endsWith(trimmed)
      ? '$trimmed '
      : trimmed;
}

/// Whether [tex] ends in a backslash that is not itself escaped.
@internal
bool endsInBackslash(String tex) {
  var start = tex.length;
  while (start > 0 && tex[start - 1] == r'\') {
    start--;
  }
  return (tex.length - start).isOdd;
}

/// The tag of an inline math element in the parsed Markdown tree. Its TeX
/// is in [mathTex], and display math has a [mathDisplay] attribute.
@internal
const mathTag = 'x-tagflow-math';

/// The tag of a block of display math in the parsed Markdown tree.
@internal
const mathBlockTag = 'x-tagflow-math-block';

/// The attribute that holds the TeX of a math element.
@internal
const mathTex = 'tex';

/// The attribute that marks an inline math element as display math.
@internal
const mathDisplay = 'display';

/// Reads math in a line of text, before any other syntax sees its content.
///
/// An instance belongs to one parse of a document.
@internal
final class InlineMathSyntax extends md.InlineSyntax {
  /// Creates a syntax for math in [delimiter].
  InlineMathSyntax(this.delimiter) : super(RegExp.escape(delimiter.open));

  /// The delimiter this syntax reads.
  final MathDelimiter delimiter;

  // Openers of `_source` between these offsets share a closing delimiter
  // that was already rejected, or have none. Skipping them keeps text with
  // many unclosed openers linear.
  String? _source;
  int _deadFrom = 0;
  int _deadTo = 0;

  @override
  bool tryMatch(md.InlineParser parser, [int? startMatchPos]) {
    final source = parser.source;
    final start = startMatchPos ?? parser.pos;
    if (!source.startsWith(delimiter.open, start)) return false;
    if (identical(source, _source) && start >= _deadFrom && start < _deadTo) {
      return false;
    }
    final contentStart = start + delimiter.open.length;
    final end = delimiter._closeIn(source, contentStart);
    if (end < 0 || !delimiter._accepts(source, start, end)) {
      _source = source;
      _deadFrom = start;
      _deadTo = end < 0 ? source.length : end;
      return false;
    }
    final length = end + delimiter.close.length - start;
    parser
      ..writeText()
      // The source is the element's text, for places that keep only text,
      // such as the description of an image.
      ..addNode(
        md.Element.text(mathTag, source.substring(start, start + length))
          ..attributes[mathTex] = trimTex(source.substring(contentStart, end))
          ..attributes.addAll({if (delimiter.isDisplay) mathDisplay: ''}),
      )
      ..consume(length);
    return true;
  }

  @override
  bool onMatch(md.InlineParser parser, Match match) =>
      throw UnsupportedError('tryMatch does the matching');
}

/// Reads display math that has its lines to itself, on one line or many.
///
/// Like a paragraph it ends at a blank line, which TeX does not allow in
/// display math either, so an opener that is never closed stays text and
/// takes nothing after it along.
///
/// An instance belongs to one parse of a document.
@internal
final class MathBlockSyntax extends md.BlockSyntax {
  /// Creates a syntax for display math in [delimiter].
  MathBlockSyntax(this.delimiter)
    : pattern = RegExp('^ {0,3}${RegExp.escape(delimiter.open)}');

  /// The delimiter this syntax reads.
  final MathDelimiter delimiter;

  @override
  final RegExp pattern;

  // Lines whose first closing delimiter was already rejected or is missing,
  // so that many unclosed openers stay linear.
  final _dead = Expando<bool>();

  @override
  bool canParse(md.BlockParser parser) => _read(parser) != null;

  @override
  md.Node? parse(md.BlockParser parser) {
    final lines = _read(parser)!;
    for (var i = 0; i < lines.length; i++) {
      parser.advance();
    }
    return md.Element.empty(mathBlockTag)
      ..attributes[mathTex] = trimTex(lines.join('\n'));
  }

  /// The lines between the delimiters, or null when this is not math.
  List<String>? _read(md.BlockParser parser) {
    final first = parser.current;
    final opening = pattern.firstMatch(first.content);
    if (opening == null || _dead[first] != null) return null;
    final read = <md.Line>[];
    final lines = <String>[];
    var from = opening.end;
    while (true) {
      final line = parser.peek(read.length);
      if (line == null || line.isBlankLine) break;
      final text = line.content;
      final end = delimiter._closeIn(text, from);
      if (end >= 0) {
        lines.add(text.substring(from, end));
        final rest = text.substring(end + delimiter.close.length);
        if (rest.trim().isEmpty && lines.any((l) => l.trim().isNotEmpty)) {
          return lines;
        }
        break;
      }
      read.add(line);
      lines.add(text.substring(from));
      from = 0;
    }
    _dead[first] = true;
    for (final line in read) {
      _dead[line] = true;
    }
    return null;
  }
}

/// The offsets of the [literal] dollars in Markdown [source] that need a
/// backslash, because they would open math without one.
///
/// Errs on the side of escaping where a `$$` or `` `$ `` follows.
@internal
List<int> dollarsToEscape(String source, Set<int> literal) {
  if (literal.isEmpty) return const [];
  // Where a scan for the end of `$...$` stops.
  final stops = <int>[];
  for (var i = 0; i < source.length; i++) {
    switch (source[i]) {
      case r'\':
        i++;
      case r'$' || '`':
        stops.add(i);
    }
  }
  final lastDouble = source.lastIndexOf(r'$$');
  final lastTicked = source.lastIndexOf(r'`$');
  final escaped = <int>[];
  // From the end, as a dollar that gets a backslash no longer stops the
  // scan from an earlier one.
  int? next;
  for (final at in stops.reversed) {
    final opens =
        next != null &&
        literal.contains(at) &&
        (next > at + 1
            ? _dollarsHold(source, at, next)
            : (source[next] == '`' ? lastTicked > at : lastDouble > at + 1));
    if (opens) {
      escaped.add(at);
    } else {
      next = at;
    }
  }
  return escaped.reversed.toList();
}
