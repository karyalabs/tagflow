import 'dart:math' show min;

import 'package:collection/collection.dart';
import 'package:meta/meta.dart';
import 'package:tagflow/src/adapters/html_tag.dart';
import 'package:tagflow/src/adapters/math.dart';
import 'package:tagflow/src/model/blocks.dart';
import 'package:tagflow/src/model/span.dart';

/// Where a line of text goes, which decides how it can be written.
@internal
enum InlinePlace {
  /// A paragraph, which can have more than one line.
  paragraph,

  /// The single line of a heading.
  heading,

  /// A table cell.
  cell,

  /// GitHub reads only HTML between `<summary>` tags, so marks are tags
  /// there and escapes are character references. `MarkdownAdapter` reads
  /// both.
  summary,
}

/// What the text of an [InlineRun] is.
@internal
enum InlineKind {
  /// Text to show as it is.
  text,

  /// Whitespace between words.
  space,

  /// The text of a code span.
  code,

  /// The Markdown of inline math.
  math,

  /// The Markdown of an image or display math.
  block,
}

/// A mark or a link around text.
@internal
typedef InlineWrap = ({Mark? mark, Uri? link});

/// The marks that are written around text, outermost first where they span
/// the same text. Code and math are written as part of it.
const _wrapping = [
  Mark.underline,
  Mark.superscript,
  Mark.subscript,
  Mark.strong,
  Mark.emphasis,
  Mark.strikethrough,
];

/// The ways to write each mark, best first.
const Map<Mark, List<(String, String)>> _forms = {
  Mark.underline: [('<u>', '</u>')],
  Mark.superscript: [('<sup>', '</sup>')],
  Mark.subscript: [('<sub>', '</sub>')],
  Mark.strong: [('**', '**'), ('__', '__'), ('<strong>', '</strong>')],
  Mark.emphasis: [('*', '*'), ('_', '_'), ('<em>', '</em>')],
  Mark.strikethrough: [('~~', '~~'), ('<del>', '</del>')],
};

/// The marks whose delimiters cannot be next to a space.
const _delimited = {Mark.strong, Mark.emphasis, Mark.strikethrough};

/// A part of a line of text: an [InlineRun], or the [_Edge] of an [_Element].
sealed class _Token {}

/// A run of text with the same marks and link.
@internal
final class InlineRun extends _Token {
  /// Creates a run of [text] with [wraps] around it.
  InlineRun(this.kind, this.text, {this.wraps = const []});

  /// What [text] is.
  final InlineKind kind;

  /// The text, or the Markdown of math and images.
  final String text;

  /// What is around the run, link first.
  final List<InlineWrap> wraps;
}

/// A mark or link around some tokens.
final class _Element {
  _Element(this.wrap, {bool asHtml = false}) {
    if (asHtml && wrap.mark != null) _form = _forms[wrap.mark]!.length - 1;
  }

  final InlineWrap wrap;
  var _form = 0;

  /// Where [_settle] goes on after this took another form.
  late _Position start;

  (String, String) get form =>
      wrap.mark == null ? ('[', ')') : _forms[wrap.mark]![_form];

  /// The character its delimiters are made of, or null when it is written
  /// as a link or a tag.
  String? get delimiter => switch (form.$1[0]) {
    '<' || '[' => null,
    final char => char,
  };

  /// Takes the next best form.
  void advance() => _form++;
}

/// The start or end of an [element].
final class _Edge extends _Token {
  _Edge(this.element, {required this.isOpen});

  final _Element element;
  final bool isOpen;

  String get text => isOpen ? element.form.$1 : element.form.$2;
}

/// The runs of [spans].
@internal
List<InlineRun> inlineRuns(List<Span> spans) => [
  for (final (index, span) in spans.indexed)
    InlineRun(
      span.has(Mark.math)
          ? InlineKind.math
          : span.has(Mark.code)
          ? InlineKind.code
          : InlineKind.text,
      span.has(Mark.math)
          ? _mathSpan(
              span.text,
              before: index > 0 ? spans[index - 1].text : '',
              after: index + 1 < spans.length ? spans[index + 1].text : '',
            )
          : span.text.replaceAll(lineEnd, span.has(Mark.code) ? ' ' : '\n'),
      wraps: [
        if (span.link case final link?) (mark: null, link: link),
        for (final mark in _wrapping)
          if (span.has(mark)) (mark: mark, link: null),
      ],
    ),
];

