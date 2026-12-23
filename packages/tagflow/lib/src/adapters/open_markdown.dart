import 'package:markdown/markdown.dart' as md;
import 'package:meta/meta.dart';
import 'package:tagflow/src/adapters/html_tag.dart';
import 'package:tagflow/src/adapters/math.dart';

/// The Markdown to show for [text], the open end of a Markdown stream.
///
/// The result parses to what a reader should see now: finished constructs
/// as they are, unfinished formatting closed, and whatever could still turn
/// into something else held back. Everything held back belongs to the last
/// line or the last run of text, so it shows as soon as more text settles
/// it. `MarkdownStream` documents the choices.
@internal
String openMarkdown(String text) {
  final lineStart = text.lastIndexOf('\n') + 1;
  final blocks = _BlockScan(text);
  for (var start = 0; start < lineStart;) {
    final end = text.indexOf('\n', start);
    blocks.read(start, end);
    start = end + 1;
  }
  if (lineStart == text.length || blocks.isUnsettled(lineStart)) {
    return _show(blocks, lineStart);
  }
  blocks.read(lineStart, text.length);
  return _show(blocks, text.length);
}

/// Offsets where a new top-level block may start in [text], in order.
///
/// Only complete lines count, so a block start is never judged on half a
/// line. These are candidates: callers check that splitting there parses
/// the same as the whole text.
@internal
List<int> blockStarts(String text) => _starts(
  text,
  (line, before) =>
      before.wasBlank ||
      before.wasFence ||
      before.wasHeading ||
      _fence.hasMatch(line) ||
      _heading.hasMatch(line),
);

/// Offsets where an item of the list that [text] starts with may start, in
/// order. See [blockStarts].
@internal
List<int> itemStarts(String text) {
  final outer = _indentOf(text);
  return _starts(
    text,
    (line, _) =>
        _marker.matchAsPrefix(line) != null && _indentOf(line) <= outer,
  );
}

List<int> _starts(
  String text,
  bool Function(String line, _BlockScan before) isStart,
) {
  final blocks = _BlockScan(text);
  final starts = <int>[];
  for (var start = 0; ;) {
    final end = text.indexOf('\n', start);
    if (end < 0) return starts;
    if (start > 0 && blocks.fence == null) {
      final line = text.substring(start, end);
      if (line.trim().isNotEmpty && isStart(line, blocks)) starts.add(start);
    }
    blocks.read(start, end);
    start = end + 1;
  }
}

/// The opening or closing code fence on [line], or null when there is none.
///
/// `info` is empty for a line that can close a fence.
@internal
({String marker, int indent, String info})? codeFence(String line) {
  final match = _fence.firstMatch(line);
  if (match == null) return null;
  final marker = match.namedGroup('backtick') ?? match.namedGroup('tilde')!;
  return (
    marker: marker,
    indent: match[1]!.length,
    info: line.trim().substring(marker.length).trim(),
  );
}

/// Whether a code fence with [info] holds display math, which shows once it
/// is complete.
@internal
bool isMath(String info) => info.split(RegExp(r'\s')).first == 'math';

/// Whether the unfinished [line] of a code block may still close it.
@internal
bool mayCloseFence(String line) => _closingFence(line) != null;

/// The marker of the closing code fence that [line] holds, after the markers
/// of quotes around it, or null when it holds anything else. Empty for a
/// line without a marker.
String? _closingFence(String line) {
  final start = _skip(line, 0, '> \t');
  final char = start < line.length ? line[start] : '';
  final end = char == '`' || char == '~' ? _skip(line, start, char) : start;
  return _skip(line, end, ' \t') == line.length
      ? line.substring(start, end)
      : null;
}

/// The first offset in [text] at or after [from] whose character is not one
/// of [chars].
int _skip(String text, int from, String chars) {
  var i = from;
  while (i < text.length && chars.contains(text[i])) {
    i++;
  }
  return i;
}

