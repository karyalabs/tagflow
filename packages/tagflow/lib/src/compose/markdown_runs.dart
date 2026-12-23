import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:tagflow/src/code/highlighter.dart';
import 'package:tagflow/src/code/markdown_line.dart';
import 'package:tagflow/src/model/span.dart';

/// A piece of Markdown source, and how the text in it looks.
///
/// [markdownRuns] makes them for an editor that shows Markdown styled while
/// it is written: `**bold**` stays as it is typed, but in bold.
@immutable
final class MarkdownRun {
  /// Creates a run of [text].
  const MarkdownRun(
    this.text, {
    this.marks = const {},
    this.heading,
    this.isLink = false,
    this.isSyntax = false,
    this.code,
  });

  /// The source, exactly as it was written.
  final String text;

  /// The marks of the text, out of [Mark.strong], [Mark.emphasis],
  /// [Mark.strikethrough] and [Mark.code].
  final Set<Mark> marks;

  /// The level of the heading that the text is in, from 1 to 6, or null.
  final int? heading;

  /// Whether the text is that of a link, or a URL.
  final bool isLink;

  /// Whether the text is there for Markdown rather than for the reader: a
  /// delimiter such as `**`, the marker of a list, the target of a link.
  final bool isSyntax;

  /// In a code block, what kind of code the text is, and null elsewhere.
  final TokenKind? code;

  bool _looksLike(MarkdownRun other) =>
      heading == other.heading &&
      isLink == other.isLink &&
      isSyntax == other.isSyntax &&
      code == other.code &&
      marks.length == other.marks.length &&
      marks.containsAll(other.marks);

  @override
  bool operator ==(Object other) =>
      other is MarkdownRun && other.text == text && _looksLike(other);

  @override
  int get hashCode => Object.hash(
    text,
    heading,
    isLink,
    isSyntax,
    code,
    Object.hashAllUnordered(marks),
  );

  @override
  String toString() {
    final looks = [
      for (final mark in marks) mark.name,
      if (heading != null) 'h$heading',
      if (isLink) 'link',
      if (isSyntax) 'syntax',
      ?code?.name,
    ];
    return 'MarkdownRun("$text"${looks.map((look) => ', $look').join()})';
  }
}

/// Splits Markdown [source] into runs that look the same, in linear time.
///
/// The runs join back to [source] exactly. It works line by line, as fits a
/// text that is being written, so emphasis that goes on to the next line,
/// and links whose target is defined elsewhere without a label, stay plain.
/// [highlighter] colors the code blocks.
List<MarkdownRun> markdownRuns(
  String source, {
  Highlighter highlighter = const BuiltInHighlighter(),
}) {
  final runs = _Runs();
  var language = '';
  final code = StringBuffer();
  // The markers of quotes that code is in, by where they are in it.
  final markers = <(int, String)>[];
  void endCode() {
    var at = 0;
    var next = 0;
    for (final token in highlighter.highlight('$code', language: language)) {
      var text = token.text;
      while (next < markers.length && markers[next].$1 < at + text.length) {
        final (place, marker) = markers[next++];
        runs
          ..add(MarkdownRun(text.substring(0, place - at), code: token.kind))
          ..add(MarkdownRun(marker, isSyntax: true));
        text = text.substring(place - at);
        at = place;
      }
      runs.add(MarkdownRun(text, code: token.kind));
      at += text.length;
    }
    for (final (_, marker) in markers.skip(next)) {
      runs.add(MarkdownRun(marker, isSyntax: true));
    }
    code.clear();
    markers.clear();
  }

  for (final (:start, :inside, :end, :next, :fence) in sourceLines(source)) {
    if (fence == FencePart.code) {
      if (inside > start) {
        markers.add((code.length, source.substring(start, inside)));
      }
      code.write(source.substring(inside, next));
      continue;
    }
    if (code.isNotEmpty || markers.isNotEmpty) endCode();
    if (fence == null) {
      _readLine(source, start, end, runs);
      runs.add(MarkdownRun(source.substring(end, next)));
    } else {
      final info = source.substring(markersEnd(source, inside, end), end);
      language = info.trim().replaceFirst(RegExp('^[`~]+'), '').trim();
      runs.add(MarkdownRun(source.substring(start, next), isSyntax: true));
    }
  }
  if (code.isNotEmpty || markers.isNotEmpty) endCode();
  return runs.finish();
}