/// The Markdown of [content] in [place].
@internal
String writeInline(List<InlineRun> content, InlinePlace place) {
  final runs = _words(content);
  final last = runs.lastIndexWhere((run) => run.kind != InlineKind.space);
  // The reader drops what is only space.
  if (last < 0) return '';
  final first = runs.indexWhere((run) => run.kind != InlineKind.space);
  final around = {...runs.take(first), ...runs.skip(last + 1)};

  final tokens = _nest(runs, place);
  _settle(tokens);
  final isHtml = place == InlinePlace.summary;
  final out = _Source();
  var inLink = false;
  for (var i = 0; i < tokens.length; i++) {
    switch (tokens[i]) {
      case _Edge(
        element: _Element(wrap: (mark: _, :final link?)),
        :final isOpen,
      ):
        final address = isOpen && !isHtml
            ? _autolink(tokens, i, link, out.last, place)
            : null;
        if (address != null) {
          out.markup(address);
          // Past the text and the end of the link.
          i += 2;
          continue;
        }
        inLink = isOpen;
        final url = isHtml ? '$link'.replaceAll('&', '&amp;') : _url(link);
        out.markup(switch ((isOpen, isHtml)) {
          (true, true) => '<a href="$url">',
          (true, false) => '[',
          (false, true) => '</a>',
          (false, false) => ']($url)',
        });
      case final _Edge edge:
        out.markup(edge.text);
      case InlineRun(kind: InlineKind.code, :final text):
        // A code span cannot hold a backslash before a bar in a cell, and
        // the reader finds none right after a backtick.
        if (isHtml ||
            out.last == '`' ||
            place == InlinePlace.cell && text.contains(r'\|')) {
          out
            ..markup('<code>')
            ..literal(text, inLink: true)
            ..markup('</code>');
        } else {
          out.markup(_codeSpan(text));
        }
      case InlineRun(kind: InlineKind.math || InlineKind.block, :final text):
        // In a cell `\|` reads as a single bar, and `\Vert` is the same
        // symbol.
        out.markup(
          place == InlinePlace.cell
              ? text.replaceAllMapped(_doubleBar, (m) => '${m[1]}\\Vert ')
              : text,
        );
      case final InlineRun run:
        final lines = run.text.split('\n');
        for (final (index, line) in lines.indexed) {
          if (index > 0) {
            // A backslash breaks only between two lines of a paragraph, and
            // the reader drops the space after it.
            final next = index + 1 < lines.length || line.isNotEmpty
                ? line
                : _textAfter(tokens, i);
            final isTag =
                place != InlinePlace.paragraph ||
                around.contains(run) ||
                next.startsWith(_blank);
            out.markup(isTag ? '<br>' : '\\\n');
          }
          out.literal(line, inLink: inLink);
        }
    }
  }
  return out.escaped(place);
}

final _blank = RegExp('[ \t]');
final _doubleBar = RegExp(r'(?<!\\)((?:\\\\)*)\\\|');

/// The text of the run after the token at [index].
String _textAfter(List<_Token> tokens, int index) {
  for (final token in tokens.skip(index + 1)) {
    if (token is InlineRun) return token.text;
  }
  return '';
}