/// Whether [row] is the delimiter row of a table, such as `|:--|-|`, or may
/// become one.
bool _isDelimiterRow(String row) {
  final first = _skipCell(row, row.startsWith('|') ? 1 : 0);
  if (!first.hasDashes) return false;
  var i = first.end;
  while (row.startsWith('|', i)) {
    i = _skipCell(row, i + 1).end;
  }
  return i == row.length;
}

/// Reads as much of a cell like ` :-: ` as there is at [from] in [row].
({int end, bool hasDashes}) _skipCell(String row, int from) {
  int colon(int at) => row.startsWith(':', at) ? at + 1 : at;
  final start = colon(_skip(row, from, ' \t'));
  final end = _skip(row, start, '-');
  return (end: _skip(row, colon(end), ' \t'), hasDashes: end > start);
}

final _references = RegExp(
  // Code, escapes and footnote definitions stay as they are.
  r'(`{3,}|~{3,})[\s\S]*?(?:\1|(?![\s\S]))'
  r'|(`{1,2})(?!`)[^\n]*?[^`\n]\2(?!`)|\\.|^ {0,3}\[\^[^\]\s]+\]:'
  r'|\[\^(?<footnote>[^\[\]\s]+)\]'
  r'|(?<![\w\]])\[(?!\d+\])(?<text>[^\[\]\n]+)\]\[[^\[\]\n]*\](?!\()',
  multiLine: true,
);

/// [markdown] with stand-ins for what depends on a definition that usually
/// arrives last: a footnote reference shows its number, which [numberOf]
/// gives, and a reference link its text. Numbers in brackets, such as
/// `[1][2]`, are citations far more often.
@internal
String withoutReferences(String markdown, int Function(String label) numberOf) {
  if (!markdown.contains('[^') && !markdown.contains('][')) return markdown;
  return markdown.replaceAllMapped(_references, (match) {
    match as RegExpMatch;
    if (match.namedGroup('footnote') case final label?) {
      return '<sup>${numberOf(label.toLowerCase())}</sup>';
    }
    final text = match.namedGroup('text');
    return text == null ? match[0]! : '[$text]()';
  });
}

int _indentOf(String line) => line.length - line.trimLeft().length;

// The parser's own patterns, so this scan and the parser agree on what a
// line is.
final RegExp _fence = const md.FencedCodeBlockSyntax().pattern;
final RegExp _heading = const md.HeaderSyntax().pattern;
final RegExp _rule = const md.HorizontalRuleSyntax().pattern;
final RegExp _setext = const md.SetextHeaderSyntax().pattern;
final RegExp _html = const md.HtmlBlockSyntax().pattern;

// A list marker followed by content, or on its own.
final _marker = RegExp(r'[ \t]*([-+*]|(\d{1,9})[.)])(?:[ \t]+|$)');
final _checkbox = RegExp(r'\[[ xX]\](?:[ \t]+|$)');
final _quote = RegExp('[ \t]*>[ \t]?');
final _spaces = RegExp('[ \t]*');
final _definition = RegExp(r'^\[[^\]]+\]:');

// What the last line may consist of while its block is still undecided:
// markers of a list, quote, heading, thematic break, setext underline or
// table, an opening code fence with its language, the checkbox of a task or
// marker of an alert, and the label of a link or footnote definition.
final _undecided = RegExp(
  r'^(?:[-+*_=~`#>:| \t]*|\d{1,9}[.)]?|`{3,}[^`]*|~{3,}.*'
  r'|\[[^\]]{0,120}\]?|\[[^\]]+\]:.*|<(?:[a-zA-Z/!?][^>]*)?)$',
);

/// What a run of text at the end of the scanned lines belongs to.
enum _Leaf {
  /// No text: after a blank line, a heading or a thematic break, or inside
  /// code.
  none,

  /// A paragraph or a heading.
  text,

  /// A first row of pipes, which is a table if a delimiter row follows.
  headerRow,

  /// A row of a table.
  tableRow,

  /// A raw HTML block.
  html,
}

/// Reads [text] line by line, keeping just enough block structure to know
/// what its last line belongs to.
final class _BlockScan {
  _BlockScan(this.text);

