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

  /// Whether the delimiters are also how Markdown escapes brackets.
  bool get isEscape => this == parentheses || this == brackets;

  /// The TeX in [text] when these delimiters are around all of it.
  String? unwrap(String text) =>
      text.length >= open.length + close.length &&
          text.startsWith(open) &&
          text.endsWith(close)
      ? trimTex(text.substring(open.length, text.length - close.length))
      : null;

  /// Whether all of [source] is one piece of math in these delimiters when it
  /// stands between [before] and [after].
  bool readsWhole(String source, {String before = '', String after = ''}) {
    final text = '$before$source$after';
    final start = before.length;
    final end = _closeIn(text, start + open.length);
    return end == start + source.length - close.length &&
        (_accepts(text, start, end) ?? false);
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

  /// The offset of the last opener of [source] from the one at [start] to
  /// [end]. In dollars there is only that one.
  int _lastOpenIn(String source, int start, int end) {
    var last = start;
    if (!isEscape) return last;
    for (var i = start + open.length; i < end; i++) {
      if (source.startsWith(open, i)) last = i;
      if (source[i] == r'\') i++;
    }
    return last;
  }

  /// Whether the text between an opener at [start] and the first closing
  /// delimiter after it, at [end], is math, or null when it does not tell.
  bool? _accepts(String source, int start, int end) {
    final content = source.substring(start + open.length, end);
    if (content.trim().isEmpty) return false;
    final after = end + close.length;
    final next = after < source.length ? source[after] : '';
    return switch (this) {
      tickedDollars => true,
      dollars => dollarsHold(source, start, end),
      // Not part of a longer run of dollars, such as a price range.
      doubleDollars =>
        next != r'$' &&
            !content.startsWith(r'$') &&
            (start == 0 || source[start - 1] != r'$'),
      parentheses => _isTex(content),
      // Not the text of an escaped link, as in `\[link\](url)`.
      brackets => next == '(' ? false : _isTex(content),
    };
  }
}

/// Whether [content], from between `\(` and `\)` or `\[` and `\]`, is TeX, or
/// null when it does not tell.
///
/// Escaped brackets are also how Markdown writes plain ones, and many
/// converters escape every bracket, as in `\[BREAKING CHANGE\]`,
/// `\(see below\)` and `\[default: 5\]`. So math needs a sign of TeX:
///
/// - a command, such as `\frac`, or a `\{`, which few converters write;
/// - a `^` or `_` after what it belongs to, as in `x^2` and `a_1`, but not
///   in `[^1]` and `snake_case`;
/// - an operator between its operands, as in `x = 5` and `n-1`, but not in
///   `n/a`, `24/7` and `A-Z`;
/// - brackets that are not escaped, as in `f(x)` and `|x|`.
///
/// The last two count only without words, which are three letters or more. A
/// word and no sign make text. The rest is undecided, such as `PV = nRT`,
/// `2n` and `x`, see [_isMathAfter].
bool? _isTex(String content) {
  final escapes = _escape.allMatches(content);
  if (escapes.any((match) => _isCommand.hasMatch(match[1]!))) return true;
  final plain = content.replaceAll(_escape, ' ');
  if (_script.hasMatch(plain)) return true;
  final hasSign =
      _operation.hasMatch(plain) ||
      _difference.hasMatch(plain) ||
      _brackets.hasMatch(plain);
  final hasWord = _word.hasMatch(plain);
  return hasSign == hasWord ? null : hasSign;
}

/// Whether [content], for which [_isTex] is undecided, is math in `\(...\)`
/// after the text [before], in which the last escaped brackets that told
/// [wereMath], if any did.
///
/// Without those only a variable is math, as models write `\(x\)`. Anything
/// else stays text, which loses nothing: `\(2n\)` shows as "(2n)". So does a
/// letter right after a word, as in `file\(s\)`.
bool _isMathAfter(String before, String content, {required bool? wereMath}) {
  final isVariable = _variable.hasMatch(content);
  if (isVariable && _wordAtEnd.hasMatch(before)) return false;
  return wereMath ?? isVariable;
}

final _escape = RegExp(r'\\([\s\S])');
final _isCommand = RegExp('[A-Za-z{]');
final _word = RegExp(r'\p{L}{3}', unicode: true);
final _wordAtEnd = RegExp(r'[\p{L}\p{N}_]$', unicode: true);

/// A variable, such as `x` or `y'`.
final _variable = RegExp(r"^\s*[A-Za-z\p{Script=Greek}]'*\s*$", unicode: true);

final _script = RegExp(
  r"[\p{L}\p{N})}\]|!']\^"
  r'|(?:(?<![\p{L}\p{N}_])\p{L}|[)}\]])_[\p{L}\p{N}{]',
  unicode: true,
);

final _operation = RegExp(
  r"[\p{L}\p{N})}\]|'%]\s*(?:[=<>*]|\+(?!\+)|(?![<=>+|~])\p{Sm})"
  r'\s*[-+]?[\p{L}\p{N}({\[|.]',
  unicode: true,
);

/// A minus or slash next to a variable, unlike those in ranges and words.
final _difference = RegExp(
  r'(?<![\p{L}\p{N}])[a-zA-Z]\s*[-/]\s*\d'
  r'|\d\s*[-/]\s*[a-z](?!\p{L})'
  r'|(?<![\p{L}\p{N}])[a-z]\s+[-/]\s+[a-z](?!\p{L})',
  unicode: true,
);

final _brackets = RegExp(
  r"(?:^|[\s\p{N},=(\-]|(?<!\p{L})\p{L}'*)\([^()]"
  r'|^\s*\|[^|]+\|',
  unicode: true,
);

/// Whether the dollars at [start] and [end] in [source], with no other dollar
/// between them, are around math.
///
/// The rules of pandoc, which keep prices as text, made a little stricter
/// for shell variables, ticker symbols and amounts such as `5$`:
///
/// - no space just inside the dollars;
/// - no ASCII letter or digit or `{` after them, so that `$HOME/bin:$PATH`,
///   `$HOME/${USER}` and `$AAPL/$TSLA` stay text, except for the endings
///   people put on math: `$n$th`, `$k$s`. Letters of scripts written without
///   spaces, as in `$x$是`, are fine;
/// - no `(` after them that starts another command, as in `$(pwd)/$(id)`;
/// - no digit before both of them, as in `5$-10$`;
/// - every bracket between them has its other half, unlike in `$10 (10$)`.
///
/// TeX with a command, such as `\times`, needs only the first two.
@internal
bool dollarsHold(String source, int start, int end) {
  if (!_mayHold(source, start, end)) return false;
  final content = source.substring(start + 1, end);
  return _command.hasMatch(content) ||
      !(source.startsWith('(', end + 1) && _substitution.hasMatch(content)) &&
          !(start > 0 &&
              _digit.hasMatch(source[start - 1]) &&
              _digit.hasMatch(source[end - 1])) &&
          _isPaired(content);
}

/// The rules of [dollarsHold] that do not depend on all that is between the
/// dollars.
bool _mayHold(String source, int start, int end) =>
    end > start + 1 &&
    source[end] == r'$' &&
    !_isSpace(source[start + 1]) &&
    // A space after a backslash is a TeX space, not one around the math.
    (!_isSpace(source[end - 1]) || source[end - 2] == r'\') &&
    (end + 1 == source.length ||
        !_startsWord.hasMatch(source[end + 1]) ||
        _ending.matchAsPrefix(source, end + 1) != null);

final _command = RegExp(r'\\[A-Za-z]');
final _digit = RegExp('[0-9]');

/// The start of a `$(command)`, or the end of what comes before another.
final _substitution = RegExp(r"^\(|[-/:;,=&|\x22']$");

/// Whether the brackets in [tex] pair up, of whatever kind, as in `[0, 1)`.
bool _isPaired(String tex) {
  var depth = 0;
  for (var i = 0; i < tex.length && depth >= 0; i++) {
    switch (tex[i]) {
      case r'\':
        i++;
      case '(' || '[' || '{':
        depth++;
      case ')' || ']' || '}':
        depth--;
    }
  }
  return depth == 0;
}

/// Whether [rest], all there is after a dollar so far, may still grow into
/// an ending that [dollarsHold] allows, or into a longer word.
@internal
bool mayBecomeEnding(String rest) =>
    _endings.any((ending) => ending.startsWith(rest));

const _endings = ['th', 'st', 'nd', 'rd', 's'];
final _startsWord = RegExp('[A-Za-z0-9{]');
final _ending = RegExp('(?:${_endings.join('|')})(?![A-Za-z0-9])');

bool _isSpace(String char) => char.trim().isEmpty;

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

/// The syntaxes that read math in a line of text, for one parse of a
/// document. They go before any other syntax, which must not see TeX.
@internal
List<md.InlineSyntax> inlineMathSyntaxes() {
  final brackets = _Brackets();
  return [
    for (final delimiter in MathDelimiter.values)
      _InlineMathSyntax(delimiter, brackets),
  ];
}

/// Whether the last `\(...\)` or `\[...\]` in [source] that told was math.
final class _Brackets {
  String? source;
  bool? wereMath;
}

final class _InlineMathSyntax extends md.InlineSyntax {
  _InlineMathSyntax(this.delimiter, this.brackets)
    : super(RegExp.escape(delimiter.open));

  final MathDelimiter delimiter;
  final _Brackets brackets;

  // The openers of `_source` from `_from` on share the closing delimiter at
  // `_end`, or have none when that is negative. Looking for it once keeps
  // text with many unclosed openers linear. Only the last opener before it,
  // at `_lastOpen`, can be math.
  String? _source;
  int _from = 0;
  int _end = 0;
  int _lastOpen = 0;

  @override
  bool tryMatch(md.InlineParser parser, [int? startMatchPos]) {
    final source = parser.source;
    final start = startMatchPos ?? parser.pos;
    if (!source.startsWith(delimiter.open, start)) return false;
    final contentStart = start + delimiter.open.length;
    if (!identical(source, _source) ||
        start < _from ||
        _end >= 0 && contentStart > _end) {
      _source = source;
      _from = start;
      _end = delimiter._closeIn(source, contentStart);
      _lastOpen = delimiter._lastOpenIn(source, start, _end);
    }
    final end = _end;
    if (end < 0) return false;
    if (start < _lastOpen || !_isMath(source, start, end)) return false;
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

  bool _isMath(String source, int start, int end) {
    final accepts = delimiter._accepts(source, start, end);
    if (!delimiter.isEscape) return accepts!;
    if (!identical(brackets.source, source)) {
      brackets
        ..source = source
        ..wereMath = null;
    }
    if (accepts != null) return brackets.wereMath = accepts;
    // Display math would break up the text, so it needs a sign.
    return delimiter == MathDelimiter.parentheses &&
        _isMathAfter(
          start == 0 ? '' : source[start - 1],
          source.substring(start + delimiter.open.length, end),
          wereMath: brackets.wereMath,
        );
  }

  @override
  bool onMatch(md.InlineParser parser, Match match) =>
      throw UnsupportedError('tryMatch does the matching');
}

/// Reads display math that has its lines to itself, on one line or many.
///
/// Like a paragraph it ends at a blank line, which TeX does not allow in
/// display math either, so an opener that is never closed stays text and
/// takes nothing after it along. Unless the `\[` has its line to itself, what
/// is between `\[` and `\]` has to look like TeX, as in a line of text, or
/// be a variable or hold an operation, as in `\[ PV = nRT \]`.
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
        final content = lines.join('\n');
        final isMath =
            rest.trim().isEmpty &&
            content.trim().isNotEmpty &&
            (!delimiter.isEscape ||
                lines.first.trim().isEmpty ||
                (_isTex(content) ??
                    _operation.hasMatch(content) ||
                        _variable.hasMatch(content)));
        if (isMath) return lines;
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
  for (final (index, at) in stops.indexed.toList().reversed) {
    final opens =
        next != null &&
        literal.contains(at) &&
        (next > at + 1
            // Past a dollar that is escaped the content is not read again,
            // to keep this linear.
            ? (next == stops[index + 1] ? dollarsHold : _mayHold)(
                source,
                at,
                next,
              )
            : (source[next] == '`' ? lastTicked > at : lastDouble > at + 1));
    if (opens) {
      escaped.add(at);
    } else {
      next = at;
    }
  }
  return escaped.reversed.toList();
}