/// [content] with the runs of the same kind and wraps joined, and with the
/// space around text in runs of its own that leave the marks which cannot
/// hold it.
List<InlineRun> _words(List<InlineRun> content) {
  final merged = [
    for (final same
        in content
            .where((run) => run.text.isNotEmpty)
            .splitBetween(
              (last, run) =>
                  last.kind != run.kind ||
                  run.kind != InlineKind.text && run.kind != InlineKind.code ||
                  !_sameWraps(last.wraps, run.wraps),
            ))
      InlineRun(
        same.first.kind,
        same.map((run) => run.text).join(),
        wraps: same.first.wraps,
      ),
  ];
  final words = <InlineRun>[];
  void add(InlineKind kind, String text, List<InlineWrap> wraps) {
    if (text.isNotEmpty) words.add(InlineRun(kind, text, wraps: wraps));
  }

  for (final (index, run) in merged.indexed) {
    if (run.kind != InlineKind.text) {
      words.add(run);
      continue;
    }
    final text = run.text;
    final word = text.trim();
    final start = word.isEmpty ? text.length : text.indexOf(word);
    var lead = text.substring(0, start);
    var trail = text.substring(start + word.length);
    // The reader drops the space around a paragraph, but no line breaks and
    // no other whitespace, such as the wide space that indents Chinese text.
    if (index == 0) lead = lead.replaceFirst(_leadingBlank, '');
    if (index == merged.length - 1) {
      trail = trail.substring(0, trail.lastIndexOf(_notBlank) + 1);
    }
    add(InlineKind.space, lead, run.wraps);
    add(InlineKind.text, word, run.wraps);
    add(InlineKind.space, trail, run.wraps);
  }

  // A mark stays around a space only when it goes on on both sides.
  final before = <List<InlineWrap>>[];
  var near = const <InlineWrap>[];
  for (final run in words) {
    before.add(near);
    if (run.kind != InlineKind.space) near = run.wraps;
  }
  near = const [];
  for (var i = words.length - 1; i >= 0; i--) {
    final run = words[i];
    if (run.kind != InlineKind.space) {
      near = run.wraps;
      continue;
    }
    words[i] = InlineRun(
      InlineKind.space,
      run.text,
      wraps: [
        for (final wrap in run.wraps)
          if (!_delimited.contains(wrap.mark) ||
              before[i].contains(wrap) && near.contains(wrap))
            wrap,
      ],
    );
  }
  return words;
}

final _leadingBlank = RegExp('^[ \t]+');
final _notBlank = RegExp('[^ \t]');

bool _sameWraps(List<InlineWrap> a, List<InlineWrap> b) =>
    a.length == b.length && a.every(b.contains);

/// [runs] with the edges of the elements around them.
///
/// An element stays open for as long as the runs have it, and of those that
/// start together the one that lasts longest is outermost, so that
/// `*Some **bold** text*` needs each mark only once.
List<_Token> _nest(List<InlineRun> runs, InlinePlace place) {
  // For each run, how many runs in a row from there have each of its wraps.
  final lasts = List.filled(runs.length, const <InlineWrap, int>{});
  for (var i = runs.length - 1; i >= 0; i--) {
    final next = i + 1 < runs.length ? lasts[i + 1] : const <InlineWrap, int>{};
    lasts[i] = {for (final wrap in runs[i].wraps) wrap: 1 + (next[wrap] ?? 0)};
  }

  final tokens = <_Token>[];
  final open = <_Element>[];
  void closeTo(int depth) {
    while (open.length > depth) {
      tokens.add(_Edge(open.removeLast(), isOpen: false));
    }
  }

  for (final (index, run) in runs.indexed) {
    final wanted = {...run.wraps};
    var keep = 0;
    while (keep < open.length && wanted.remove(open[keep].wrap)) {
      keep++;
    }
    closeTo(keep);
    // Sorted by hand, as `List.sort` is not stable.
    while (wanted.isNotEmpty) {
      var next = wanted.first;
      for (final wrap in wanted) {
        if (lasts[index][wrap]! > lasts[index][next]!) next = wrap;
      }
      wanted.remove(next);
      final element = _Element(next, asHtml: place == InlinePlace.summary);
      open.add(element);
      tokens.add(_Edge(element, isOpen: true));
    }
    tokens.add(run);
  }
  closeTo(0);
  return tokens;
}