  final String text;

  /// The marker that closes the code fence the scan is in, or null.
  String? fence;

  /// The line of the last fence that opened, and whether it holds math.
  int fenceLine = 0;
  bool isMathFence = false;

  /// Whether the last line was blank, closed a fence or was a heading.
  bool wasBlank = false;
  bool wasFence = false;
  bool wasHeading = false;

  _Leaf leaf = _Leaf.none;

  /// Where the text of the open [leaf] starts, and the line that is on.
  int leafStart = 0;
  int leafLine = 0;

  /// The columns where the content of the open list items starts.
  final _items = <int>[];

  /// Whether the unfinished line from [start] to the end of the text could
  /// still become something other than it looks like now.
  bool isUnsettled(int start) {
    final line = text.substring(start);
    if (fence != null) return mayCloseFence(line);
    final (content, isNew) = _containers(line);
    final rest = line.substring(content);
    if (leaf == _Leaf.tableRow || leaf == _Leaf.headerRow) {
      if (_isDelimiterRow(rest)) return true;
    } else if (rest.startsWith('|')) {
      return true;
    }
    // Within text a bracket belongs to the text, which holds it itself.
    if (rest.startsWith('[') && !isNew && leaf == _Leaf.text) return false;
    return _undecided.hasMatch(rest);
  }

  /// Reads the line from [start] to [end].
  void read(int start, int end) {
    final line = text.substring(start, end);
    wasFence = false;
    wasHeading = false;
    if (fence case final open?) {
      wasBlank = false;
      if (_closingFence(line)?.startsWith(open) ?? false) {
        fence = null;
        wasFence = true;
      }
      return;
    }
    if (_isIndentedCode(line)) {
      wasBlank = false;
      return;
    }
    final (content, isNew) = _containers(line, open: _items);
    final rest = line.substring(content);
    if (isNew) leaf = _Leaf.none;
    wasBlank = rest.trim().isEmpty;
    if (wasBlank) {
      leaf = _Leaf.none;
    } else if (leaf == _Leaf.html) {
      return;
    } else if (_fence.hasMatch(rest)) {
      final fence = codeFence(rest)!;
      this.fence = fence.marker;
      fenceLine = start;
      isMathFence = isMath(fence.info);
      leaf = _Leaf.none;
    } else if (_heading.firstMatch(rest) case final match?) {
      wasHeading = true;
      // An unfinished heading is the only one whose text is still open.
      leaf = end == text.length ? _Leaf.text : _Leaf.none;
      leafLine = start;
      leafStart = start + content + match[1]!.length;
    } else if (_rule.hasMatch(rest) ||
        leaf == _Leaf.text && _setext.hasMatch(rest)) {
      leaf = _Leaf.none;
    } else if (leaf == _Leaf.tableRow ||
        leaf == _Leaf.headerRow && _isDelimiterRow(rest)) {
      leaf = _Leaf.tableRow;
      leafLine = start;
      leafStart = start + content + _lastCell(rest);
    } else if (rest.startsWith('|') && leaf != _Leaf.headerRow) {
      leaf = _Leaf.headerRow;
      leafLine = start;
      leafStart = start + content;
    } else if (leaf == _Leaf.headerRow) {
      // Two rows without a delimiter row between them are plain text.
      leaf = _Leaf.text;
    } else if (_startsHtml(rest)) {
      leaf = _Leaf.html;
      leafLine = start;
      leafStart = start + content;
    } else if (leaf == _Leaf.none && !_definition.hasMatch(rest)) {
      leaf = _Leaf.text;
      leafLine = start;
      leafStart = start + content;
    }
  }

  bool _startsHtml(String rest) {
    if (!rest.startsWith('<')) return false;
    final match = _html.firstMatch(rest);
    // A lone inline tag starts a block of its own, but not inside a
    // paragraph.
    return match != null &&
        !startsTextTag(rest) &&
        (leaf == _Leaf.none || match.namedGroup('condition_7') == null);
  }