void _readLine(String s, int start, int end, _Runs runs) {
  var text = start;
  while (text < end && (s[text] == ' ' || s[text] == '\t')) {
    text++;
  }
  if (text == end || isBreakAt(s, text, end)) {
    return runs.add(
      MarkdownRun(s.substring(start, end), isSyntax: text != end),
    );
  }
  final markers = markersEnd(s, text, end);
  text = taskBoxEnd(s, text, markers, end);
  int? heading;
  if (s.startsWith('#', text) && isHeadingAt(s, text, end)) {
    final hashes = text;
    while (text < end && s[text] == '#') {
      text++;
    }
    heading = text - hashes;
    if (text < end) text++;
  }
  runs.add(
    MarkdownRun(s.substring(start, text), isSyntax: true, heading: heading),
  );
  _readText(s, text, end, heading, runs);
}

const _strong = 1;
const _emphasis = 2;
const _strikethrough = 4;
const _code = 8;
const _link = 16;
const _syntax = 32;

void _readText(String s, int start, int end, int? heading, _Runs runs) {
  if (start == end) return;
  if (!s.substring(start, end).contains(_special)) {
    return runs.add(MarkdownRun(s.substring(start, end), heading: heading));
  }
  final line = MarkdownLine(s, start, end);
  // How many of each look start at a character, less how many end there. Looks
  // nest, and adding them up character by character would take a line of
  // nothing but delimiters quadratic time.
  final looks = {
    for (final look in const [
      _strong,
      _emphasis,
      _strikethrough,
      _code,
      _link,
      _syntax,
    ])
      look: Int32List(end - start + 1),
  };
  void mark(int look, int from, int to) {
    looks[look]![from - start]++;
    looks[look]![to - start]--;
  }

  for (final MapEntry(key: from, value: to) in line.code.entries) {
    var ticks = 0;
    while (s[from + ticks] == '`') {
      ticks++;
    }
    mark(_syntax, from, from + ticks);
    mark(_code, from + ticks, to - ticks);
    mark(_syntax, to - ticks, to);
  }
  for (final (:open, :close, :length, :char) in line.emphasis) {
    mark(_syntax, open, open + length);
    mark(_syntax, close, close + length);
    final look = char == 0x7E
        ? _strikethrough
        : length == 2
        ? _strong
        : _emphasis;
    mark(look, open + length, close);
  }
  for (final MapEntry(key: from, value: to) in line.brackets.entries) {
    mark(_syntax, from, from + 1);
    if (to > from) mark(_link, from + 1, to);
  }
  for (final MapEntry(key: from, value: to) in line.targets.entries) {
    mark(_syntax, from, to);
  }
  for (final url in _urls.allMatches(s.substring(start, end))) {
    mark(_link, start + url.start, start + url.end);
  }

  final now = {for (final look in looks.keys) look: 0};
  var from = start;
  var shown = -1;
  void flush(int to) {
    if (to > from) runs.add(_run(s.substring(from, to), shown, heading));
    from = to;
  }

  for (var i = start; i < end; i++) {
    var look = 0;
    for (final MapEntry(:key, value: changes) in looks.entries) {
      final count = now[key] = now[key]! + changes[i - start];
      if (count > 0) look |= key;
    }
    if (look == shown) continue;
    flush(i);
    shown = look;
  }
  flush(end);
}

/// What a line needs to have in it to look like anything but plain text.
final _special = RegExp(r'[`*_~\[]|https?:');

final _urls = RegExp(r'\bhttps?://[^\s<>()]+');

MarkdownRun _run(String text, int look, int? heading) => MarkdownRun(
  text,
  heading: heading,
  isSyntax: look & _syntax != 0,
  isLink: look & _link != 0 && look & _syntax == 0,
  marks: {
    if (look & _strong != 0) Mark.strong,
    if (look & _emphasis != 0) Mark.emphasis,
    if (look & _strikethrough != 0) Mark.strikethrough,
    if (look & _code != 0) Mark.code,
  },
);

/// Joins runs that look the same.
class _Runs {
  final _list = <MarkdownRun>[];
  final _text = StringBuffer();
  MarkdownRun? _last;

  void add(MarkdownRun run) {
    if (run.text.isEmpty) return;
    if (_last case final last? when !last._looksLike(run)) _flush(last);
    _last = run;
    _text.write(run.text);
  }

  void _flush(MarkdownRun last) {
    _list.add(
      MarkdownRun(
        '$_text',
        marks: last.marks,
        heading: last.heading,
        isLink: last.isLink,
        isSyntax: last.isSyntax,
        code: last.code,
      ),
    );
    _text.clear();
  }

  List<MarkdownRun> finish() {
    if (_last case final last?) _flush(last);
    return _list;
  }
}