/// Moves the elements among [tokens] whose delimiters would not read as
/// intended to another form.
///
/// CommonMark pairs up runs of the same delimiter by what is next to them.
/// The check here is stricter than that: a run may only open or only close
/// elements, it must do so by the rules of every version of the spec, and an
/// opening run must not be able to close what is open around it.
///
/// An element that takes another form is checked again from its start. That
/// changes what is around it, too, but nothing before the run next to it, so
/// this reads the content of an element once per form.
void _settle(List<_Token> tokens) {
  var _Position(:index, :around) = _Position(0, null);
  // The last run, if nothing is between it and the next one.
  _Position? before;
  while (index < tokens.length) {
    final token = tokens[index];
    final char = token is _Edge ? token.element.delimiter : null;
    if (char == null) {
      if (token is _Edge && token.element.wrap.link != null) {
        around = token.isOpen
            ? _Around(token.element, 0, around)
            : around!.outer;
      }
      before = null;
      index++;
      continue;
    }
    final start = _Position(index, around);
    final run = <_Edge>[];
    for (; index < tokens.length; index++) {
      final next = tokens[index];
      if (next is! _Edge || next.element.delimiter != char) break;
      run.add(next);
    }
    final length = run.fold(0, (sum, edge) => sum + edge.text.length);
    for (final edge in run) {
      if (edge.isOpen) edge.element.start = before ?? start;
    }
    final failed = _misread(
      run,
      char,
      start.index == 0 ? '\n' : _lastChar(tokens[start.index - 1]),
      index == tokens.length ? '\n' : _firstChar(tokens[index]),
      canPair: _canPair(char, length, around),
    );
    if (failed != null) {
      failed.advance();
      _Position(:index, :around) = failed.start;
      before = null;
      continue;
    }
    for (final edge in run) {
      around = edge.isOpen
          ? _Around(edge.element, length, around)
          : around!.outer;
    }
    before = start;
  }
}

/// A place among the tokens, with what is open there.
final class _Position {
  _Position(this.index, this.around);

  final int index;
  final _Around? around;
}

/// An open [element], and what is [outer] to it.
final class _Around {
  _Around(this.element, this.length, this.outer);

  final _Element element;

  /// The length of the run of delimiters that [element] started in.
  final int length;
  final _Around? outer;
}

/// Whether a run of [length] times [char] could close an element [around]
/// it. Delimiters pair up only within a link.
bool _canPair(String char, int length, _Around? around) {
  for (var open = around; open != null; open = open.outer) {
    if (open.element.wrap.link != null) return false;
    if (open.element.delimiter == char &&
        ((open.length + length) % 3 != 0 || length % 3 == 0)) {
      return true;
    }
  }
  return false;
}

/// The element in [run], a run of the delimiter [char], that needs another
/// form, or null when the run reads as intended between [before] and
/// [after].
///
/// With [canPair] the run would close an element around it if it could.
_Element? _misread(
  List<_Edge> run,
  String char,
  String before,
  String after, {
  required bool canPair,
}) {
  // Underscores do not work inside a word.
  final isUnderscore = char == '_';
  if (!run.first.isOpen) {
    final opening = run.where((edge) => edge.isOpen).firstOrNull;
    if (opening != null) return opening.element;
    final closes =
        _flanks(before, after) &&
        (!isUnderscore || _isPunctuation(after) || !_mayFlank(after, before));
    return closes ? null : run.last.element;
  }
  final mayClose = _mayFlank(before, after);
  final opens =
      _flanks(after, before) &&
      (!isUnderscore || _isPunctuation(before) || !mayClose);
  return opens && !(mayClose && canPair) ? null : run.first.element;
}

/// Whether delimiters go with the text on the side of [near] rather than
/// with [far], by every reading of what punctuation is.
bool _flanks(String near, String far) =>
    !_isSpace(near) &&
    (!_isSymbol(near) || _isSpace(far) || _isPunctuation(far));

/// Whether delimiters go with [near] by some reading.
bool _mayFlank(String near, String far) =>
    !_isSpace(near) &&
    (!_isPunctuation(near) || _isSpace(far) || _isSymbol(far));

bool _isSpace(String char) => char.trim().isEmpty;

/// Whether [char] is whitespace that Markdown does not drop.
bool _isOtherSpace(String char) => _isSpace(char) && !' \t\n'.contains(char);

/// Whether every version of CommonMark takes [char] for punctuation.
bool _isPunctuation(String char) => _punctuation.hasMatch(char);

/// Whether some version of CommonMark takes [char] for punctuation: since
/// 0.31 symbols are, too.
bool _isSymbol(String char) => _symbol.hasMatch(char);