  bool _isIndentedCode(String line) {
    if (leaf != _Leaf.none) return false;
    final indent = _indentOf(line);
    if (indent == line.length) return false;
    final item = _items.lastWhere(
      (column) => column <= indent,
      orElse: () => 0,
    );
    return indent - item >= 4;
  }

  /// Where the content of [line] starts, after the markers of the quotes
  /// and list items around it, and whether one of them starts here.
  ///
  /// Keeps [open], the columns of the open list items, up to date.
  (int, bool) _containers(String line, {List<int>? open}) {
    var at = 0;
    var isNew = false;
    final ruleStart = _ruleStart(line);
    // The columns are in order, as every item starts inside the one before.
    void closeItems(int column) {
      while (open != null && open.isNotEmpty && open.last > column) {
        open.removeLast();
      }
    }

    while (true) {
      if (_quote.matchAsPrefix(line, at) case final quote?) {
        // Going on with a quote and starting one look the same. Only text
        // can go on, and only a quote at the start of a line goes on.
        isNew = isNew || leaf == _Leaf.none || at > 0;
        at = quote.end;
        continue;
      }
      final item = _marker.matchAsPrefix(line, at);
      if (item == null ||
          at >= ruleStart && _rule.hasMatch(line.substring(at))) {
        break;
      }
      // Only a list that starts with 1 can interrupt a paragraph.
      final number = item[2];
      if (number != null && number != '1' && leaf != _Leaf.none) {
        if ((open ?? _items).isEmpty) break;
      }
      final column = item.start + _indentOf(item[0]!);
      closeItems(column);
      open?.add(item.end);
      isNew = true;
      at = _checkbox.matchAsPrefix(line, item.end)?.end ?? item.end;
    }
    at = _spaces.matchAsPrefix(line, at)!.end;
    if (!isNew && wasBlank && at < line.length) {
      closeItems(at);
    }
    return (at, isNew);
  }
}

/// Where a thematic break that ends [line] could start: the offset after
/// which it holds only one kind of character and spaces.
///
/// Tells most markers of a line full of them from a thematic break without
/// reading the rest of the line again for each.
int _ruleStart(String line) {
  final last = _trimEnd(line, 0, line.length) - 1;
  if (last < 0) return line.length;
  var i = last;
  while (i > 0 && (line[i - 1] == line[last] || line[i - 1].trim().isEmpty)) {
    i--;
  }
  return i;
}

final _cellText = RegExp(r'[^|>\s]');

/// Where the last cell of a table [row] starts.
int _lastCell(String row) {
  var cell = 0;
  for (var i = 0; i < row.length; i++) {
    if (row[i] == r'\') {
      i++;
    } else if (row[i] == '|') {
      cell = i + 1;
    }
  }
  return cell;
}

/// The part of the scanned text up to [end] that can show, with its open
/// formatting closed.
String _show(_BlockScan blocks, int end) {
  final text = blocks.text;
  switch (blocks.leaf) {
    case _ when blocks.fence != null && blocks.isMathFence:
      return text.substring(0, blocks.fenceLine);
    case _ when blocks.fence != null:
    case _Leaf.none:
      return text.substring(0, end);
    case _Leaf.headerRow:
      return text.substring(0, blocks.leafLine);
    case _Leaf.html:
      return _showHtml(text, blocks.leafStart, end);
    case _Leaf.tableRow:
      // A complete row has no open cell.
      if (text.startsWith('\n', end - 1)) return text.substring(0, end);
      final row = text.substring(blocks.leafLine, blocks.leafStart);
      return _closeInline(text, blocks.leafStart, end)?.show(text) ??
          // A row shows with its first text.
          text.substring(
            0,
            _cellText.hasMatch(row) ? blocks.leafStart : blocks.leafLine,
          );
    case _Leaf.text:
      return _showText(blocks, end);
  }
}

