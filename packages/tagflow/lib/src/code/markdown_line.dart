/// How a line of Markdown is made up, for the highlighter and the editor.
///
/// Both work on Markdown while it is being written, line by line, and leave
/// what spans lines to the adapter.
library;

/// What a line has to do with a code block.
enum FencePart {
  /// The line opens the block.
  open,

  /// The line is code.
  code,

  /// The line closes the block.
  close,
}

/// A line of a text: where it starts and ends, and where the next one starts.
/// The line break between them is not part of it.
typedef SourceLine = ({int start, int end, int next, FencePart? fence});

/// The lines of the Markdown [s]. The last one can be empty.
Iterable<SourceLine> sourceLines(String s) sync* {
  String? open;
  for (var start = 0; ;) {
    final newline = s.indexOf('\n', start);
    final end = newline < 0 ? s.length : newline;
    final next = newline < 0 ? s.length : newline + 1;
    final fence = fenceAt(s, _skipSpaces(s, start, end), end);
    final FencePart? part;
    if (open == null) {
      part = fence == null ? null : FencePart.open;
      open = fence;
    } else if (fence != null &&
        fence.startsWith(open) &&
        s.substring(start, end).trim() == fence) {
      part = FencePart.close;
      open = null;
    } else {
      part = FencePart.code;
    }
    yield (start: start, end: end, next: next, fence: part);
    if (newline < 0) return;
    start = next;
  }
}

/// The fence that opens at [i], such as "```", or null.
String? fenceAt(String s, int i, int end) {
  if (i >= end) return null;
  final c = s.codeUnitAt(i);
  if (c != 0x60 && c != 0x7E) return null;
  var j = i;
  while (j < end && s.codeUnitAt(j) == c) {
    j++;
  }
  return j - i >= 3 ? s.substring(i, j) : null;
}

/// Whether the line is a heading from [i] on, such as `## Title`.
bool isHeadingAt(String s, int i, int end) {
  var j = i;
  while (j < end && s.codeUnitAt(j) == 0x23) {
    j++;
  }
  return j - i <= 6 && (j == end || _isSpace(s.codeUnitAt(j)));
}

/// Whether the line from [i] is a thematic break such as `---`.
bool isBreakAt(String s, int i, int end) {
  final line = s.substring(i, end).replaceAll(' ', '');
  if (line.length < 3) return false;
  final c = line[0];
  return '-*_'.contains(c) && line.replaceAll(c, '').isEmpty;
}

/// The end of the quote and list markers at the start of a line.
int markersEnd(String s, int i, int end) {
  var j = i;
  while (j < end) {
    final c = s.codeUnitAt(j);
    if (c == 0x3E) {
      j = _skipSpaces(s, j + 1, end);
    } else if ((c == 0x2D || c == 0x2A || c == 0x2B) &&
        j + 1 < end &&
        s.codeUnitAt(j + 1) == _space) {
      j = _skipSpaces(s, j + 1, end);
    } else if (_isDigit(c)) {
      var k = j;
      while (k < end && _isDigit(s.codeUnitAt(k))) {
        k++;
      }
      if (k + 1 < end &&
          (s.codeUnitAt(k) == 0x2E || s.codeUnitAt(k) == 0x29) &&
          s.codeUnitAt(k + 1) == _space) {
        j = _skipSpaces(s, k + 1, end);
      } else {
        break;
      }
    } else {
      break;
    }
  }
  return j;
}

/// The end of the box of a task, such as `[x]`, at [i], or [i] when there is
/// none after the markers from [start].
int taskBoxEnd(String s, int start, int i, int end) {
  var marker = i - 1;
  while (marker > start && _isSpace(s.codeUnitAt(marker))) {
    marker--;
  }
  final isBox =
      marker >= start &&
      s.codeUnitAt(marker) != 0x3E && // >
      i + 3 <= end &&
      s.codeUnitAt(i) == 0x5B &&
      ' xX'.contains(s[i + 1]) &&
      s.codeUnitAt(i + 2) == 0x5D &&
      (i + 3 == end || _isSpace(s.codeUnitAt(i + 3)));
  return isBox ? i + 3 : i;
}

/// What the characters from [start] to [end], a line of Markdown, belong to.
///
/// Every map is by offset. The line is read once from each side, and what is
/// open is on stacks, so a line of openers that nothing closes stays cheap.
final class MarkdownLine {
  /// Reads the text of a line, after its markers.
  MarkdownLine(this.s, this.start, this.end) {
    _readCloses();
    _readPairs();
  }

  /// The Markdown that the line is in.
  final String s;

  /// Where the text of the line starts.
  final int start;

  /// Where the line ends.
  final int end;

  /// The code spans, with where they end.
  final code = <int, int>{};

  /// The parentheses, label or colon that a link target starts with, with
  /// where the target ends.
  final targets = <int, int>{};

  /// The punctuation of links, with where the link text ends for a bracket
  /// that opens one, and otherwise the offset itself.
  final brackets = <int, int>{};

  /// The delimiters of emphasis with their length, and where the bold text
  /// ends for one that opens it, or otherwise the offset itself.
  final delimiters = <int, (int, int)>{};

  /// Every pair of emphasis delimiters: where the opening and the closing one
  /// start, their length and their character.
  final emphasis = <({int open, int close, int length, int char})>[];