final _punctuation = RegExp(r'[\p{P}$+<=>^`|~]', unicode: true);
final _symbol = RegExp(r'[\p{P}\p{S}]', unicode: true);

String _firstChar(_Token token) => switch (token) {
  _Edge(:final text) => text[0],
  InlineRun(kind: InlineKind.code) => '`',
  InlineRun(:final text) => String.fromCharCode(text.runes.first),
};

String _lastChar(_Token token) {
  switch (token) {
    case _Edge(:final text):
      return text[text.length - 1];
    case InlineRun(kind: InlineKind.code):
      return '`';
    case InlineRun(:final text):
      final from = text.length < 2 ? 0 : text.length - 2;
      return String.fromCharCode(text.substring(from).runes.last);
  }
}

/// The link to [url] that opens at [index] in [tokens] as a bare address, or
/// as one in angle brackets where text after [before] would not end it.
/// Null when its text is something else.
String? _autolink(
  List<_Token> tokens,
  int index,
  Uri url,
  String before,
  InlinePlace place,
) {
  final text = switch ((tokens[index + 1], tokens[index + 2])) {
    (InlineRun(kind: InlineKind.text, :final text), _Edge(isOpen: false)) =>
      text,
    _ => '',
  };
  final isEmail = _email.hasMatch(text);
  final isWww = _www.hasMatch(text);
  final scheme = isEmail
      ? 'mailto:'
      : isWww
      ? 'http://'
      : '';
  if (!isEmail && !isWww && !_address.hasMatch(text) ||
      Uri.tryParse('$scheme$text') != url ||
      text.contains(characterReference)) {
    return null;
  }
  // What follows, up to the next token that is not text.
  final after = StringBuffer();
  var next = index + 3;
  for (; next < tokens.length && next < index + 5; next++) {
    final token = tokens[next];
    if (token is! InlineRun) break;
    if (token.kind != InlineKind.text && token.kind != InlineKind.space) break;
    after.write(token.text);
  }
  // The backslash of a line break would be read as part of an address.
  final ends = isEmail || place != InlinePlace.paragraph
      ? _endsAtSpace
      : _endsAtBlank;
  final isBare =
      (_isSpace(before) || before == '(') &&
      (isEmail || _bareAddress.hasMatch(text)) &&
      (ends.hasMatch('$after') ||
          next == tokens.length && _endsText.hasMatch('$after'));
  if (isBare) return text;
  // Angle brackets need a scheme or an email address.
  return isWww ? null : '<$text>';
}

/// An email address that reads as a link on its own.
final _email = RegExp(
  r'^[-\w.+]{1,64}@(?:[a-z0-9](?:[-a-z0-9]{0,61}[a-z0-9])?\.)+'
  r'[a-z0-9](?:[-a-z0-9]{0,61}[a-z0-9])?$',
  caseSensitive: false,
);

/// An address that reads as a link in angle brackets.
final _address = RegExp(r'^[a-z][-+.a-z]+:[^\s<>\\]*$', caseSensitive: false);

final _www = RegExp(r'^www\.', caseSensitive: false);

/// An address that reads as a link on its own.
final _bareAddress = RegExp(
  r'^(?:https?://|(?=www\.))(?:[-a-z0-9]{1,63}\.)+[-a-z0-9]{1,63}'
  r'(?:[/?#][^\s<>\\()]*)?(?<![?!.,:;*_~])$',
  caseSensitive: false,
);

/// Text after a bare address that is not read as part of it.
final _endsAtBlank = RegExp(r'^\)?[.,!?:]*[ \t]');
final _endsAtSpace = RegExp(r'^\)?[.,!?:]*[ \t\n]');
final _endsText = RegExp(r'^\)?[.,!?:]*$');

/// Inline math [source] between the texts [before] and [after].
String _mathSpan(
  String source, {
  required String before,
  required String after,
}) {
  final tex = trimTex(source).replaceAll(lineEnd, ' ');
  if (tex.isEmpty) return '';
  final written = '\$$tex\$';
  // No rule looks further than this.
  final reads = MathDelimiter.dollars.readsWhole(
    written,
    before: before.isEmpty ? '' : before[before.length - 1],
    after: after.substring(0, min(3, after.length)),
  );
  // A backtick before a dollar would end the other form; TeX does not mind
  // a space there.
  return reads ? written : '\$`${tex.replaceAll(r'`$', r'` $')}`\$';
}