String _showText(_BlockScan blocks, int end, {bool isRetry = false}) {
  final _BlockScan(:text, :leafStart, :leafLine) = blocks;
  final shown = _closeInline(
    text,
    leafStart,
    blocks.wasHeading ? _headingEnd(text, leafStart, end) : end,
  );
  if (shown == null) return text.substring(0, leafLine);
  final lastLine = text.lastIndexOf('\n', end - 1) + 1;
  final visible = shown.show(text);
  // What shows of the last line can look like a marker, as `#&` does.
  final isMarker =
      lastLine > leafStart &&
      shown.end > lastLine &&
      _undecided.hasMatch(visible.substring(lastLine).trimLeft());
  return isMarker && !isRetry
      ? _showText(blocks, lastLine, isRetry: true)
      : visible;
}

/// Where the text of the heading from [start] to [end] stops, before what
/// may be its closing `#`s.
int _headingEnd(String text, int start, int end) {
  var hashes = end;
  while (hashes > start && text[hashes - 1] == '#') {
    hashes--;
  }
  final stop = _trimEnd(text, start, hashes);
  return stop == hashes ? end : stop;
}

/// An open HTML block shows only when it opens a `<details>` element, whose
/// summary shows as it arrives.
String _showHtml(String text, int start, int end) {
  final html = text.substring(start, end);
  final tags = HtmlTag.allIn(html).toList();
  final last = tags.lastIndexWhere(
    (tag) => tag.name == 'details' && !tag.isClosing,
  );
  if (last < 0) return text.substring(0, end);
  final details = tags[last];
  final before = text.substring(0, start + details.start);
  final inside = tags.skip(last + 1);
  final summary = inside.firstOrNull;
  if (summary == null ||
      summary.name != 'summary' ||
      html.substring(details.end, summary.start).trim().isNotEmpty) {
    // The summary may still come.
    final rest = html.substring(details.end).trimLeft();
    return rest.isEmpty || rest.startsWith('<') && !rest.contains('>')
        ? before
        : text.substring(0, end);
  }
  if (inside.any((tag) => tag.name == 'summary' && tag.isClosing)) {
    return text.substring(0, end);
  }
  final shown = _closeInline(text, start + summary.end, end);
  return shown == null ? before : '${shown.show(text)}</summary>';
}

/// An opened delimiter that has not been closed yet.
final class _Open {
  _Open(this.char, this.start, this.end, {this.isBoth = false});

  /// The delimiter character: `*`, `_`, `~` or `[`.
  final String char;
  final int start;
  int end;

  /// Whether the delimiter could have closed something as well.
  final bool isBoth;

  int get length => end - start;
}

final _word = RegExp('[A-Za-z0-9]');
final _punctuation = md.DelimiterRun.unicodePunctuationPattern;
const _maxEntity = 34;
final _entity = RegExp(r'&(?:#?[a-zA-Z0-9]*)?$');

// The alternatives start with different characters, so a match never goes
// back over one.
const _tagContent = '(?:[^<>"\']|"[^"]*"|\'[^\']*\')*';
final _tag = RegExp('<(?:[a-zA-Z/]$_tagContent|[!?][^<>]*)>');
final _openTag = RegExp(
  r'<(?:/?(?:[a-zA-Z][a-zA-Z0-9-]*)?|!(?:-[\s\S]*)?|\?[\s\S]*'
  r'|(?:https?|mailto|ftp):[^\s<>]*'
  '|/?(?:a|abbr|b|big|br|cite|code|del|dfn|em|font|i|img|ins|kbd|mark|p|q|s'
  '|samp|small|span|strike|strong|sub|summary|sup|u|var)'
  '[\\s/]$_tagContent(?:"[^"]*|\'[^\']*)?)\$',
  caseSensitive: false,
);

bool _mayOpenTag(String text, int start, int end) {
  // Only a comment and the like can hold another `<`.
  final next = text.startsWith(RegExp('[!?]'), start + 1)
      ? -1
      : text.indexOf('<', start + 1);
  return (next < 0 || next >= end) &&
      _openTag.matchAsPrefix(text.substring(start, end)) != null;
}