  /// Where each parenthesis closes, and each run of backticks that another
  /// one of its length follows.
  final _closes = <int, int>{};

  /// The end of the run of [char] that starts at [from].
  ///
  /// Takes the character rather than reading it from [s] at [from] in the
  /// loop: inlined into a loop that allocates, that crashes programs which
  /// Dart 3.14 compiled ahead of time.
  int _runEnd(int from, int char) {
    var i = from + 1;
    while (i < end && s.codeUnitAt(i) == char) {
      i++;
    }
    return i;
  }

  void _readCloses() {
    final parentheses = <int>[];
    final ticks = <int, int>{};
    for (var i = start; i < end; i++) {
      switch (s.codeUnitAt(i)) {
        case 0x28:
          parentheses.add(i);
        case 0x29 when parentheses.isNotEmpty:
          _closes[parentheses.removeLast()] = i;
        case 0x60:
          final run = _runEnd(i, 0x60);
          final length = run - i;
          if (ticks[length] case final open?) _closes[open] = i;
          ticks[length] = i;
          i = run - 1;
      }
    }
  }

  void _readPairs() {
    final open = <int>[];
    // The text that an open bracket is the label of.
    final texts = <int, (int, int)>{};
    final openers = <int, List<int>>{};
    for (var i = start; i < end;) {
      final c = s.codeUnitAt(i);
      final next = i + 1 < end ? s.codeUnitAt(i + 1) : 0;
      switch (c) {
        case 0x5C: // \
          i += 2;
        case 0x60: // `
          final run = _runEnd(i, 0x60);
          final close = _closes[i];
          if (close != null) code[i] = close + run - i;
          i = code[i] ?? run;
        case 0x5B: // [
          open.add(i++);
        case 0x5D when open.isNotEmpty: // ]
          final text = open.removeLast();
          final target = i + 1;
          final close = _closes[target];
          if (texts[text] case (final from, final to)?) {
            _link(from, to);
            targets[text] = i;
            brackets[i] = i;
          } else if (next == 0x28 && close != null) {
            _link(text, i);
            targets[target] = close;
            brackets[close] = close;
            i = close;
          } else if (next == 0x5B) {
            texts[target] = (text, i);
          } else if (next == 0x3A && text == start) {
            _link(text, i);
            targets[target] = end;
            return;
          }
          i++;
        case 0x2A || 0x5F || 0x7E: // * _ ~
          final run = _runEnd(i, c);
          _emphasis(i, run, openers);
          i = run;
        default:
          i++;
      }
    }
  }

  /// Marks the brackets around a link text, and the `!` of an image.
  void _link(int open, int close) {
    if (open > start && s.codeUnitAt(open - 1) == 0x21) {
      brackets[open - 1] = open - 1;
    }
    brackets[open] = close;
    brackets[close] = close;
  }

  /// Matches the run of delimiters from [from] to [to] with the [open] ones:
  /// single ones by their character, double ones by its negative.
  void _emphasis(int from, int to, Map<int, List<int>> open) {
    final char = s.codeUnitAt(from);
    final before = from > start ? s.codeUnitAt(from - 1) : _space;
    final after = to < end ? s.codeUnitAt(to) : _space;
    final isTilde = char == 0x7E;
    if (isTilde && to - from != 2) return;
    final single = open[char] ??= [];
    final double = open[-char] ??= [];
    var at = from;
    // The rules of CommonMark: delimiters are at the edges of words, and next
    // to punctuation only on its outside. An underscore inside a word is part
    // of it.
    final isLeft =
        !_isSpace(after) && (!_isPunctuation(after) || !_isLetter(before));
    final isRight =
        !_isSpace(before) && (!_isPunctuation(before) || !_isLetter(after));
    final isInWord = char == 0x5F && isLeft && isRight;
    if (isRight && (!isInWord || _isPunctuation(after))) {
      while (at < to) {
        final isDouble =
            to - at > 1 &&
            double.isNotEmpty &&
            (single.isEmpty || double.last > single.last);
        if (!isDouble && single.isEmpty) break;
        final opener = (isDouble ? double : single).removeLast();
        final length = isDouble ? 2 : 1;
        delimiters[opener] = (length, isDouble && !isTilde ? at : opener);
        delimiters[at] = (length, at);
        emphasis.add((open: opener, close: at, length: length, char: char));
        at += length;
      }
    }
    if (!isLeft || isInWord && !_isPunctuation(before)) return;
    for (; to - at > 1; at += 2) {
      double.add(at);
    }
    if (at < to) single.add(at);
  }
}

const _space = 0x20;

bool _isSpace(int c) => c == _space || c == 0x09 || c == 0x0D || c == 0x0C;

bool _isDigit(int c) => c >= 0x30 && c <= 0x39;

bool _isLetter(int c) =>
    _isDigit(c) ||
    c >= 0x41 && c <= 0x5A ||
    c >= 0x61 && c <= 0x7A ||
    c >= 0x80;

bool _isPunctuation(int c) => !_isSpace(c) && !_isLetter(c);

int _skipSpaces(String s, int from, int end) {
  var i = from;
  while (i < end && (s.codeUnitAt(i) == _space || s.codeUnitAt(i) == 0x09)) {
    i++;
  }
  return i;
}