String _codeSpan(String text) {
  final ticks = '`' * (longestRun('`', text) + 1);
  final pad =
      text.startsWith('`') ||
          text.endsWith('`') ||
          // A space on both sides would be taken for this one.
          text.startsWith(' ') && text.endsWith(' ') && text.trim().isNotEmpty
      ? ' '
      : '';
  return '$ticks$pad$text$pad$ticks';
}

/// Markdown in the making: a line of text in which markup and literal text
/// are kept apart, so that [escaped] can see what is around a character
/// before it decides whether to escape it.
final class _Source {
  final _text = StringBuffer();
  final _literals = <(int, int)>[];
  final _links = <(int, int)>[];
  var _last = '\n';

  /// The last character so far.
  String get last => _last;

  /// Adds [text] that is Markdown.
  void markup(String text) {
    if (text.isEmpty) return;
    _text.write(text);
    _last = text[text.length - 1];
  }

  /// Adds [text] that must read as it is. With [inLink] an address in it
  /// must not become a link.
  void literal(String text, {bool inLink = false}) {
    if (text.isEmpty) return;
    final start = _text.length;
    markup(text);
    _literals.add((start, _text.length));
    if (inLink) _links.add((start, _text.length));
  }

  /// The text with the literal characters escaped that would read as markup
  /// in [place].
  String escaped(InlinePlace place) {
    final text = '$_text';
    final isHtml = place == InlinePlace.summary;
    final literal = _mask(text.length, _literals);
    final inLink = _mask(text.length, _links);
    final escapes = <int>{};
    void escape(int at) {
      if (literal[at]) escapes.add(at);
    }

    String charAt(int at) => at < 0 || at >= text.length ? '\n' : text[at];
    bool hasMarkup(Match match) =>
        literal.getRange(match.start, match.end).contains(false);

    // An opening bracket is harmless unless a later `]` goes on as a link.
    final lastLinkEnd = _linkEnd
        .allMatches(text)
        .where((match) => literal[match.start] && !inLink[match.start])
        .fold(-1, (_, match) => match.start);
    // Delimiters mean nothing in a line where none of their kind can close.
    final closing = <String>{};
    for (final match in _delimiters.allMatches(text)) {
      final (before, after) = (charAt(match.start - 1), charAt(match.end));
      if (hasMarkup(match) ||
          _mayFlank(before, after) && !_isInWord(match, before, after)) {
        closing.add(text[match.start]);
      }
    }

    for (final match in _special.allMatches(text)) {
      final (start, end) = (match.start, match.end);
      final (before, after) = (charAt(start - 1), charAt(end));
      final needsEscape = switch (text[start]) {
        r'\' => after == '\n' || _ascii.hasMatch(after),
        final char && ('*' || '_' || '~') =>
          hasMarkup(match) ||
              // Between spaces they are plain text, too.
              !(_blank.hasMatch(before) && _isSpace(after)) &&
                  !_isInWord(match, before, after) &&
                  (closing.contains(char) || before == '\n'),
        '[' => !inLink[start] && start < lastLinkEnd,
        '<' => isHtml || _tag.matchAsPrefix(text, start) != null,
        '&' => isHtml || characterReference.matchAsPrefix(text, start) != null,
        '!' => after == '[' && !literal[end],
        _ => true,
      };
      if (needsEscape) {
        for (var at = start; at < end; at++) {
          escape(at);
        }
      }
    }
    if (place == InlinePlace.heading) {
      if (_closingHashes.firstMatch(text) case final match?) {
        escape(text.indexOf('#', match.start));
      }
    }
    if (place == InlinePlace.paragraph) {
      for (final match in _lineStart.allMatches(text)) {
        escape(match.end - 1);
      }
    }
    for (final (start, end) in _links) {
      if (_isBalanced(text, start, end, escapes)) continue;
      for (var at = start; at < end; at++) {
        if (text[at] == '[' || text[at] == ']') escape(at);
      }
    }
    // Markup in an address would become part of it, and so would the backslash
    // before a tag. There the address must not become a link, and neither must
    // one inside of a link.
    final addresses = <(int, int)>[];
    for (final word in _nonSpace.allMatches(text)) {
      final marks = _addressMark.allMatches(word[0]!);
      if (marks.isEmpty) continue;
      var markup = escapes.contains(word.end) ? word.end : word.end - 1;
      while (markup >= word.start &&
          literal[markup] &&
          !escapes.contains(markup)) {
        markup--;
      }
      for (final mark in marks) {
        final at = word.start + mark.start;
        if (inLink[at] || at < markup) {
          escape(at);
        } else if (addresses.lastOrNull?.$2 != word.end) {
          addresses.add((at, word.end));
        }
      }
    }
    return _written(
      text,
      literal,
      escapes,
      inAddress: _mask(text.length, addresses),
      references: {
        // Readers trim all whitespace, but a reference to it only at the
        // start of a paragraph.
        if (_isOtherSpace(charAt(0)) && place != InlinePlace.paragraph) 0,
        if (_isOtherSpace(charAt(text.length - 1))) text.length - 1,
      },
      isHtml: isHtml,
    );
  }