// Amounts of money and shell variables, which start like inline math.
final _price = RegExp(
  r'\$\d[\d.,]*[kKmMbB%+]?(?:[),.;:!?"”]|\*\*|/[a-zA-Z]{2}'
  r'|[-–—]\d[\d.,]*[kKmMbB%+]?[\s).,;:!?]'
  r'|\s+[^\s\d+\-*/=<>^\\$])',
);
final _variable = RegExp(r'\$[A-Z_][A-Z0-9_]+[^A-Z0-9_$]');

/// How far a bracket or inline math may run before it counts as text.
const _maxHeld = 120;

/// How much of an open run of inline text shows, and what closes the
/// formatting that is open there.
final class _Shown {
  const _Shown(this.end, this.closers);

  final int end;
  final String closers;

  String show(String text) => '${text.substring(0, end)}$closers';
}

/// What shows of the run of inline text from [start] to [end], or null when
/// none of it can show yet.
_Shown? _closeInline(String text, int start, int end) {
  final open = <_Open>[];
  // Where the visible text stops, and what closes the innermost construct.
  var stop = end;
  var suffix = '';

  void hold(int at) => stop = at;

  // Whether no `\)` is left, so text full of `\(` is searched once, and
  // where the last `` `$ `` is, for text full of `` $` ``.
  var noMathEnd = false;
  late final lastTicked = text.lastIndexOf(r'`$');

  var i = start;
  scan:
  while (i < end) {
    final char = text[i];
    switch (char) {
      case r'\':
        // At the end of a line it may be a line break.
        if (_isBlank(text, i + 1, end)) {
          hold(i);
          break scan;
        }
        final close = switch (text[i + 1]) {
          '(' => r'\)',
          '[' => r'\]',
          _ => null,
        };
        final mathEnd = close == null || close == r'\)' && noMathEnd
            ? -1
            : _find(text, close, i + 2, end);
        if (close != null && mathEnd < 0) {
          // Display math holds back until its paragraph ends.
          if (close == r'\]' || end - i < _maxHeld) {
            hold(i);
            break scan;
          }
          noMathEnd = true;
        }
        // A parenthesis after it would make this an escaped link.
        if (close == r'\]' && mathEnd + 2 == end) {
          hold(i);
          break scan;
        }
        i = mathEnd < 0 ? i + 2 : mathEnd + 2;
      case r'$':
        final mathEnd = _mathEnd(text, i, end, lastTicked);
        if (mathEnd == null) {
          hold(i);
          break scan;
        }
        i = mathEnd;
      case '`':
        final run = _runEnd(text, i, end);
        final ticks = text.substring(i, run);
        final close = _codeEnd(text, ticks, run, end);
        if (close != null) {
          i = close;
          continue;
        }
        // Trailing backticks may be the start of the closing ones, and a
        // backslash that of a pipe in a table.
        var codeEnd = text[end - 1] == r'\' ? end - 1 : end;
        while (codeEnd > run && text[codeEnd - 1] == '`') {
          codeEnd--;
        }
        final isLineEnd = codeEnd > run && text[codeEnd - 1] == '\n';
        if (isLineEnd) codeEnd--;
        if (text.substring(run, codeEnd).trim().isEmpty) {
          hold(i);
        } else {
          hold(codeEnd);
          suffix = isLineEnd && text[codeEnd - 1] == '`' ? ' $ticks' : ticks;
        }
        break scan;
      case '*' || '_' || '~':
        final run = _runEnd(text, i, end);
        if (run == end) {
          hold(i);
          break scan;
        }
        _delimiter(text, start, i, run, open);
        i = run;
      case '!' when i + 1 == end:
        hold(i);
        break scan;
      case '[':
        open.add(_Open(char, i, i + 1));
        i++;
      case ']':
        final bracket = open.lastIndexWhere((entry) => entry.char == '[');
        i++;
        if (bracket < 0) continue;
        final opener = open[bracket];
        // What follows decides whether this is a link.
        if (i == end) break scan;
        if (text[i] == '[') {
          open.removeRange(bracket, open.length);
          final label = text.indexOf(']', i);
          if (label < 0 || label >= end) {
            hold(_bracketStart(text, start, opener));
            break scan;
          }
          i = label + 1;
        } else if (text[i] != '(') {
          open.removeAt(bracket);
        } else {
          final target = _targetEnd(text, i, end);
          if (target == null) {
            open.removeAt(bracket);
            continue;
          }
          open.removeRange(bracket, open.length);
          if (target <= end) {
            i = target;
            continue;
          }
          final from = _bracketStart(text, start, opener);
          if (from < opener.start || i - 1 == opener.end) {
            // An image, or a link without text.
            hold(from);
          } else {
            // A link without a target shows its text.
            hold(i + 1);
            suffix = ')';
          }
          break scan;
        }
      case '<':
        if (_tag.matchAsPrefix(text, i) case final tag? when tag.end <= end) {
          i = tag.end;
        } else if (_mayOpenTag(text, i, end)) {
          hold(i);
          break scan;
        } else {
          i++;
        }
      case '&':
        if (end - i <= _maxEntity &&
            _entity.matchAsPrefix(text.substring(i, end)) != null) {
          hold(i);
          break scan;
        }
        i++;
      default:
        i++;
    }
  }

  // A bracket that is still open may become a link or an image.
  for (final entry in open) {
    if (entry.char != '[' || entry.start >= stop) continue;
    final from = _bracketStart(text, start, entry);
    if (stop - entry.start > _maxHeld &&
        from == entry.start &&
        !text.startsWith('!', entry.end)) {
      continue;
    }
    stop = from;
    suffix = '';
    break;
  }

  open.removeWhere((entry) => entry.char == '[' || entry.start >= stop);
  // Closing delimiters count only right after text.
  if (suffix.isEmpty) stop = _trimEnd(text, start, stop);
  while (open.isNotEmpty && stop <= open.last.end) {
    stop = _trimEnd(text, start, open.removeLast().start);
    suffix = '';
  }
  if (stop <= start || text.substring(start, stop).trim().isEmpty) return null;
  return _Shown(
    stop,
    [
      suffix,
      for (final entry in open.reversed) entry.char * entry.length,
    ].join(),
  );
}