  /// [text] with [escapes] applied and with [references] for characters, and
  /// with those of its [literal] dollars escaped that would open math then. A
  /// dollar [inAddress] opens none.
  String _written(
    String text,
    List<bool> literal,
    Set<int> escapes, {
    required List<bool> inAddress,
    required Set<int> references,
    required bool isHtml,
  }) {
    String escaped(String char, {bool asReference = false}) =>
        isHtml || asReference ? '&#${char.codeUnitAt(0)};' : '\\$char';

    // `\]` closes display math, and `\[` opens it if there is a `\]` after it,
    // which only code and math hold as it is.
    final lastCloser = r'\]'
        .allMatches(text)
        .where((match) => !literal[match.start])
        .fold(-1, (_, match) => match.start);
    final out = StringBuffer();
    final dollars = <int>{};
    for (var at = 0; at < text.length; at++) {
      final char = text[at];
      if (char == r'$' && literal[at] && !inAddress[at]) {
        dollars.add(out.length);
      }
      if (references.contains(at) && literal[at]) {
        out.write(char == '\u00A0' ? '&nbsp;' : '&#${char.codeUnitAt(0)};');
      } else if (escapes.contains(at)) {
        final isMath = char == ']' || char == '[' && at < lastCloser;
        out.write(escaped(char, asReference: isMath));
      } else {
        out.write(char);
      }
    }

    final written = '$out';
    final result = StringBuffer();
    var from = 0;
    for (final at in dollarsToEscape(written, dollars)) {
      result
        ..write(written.substring(from, at))
        ..write(escaped(r'$'));
      from = at + 1;
    }
    return '$result${written.substring(from)}';
  }
}

/// A mask of [length] that is true in [ranges].
List<bool> _mask(int length, List<(int, int)> ranges) {
  final mask = List.filled(length, false);
  for (final (start, end) in ranges) {
    mask.fillRange(start, end, true);
  }
  return mask;
}

/// Whether [match] is of underscores inside a word, which are plain text.
bool _isInWord(Match match, String before, String after) =>
    match[0]!.startsWith('_') &&
    _word.hasMatch(before) &&
    _word.hasMatch(after);

/// Whether the brackets in [text] from [start] to [end] pair up without the
/// [escapes], and none of the pairs goes on as a link.
bool _isBalanced(String text, int start, int end, Set<int> escapes) {
  var depth = 0;
  for (var at = start; at < end; at++) {
    if (escapes.contains(at)) continue;
    if (text[at] == '[') depth++;
    if (text[at] == ']' && (--depth < 0 || text.startsWith(_linkEnd, at))) {
      return false;
    }
  }
  return depth == 0;
}

/// What can be markup anywhere in a line, a run of delimiters at a time.
final _special = RegExp(r'\\|`|\*+|_+|~+|\[|<|&|!');
final _delimiters = RegExp(r'\*+|_+|~+');
final _linkEnd = RegExp(r'\](?=[(\[])');
final _word = RegExp(r'[\p{L}\p{N}]', unicode: true);