int _trimEnd(String text, int start, int end) {
  var i = end;
  while (i > start && text[i - 1].trim().isEmpty) {
    i--;
  }
  return i;
}

bool _isBlank(String text, int start, int end) {
  var i = start;
  while (i < end && text[i].trim().isEmpty) {
    i++;
  }
  return i == end;
}

int _find(String text, String pattern, int from, int end) {
  for (var i = from; i + pattern.length <= end; i++) {
    if (text.startsWith(pattern, i)) return i;
    if (text[i] == r'\') i++;
  }
  return -1;
}

int _runEnd(String text, int start, int end) {
  var i = start + 1;
  while (i < end && text[i] == text[start]) {
    i++;
  }
  return i;
}

int? _codeEnd(String text, String ticks, int from, int end) {
  for (var i = from; i < end; i++) {
    if (text[i] != '`') continue;
    final run = _runEnd(text, i, end);
    if (run - i == ticks.length) return run;
    i = run - 1;
  }
  return null;
}

/// Where the image or link opened by [bracket] starts.
int _bracketStart(String text, int start, _Open bracket) =>
    bracket.start > start && text[bracket.start - 1] == '!'
    ? bracket.start - 1
    : bracket.start;

/// The end of the math opened by the dollar at [start], the offset after
/// the dollar when it is just a dollar, or null while that is undecided.
/// [lastTicked] is the offset of the last `` `$ `` in [text].
int? _mathEnd(String text, int start, int end, int lastTicked) {
  final open = _runEnd(text, start, end);
  if (open == end) return null;
  if (open - start > 2) return open;
  if (open - start == 2) {
    final close = _find(text, r'$$', open, end);
    return close < 0 ? null : close + 2;
  }
  if (text[open] == '`') {
    final close = open < lastTicked ? text.indexOf(r'`$', open + 1) : -1;
    if (close >= 0 && close + 2 <= end) return close + 2;
    return end - start < _maxHeld ? null : open;
  }
  if (text[open].trim().isEmpty) return open;
  for (var i = open; i < end; i++) {
    if (text[i] == r'\') {
      i++;
    } else if (text[i] == '`') {
      return open;
    } else if (text[i] == r'$') {
      // What follows may still grow.
      if (text[i - 1].trim().isEmpty) return open;
      if (end - i <= 3 && mayBecomeEnding(text.substring(i + 1, end))) {
        return null;
      }
      return dollarsHold(text, start, i) ? i + 1 : open;
    }
  }
  final isText =
      _price.matchAsPrefix(text, start) != null ||
      _variable.matchAsPrefix(text, start) != null;
  return isText || end - start > _maxHeld ? open : null;
}

/// The offset after the link target that starts with the parenthesis at
/// [start], one more than [end] while it is unfinished, or null when this
/// is no link target.
int? _targetEnd(String text, int start, int end) {
  final unfinished = end + 1;
  var i = start + 1;
  void skipSpace() {
    while (i < end && text[i].trim().isEmpty) {
      i++;
    }
  }

  skipSpace();
  if (i < end && text[i] == '<') {
    i = text.indexOf('>', i) + 1;
    if (i == 0 || i > end) return unfinished;
  } else {
    var depth = 0;
    for (; i < end && text[i].trim().isNotEmpty; i++) {
      if (text[i] == r'\') i++;
      if (i >= end) return unfinished;
      if (text[i] == '(') depth++;
      if (text[i] == ')' && depth-- == 0) break;
    }
  }
  skipSpace();
  if (i >= end) return unfinished;
  if (text[i] == ')') return i + 1;
  final quote = switch (text[i]) {
    '"' => '"',
    "'" => "'",
    '(' => ')',
    _ => null,
  };
  if (quote == null) return null;
  i = _find(text, quote, i + 1, end) + 1;
  if (i == 0) return unfinished;
  skipSpace();
  if (i >= end) return unfinished;
  return text[i] == ')' ? i + 1 : null;
}

/// Matches the run of delimiters from [from] to [to] against the [open]
/// ones, by the rules of CommonMark, and opens what is left of it.
void _delimiter(String text, int start, int from, int to, List<_Open> open) {
  final char = text[from];
  // A single tilde is far more often "about" or a home directory.
  if (char == '~' && to - from != 2) return;
  final before = from == start ? ' ' : text[from - 1];
  final after = text[to];
  final spaceBefore = before.trim().isEmpty;
  final spaceAfter = after.trim().isEmpty;
  final punctuationBefore = _punctuation.hasMatch(before);
  final punctuationAfter = _punctuation.hasMatch(after);
  final left =
      !spaceAfter && (!punctuationAfter || spaceBefore || punctuationBefore);
  final right =
      !spaceBefore && (!punctuationBefore || spaceAfter || punctuationAfter);
  final canOpen = left && (char != '_' || !right || punctuationBefore);
  final canClose = right && (char != '_' || !left || punctuationAfter);
  final isBoth = canOpen && canClose;

  var length = to - from;
  if (canClose) {
    for (var i = open.length - 1; i >= 0 && length > 0; i--) {
      final opener = open[i];
      if (opener.char == '[') break;
      if (opener.char != char) continue;
      if ((isBoth || opener.isBoth) &&
          (opener.length + length) % 3 == 0 &&
          (opener.length % 3 != 0 || length % 3 != 0)) {
        continue;
      }
      open.removeRange(i + 1, open.length);
      final closed = opener.length < length ? opener.length : length;
      length -= closed;
      opener.end -= closed;
      if (opener.length == 0) open.removeAt(i);
    }
  }
  if (length == 0 || !canOpen) return;
  // `5*3` is a product far more often than the start of emphasis.
  if (char == '*' && length == 1 && _word.hasMatch(before)) return;
  open.add(_Open(char, to - length, to, isBoth: isBoth));
}