/// Punctuation that a backslash escapes.
final _ascii = RegExp(r'[!-/:-@\[-`{-~]');

/// The start of a tag, a comment or an address in angle brackets.
final _tag = RegExp(r'<(?:[a-z/!?]|[^\s<>]*@)', caseSensitive: false);

/// Hashes at the end of a heading, which would be dropped.
final _closingHashes = RegExp(r'(?:^|\s)#+[ \t]*$');

/// The characters without which an address is plain text.
final _addressMark = RegExp(
  r'(?<=\w):(?=//)|(?<=www)\.|(?<=[-\w.+])@(?=[-\w])',
  caseSensitive: false,
);
final _nonSpace = RegExp(r'[^ \t\n\v\f\r<]+');

/// What starts a block at the start of a line, up to and including the
/// character to escape: a heading, list item, quote, setext underline,
/// table, GitHub alert, checkbox, or link or footnote definition.
final _lineStart = RegExp(
  r'^[ \t]*(?:'
  r'#(?=#{0,5}(?:[ \t]|$))|'
  r'[-+](?=[ \t]|$)|'
  r'[-:|](?=[-:| \t]*$)|'
  r'=(?==*[ \t]*$)|'
  r'\d{1,9}[.)](?=[ \t]|$)|'
  '>|'
  r'\[!(?=(?:note|tip|important|warning|caution)\][ \t]*$)|'
  r'\[(?=[ x]\](?:[ \t]|$))|'
  r'\[(?=(?:\\.|[^\[\]\\])*\]:)'
  ')',
  multiLine: true,
  caseSensitive: false,
);

/// The Markdown of [image], in its link if it has one.
@internal
String writeImage(ImageBlock image) {
  final ImageBlock(:url, :alt, :link, :width, :height) = image;
  final String text;
  if (width == null && height == null) {
    final source = _Source()..markup('![');
    // A dollar would open math that ends in the text after the image.
    for (final (index, part)
        in alt.replaceAll(lineEnd, ' ').split(r'$').indexed) {
      if (index > 0) source.markup(r'\$');
      source.literal(part, inLink: true);
    }
    source.markup('](${_url(url)})');
    text = source.escaped(InlinePlace.cell);
  } else {
    text = [
      '<img src="${_attribute('$url')}" alt="${_attribute(alt)}"',
      if (width != null) ' width="${writePixels(width)}"',
      if (height != null) ' height="${writePixels(height)}"',
      '>',
    ].join();
  }
  return link == null ? text : '[$text](${_url(link)})';
}

/// [text] in the quotes of an attribute, with references for what ends the
/// attribute or its line, and for what Markdown reads before it reads tags.
String _attribute(String text) => text.replaceAllMapped(
  RegExp(r'[&<>"|$`\n\r]'),
  (match) => switch (match[0]!) {
    '&' => '&amp;',
    '<' => '&lt;',
    '>' => '&gt;',
    '"' => '&quot;',
    final char => '&#${char.codeUnitAt(0)};',
  },
);

/// The end of a line, in any of its forms.
@internal
final lineEnd = RegExp(r'\r\n?|\n');

/// A link destination. One that parentheses would end goes in angle
/// brackets, which keep it exactly.
String _url(Uri url) {
  // A character reference would be read as what it stands for, which could
  // turn a harmless path into a `javascript:` link.
  final text = '$url'.replaceAll(characterReference, '&amp;');
  var depth = 0;
  for (final char in text.split('')) {
    if (char == '(') depth++;
    if (char == ')' && --depth < 0) break;
  }
  return depth == 0 && !text.contains(RegExp(r'\s')) ? text : '<$text>';
}

/// An ampersand that starts a character reference.
@internal
final characterReference = RegExp(r'&(?=#|\w+;)');

/// The length of the longest run of [char] in [text].
@internal
int longestRun(String char, String text) => RegExp('$char+')
    .allMatches(text)
    .fold(0, (max, match) => match[0]!.length > max ? match[0]!.length : max);
