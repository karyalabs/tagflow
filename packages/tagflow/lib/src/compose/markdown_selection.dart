import 'dart:math' as math;

import 'package:meta/meta.dart';
import 'package:tagflow/src/adapters/markdown.dart';
import 'package:tagflow/src/adapters/plain_text_writer.dart';
import 'package:tagflow/src/code/markdown_line.dart';
import 'package:tagflow/src/model/span.dart';

/// A Markdown [text] with a selection in it, and the edits that the buttons
/// and shortcuts of an editor make.
///
/// Every edit returns the text and the selection after it, or this very
/// selection when there is nothing to do, and touches only what it has to:
///
/// ```dart
/// const text = 'Pack the tent';
/// final bold = const MarkdownSelection(text, 9, 13).toggle(Mark.strong);
/// print(bold.text); // Pack the **tent**
/// print(bold.selected); // tent
/// ```
@immutable
final class MarkdownSelection {
  /// Creates a selection from [start] to [end], or the place of the cursor
  /// at [start] when there is no [end].
  const MarkdownSelection(this.text, this.start, [int? end])
    : end = end ?? start,
      assert(start >= 0, 'the selection starts in the text'),
      assert(end == null || start <= end, 'the selection starts at its start');

  /// The whole Markdown text.
  final String text;

  /// Where the selection starts, as an offset in [text].
  final int start;

  /// Where the selection ends. The same as [start] for a cursor.
  final int end;

  /// Whether nothing is selected, and [start] is the place of a cursor.
  bool get isCursor => start == end;

  /// The selected text.
  String get selected => text.substring(start, end);

  // Text.

  /// Puts [mark] on the selected text, or takes it off when all of it has
  /// the mark.
  ///
  /// Each line gets delimiters of its own, as marks end with their paragraph,
  /// and list markers stay outside. A cursor inside a word marks the word.
  /// Elsewhere it gets a pair of delimiters to type between, and from the end
  /// of marked text it goes past the delimiter, so that pressing the shortcut
  /// again ends what it began.
  MarkdownSelection toggle(Mark mark) {
    if (isCursor) return _toggleAtCursor(mark);
    final targets = _targets(mark);
    if (targets.isEmpty) return this;
    if (targets.every((target) => target.around != null)) {
      return _apply([for (final target in targets) ...target.around!.removal]);
    }
    // Markdown does not take every place for a delimiter, such as one between
    // a letter and a bracket, or in two cells of a table. The ends of words
    // are mostly fine.
    for (final selection in [this, _wholeWords]) {
      final marked = selection._apply([
        for (final target in selection._targets(mark))
          if (target.around == null) ...selection._mark(target, mark),
      ]);
      if (marked._targets(mark).every((target) => target.around != null) &&
          _readsLike(marked, mark)) {
        return marked;
      }
    }
    return this;
  }

  /// The parts of the selection that [mark] can go on.
  List<_Target> _targets(Mark mark) {
    final targets = <_Target>[];
    for (final line in _lines) {
      if (line.fence != null) continue;
      final from = _textStart(line);
      var a = math.max(start, from);
      var b = math.min(end, line.end);
      while (a < b && _isBlank(text[a])) {
        a++;
      }
      while (b > a && _isBlank(text[b - 1])) {
        b--;
      }
      if (a < b) {
        targets.add(_Target(line, from, a, b, _pairs(line, from, mark)));
      }
    }
    return targets;
  }

  MarkdownSelection get _wholeWords {
    bool isSpace(int at) => _isBlank(text[at]) || text[at] == '\n';
    var (a, b) = (start, end);
    while (a > 0 && !isSpace(a) && !isSpace(a - 1)) {
      a--;
    }
    while (b < text.length && !isSpace(b - 1) && !isSpace(b)) {
      b++;
    }
    return MarkdownSelection(text, a, b);
  }

  /// Makes the selected text a link to [url], or selects the target of the
  /// link that the selection is in.
  ///
  /// Without a [url], the cursor goes where to type it. A selected URL
  /// becomes the target, and the cursor goes where to type the text.
  MarkdownSelection link([String? url]) {
    final line = _lines.first;
    if (line.fence != null || end > line.end) return this;
    final from = _textStart(line);
    if (start < from) return this;
    final read = MarkdownLine(text, from, line.end);
    for (final MapEntry(key: open, value: close) in read.brackets.entries) {
      final target = read.targets[close + 1];
      if (close > open && target != null && open <= start && end <= target) {
        return MarkdownSelection(text, close + 2, target);
      }
    }
    final isUrl = url == null && _url.hasMatch(selected);
    final label = isUrl ? '' : selected;
    var target = isUrl ? selected : url ?? '';
    if (target.contains(RegExp(r'[\s()]')) && !target.contains(_angles)) {
      target = '<$target>';
    }
    final result = _apply([_Edit(start, end, '[$label]($target)')]);
    // Not every text can be the text of a link: in code it stays as it is, and
    // half of another link breaks both.
    final word = label.isEmpty ? 'x' : label;
    final check = text.replaceRange(start, end, '[$word](https://a.b)');
    if (_read(check) != _read(text.replaceRange(start, end, word))) return this;
    // Where the first empty part is, or else after the link.
    final cursor = label.isEmpty
        ? start + 1
        : target.isEmpty
        ? start + label.length + 3
        : start + label.length + target.length + 4;
    return MarkdownSelection(result.text, cursor);
  }

  /// Puts [pasted] in place of the selection. A URL makes a link of the
  /// selected text instead of replacing it.
  MarkdownSelection paste(String pasted) {
    final url = pasted.trim();
    final isOnText =
        !isCursor && !selected.contains('\n') && !_url.hasMatch(selected);
    if (isOnText && _url.hasMatch(url)) {
      final linked = link(url);
      if (linked.text != text) return linked;
    }
    final at = start + pasted.length;
    return MarkdownSelection(text.replaceRange(start, end, pasted), at);
  }

  // Lines.

  /// Makes the selected lines headings of [level], or plain text again when
  /// all of them are.
  MarkdownSelection toggleHeading(int level) {
    assert(level >= 1 && level <= 6, 'a heading has a level from 1 to 6');
    final hashes = '${'#' * level} ';
    return _toggleLines((_) => hashes);
  }

  /// Makes the selected lines a bullet list, or plain text again.
  MarkdownSelection toggleBullets() => _toggleLines((_) => '- ');

  /// Makes the selected lines a numbered list, or plain text again.
  MarkdownSelection toggleNumbers() =>
      _toggleLines((index) => '${index + 1}. ');

  /// Makes the selected lines tasks to check, or plain text again.
  MarkdownSelection toggleTasks() => _toggleLines((_) => '- [ ] ');

  /// Puts the selected lines in a quote, or takes them out of one.
  MarkdownSelection toggleQuote() {
    final lines = _withWholeCode(_lines);
    final isOn = lines.every((line) => text.startsWith('>', line.start));
    final quote = text.substring(lines.first.start, lines.first.inside);
    final outside = isOn ? quote.replaceFirst(RegExp('>[ \t]?'), '') : quote;
    return _apply([
      ?_gapAbove(lines.first, outside, isNeeded: (above) => isOn),
      for (final line in lines)
        if (isOn)
          _Edit(
            line.start,
            line.start + (text.startsWith('> ', line.start) ? 2 : 1),
            '',
          )
        else
          _Edit(line.start, null, '> '),
      ?_gapBelow(
        lines.last,
        outside,
        isNeeded: (below) => isOn
            ? _interruptsNothing(below)
            : below.quote == quote && _isText(below) && !below.isList,
      ),
    ]);
  }

  /// Checks the task that the selection is in, or unchecks it.
  MarkdownSelection toggleTask() {
    final item = _Item(text, _lines.first);
    if (item.box.isEmpty) return this;
    final at = item.textStart - item.box.length + 1;
    return _apply([_Edit(at, at + 1, item.box[1] == ' ' ? 'x' : ' ')]);
  }

  /// Starts a new line, as Enter does: a list goes on with its next item, and
  /// a quote with its next line.
  ///
  /// In an item without text it ends the list with an empty line, or goes
  /// one level up in a nested one. Code keeps its indentation. Numbers after
  /// a new item go up.
  MarkdownSelection newLine() {
    if (!isCursor) {
      return MarkdownSelection(
        text.replaceRange(start, end, ''),
        start,
      ).newLine();
    }
    final line = _lines.first;
    final item = _Item(text, line);
    MarkdownSelection insert(String lineStart) => _apply([
      _Edit(start, null, lineStart),
      // What was between two words is not wanted at the start of an item.
      if (lineStart != '\n') _Edit(start, _skipBlanks(start), ''),
    ]);

    if (line.fence != null) {
      if (start < item.textStart) return insert('\n${item.quote}');
      final indent = item.isList ? ' ' * item.textColumn : item.indent;
      return _apply([_Edit(start, null, '\n${item.quote}$indent')]);
    }
    if (start < item.textStart || !item.isList && item.quote.isEmpty) {
      return insert('\n');
    }
    if (_skipBlanks(item.textStart) == line.end) {
      if (item.isList && item.indent.isNotEmpty) {
        final out = outdent();
        if (out.text != text) return out;
      }
      final from = item.isList ? line.start + item.quote.length : line.start;
      final outside = item.isList ? item.quote : '';
      return _apply([
        // Text right below an item or quote would still be part of it.
        ?_gapAbove(line, outside, isNeeded: (above) => true),
        _Edit(from, line.end, ''),
      ]);
    }
    if (!item.isList) return insert('\n${item.quote}');
    final marker = '${_numberAfter(item) ?? ''}${item.delimiter}${item.gap}';
    final box = item.box.isEmpty ? '' : '[ ] ';
    return insert('\n${item.quote}${item.indent}$marker$box')._renumbered();
  }

  /// Moves the selected list items one level in, under the item above them,
  /// with everything they hold. In code it indents the lines.
  MarkdownSelection indent() {
    final lines = _lines;
    if (lines.first.fence == FencePart.code) {
      return _apply([
        for (final line in lines)
          if (line.fence == FencePart.code) _Edit(line.inside, null, '  '),
      ]);
    }
    final item = _Item(text, lines.first);
    if (!item.isList) return this;
    // An item goes in by as much as the text of the one before it.
    final sibling = _above(item, (above) => above.column == item.column);
    if (sibling == null) return this;
    final by = ' ' * (sibling.textColumn - item.column);
    final child = _above(item, (above) => above.column == sibling.textColumn);
    return _apply([
      for (final line in _withChildren(lines))
        if (_isPartOf(line, item)) _Edit(line.inside, null, by),
    ])._numbered(child == null ? 1 : _numberAfter(child))._renumbered();
  }

  /// Moves the selected list items one level out, with everything they hold.
  /// In code it takes indentation off the lines.
  MarkdownSelection outdent() {
    final lines = _lines;
    if (lines.first.fence == FencePart.code) {
      return _apply([
        for (final line in lines)
          if (line.fence == FencePart.code) ?_unindented(line, 2),
      ]);
    }
    final item = _Item(text, lines.first);
    if (!item.isList || item.column == 0) return this;
    final parent = _above(item, (above) => above.column < item.column);
    final by = item.column - (parent?.column ?? 0);
    // What an item holds moves with it, by as much as the item can.
    var column = item.column;
    final edits = <_Edit>[];
    for (final line in _withChildren(lines)) {
      if (!_isPartOf(line, item)) continue;
      final selected = _Item(text, line);
      if (line.start <= lines.last.start && selected.column < column) {
        column = selected.column;
      }
      if (_unindented(line, math.min(by, column)) case final edit?) {
        edits.add(edit);
      }
    }
    final moved = _apply(edits);
    return parent == null
        ? moved._renumbered()
        : moved._numbered(_numberAfter(parent))._renumbered();
  }

  _Edit? _unindented(SourceLine line, int by) {
    final to = math.min(_skipBlanks(line.inside), line.inside + by);
    return to > line.inside ? _Edit(line.inside, to, '') : null;
  }

  // A line in fewer quotes goes on with the paragraph above it, wherever it
  // starts.
  bool _isPartOf(SourceLine line, _Item item) {
    final other = _Item(text, line);
    return other.quote.trim() == item.quote.trim() &&
        !_isBlankLine(line, other);
  }

  // How it is done.

  /// The lines that the selection touches.
  List<SourceLine> get _lines {
    final lines = <SourceLine>[];
    for (final line in sourceLines(text)) {
      if (line.end < start && line.next <= start) continue;
      // A selection that ends at the start of a line leaves that line alone.
      if (lines.isNotEmpty && line.start >= end) break;
      lines.add(line);
    }
    return lines;
  }

  MarkdownSelection _toggleAtCursor(Mark mark) {
    final line = _lines.first;
    final from = _textStart(line);
    if (line.fence != null || start < from) return this;
    final (open, close) = _delimiters(mark);
    final pairs = _pairs(line, from, mark);
    for (final pair in pairs) {
      if (start == pair.textEnd) return MarkdownSelection(text, pair.end);
    }
    if (_isBetween(open, close, mark)) {
      return _apply([
        _Edit(start - open.length, start, ''),
        _Edit(start, start + close.length, ''),
      ]);
    }
    var a = start;
    var b = start;
    if (start > from &&
        start < line.end &&
        _isWordPart(text[start - 1]) &&
        _isWordPart(text[start])) {
      while (a > from && _isWordPart(text[a - 1])) {
        a--;
      }
      while (b < line.end && _isWordPart(text[b])) {
        b++;
      }
    }
    final target = _Target(line, from, a, b, pairs);
    if (target.around case final around?) return _apply(around.removal);
    if (a == b) {
      return MarkdownSelection(
        text.replaceRange(start, start, '$open$close'),
        start + open.length,
      );
    }
    final marked = _apply(_mark(target, mark));
    return _readsLike(marked, mark) ? marked : this;
  }

  /// Whether [marked], which has a [mark] more, has the same words and links.
  /// Delimiters that Markdown does not take would be among the words.
  bool _readsLike(MarkdownSelection marked, Mark mark) {
    // What was a link or bold in the text is just characters in code.
    if (mark == Mark.code) return true;
    return _read(text, withUrls: true) == _read(marked.text, withUrls: true);
  }

  // Whether the cursor is in a pair of delimiters with nothing in between.
  bool _isBetween(String open, String close, Mark mark) {
    if (!text.startsWith(close, start) ||
        !text.substring(0, start).endsWith(open)) {
      return false;
    }
    if (mark != Mark.strong && mark != Mark.emphasis) return true;
    // `**` is two of `*` too, but it is bold, and `***` is both.
    var before = 0;
    while (before < start && text[start - 1 - before] == '*') {
      before++;
    }
    return mark == Mark.strong ? before > 1 : before.isOdd;
  }

  List<_Edit> _mark(_Target target, Mark mark) {
    var (a, b) = (target.start, target.end);
    // Delimiters of two marks nest, and code has none inside it.
    final others = _units(target.line, target.from);
    for (var grew = true; grew;) {
      grew = false;
      for (final other in others) {
        final isSplit =
            other.start < b &&
            other.end > a &&
            (other.start < a || other.end > b) &&
            (other.isCode || !(other.textStart <= a && b <= other.textEnd));
        final isAround = a <= other.start && b >= other.end;
        if (isSplit && !isAround) {
          (a, b) = (math.min(a, other.start), math.max(b, other.end));
          grew = true;
        }
      }
    }
    var (before, after) = _delimiters(mark);
    if (mark == Mark.code) {
      // Code with backticks in it needs more of them around it.
      final inside = text.substring(a, b);
      var count = 1;
      while (inside.contains('`' * count)) {
        count++;
      }
      final ticks = '`' * count;
      final pad = ticks.length > 1 ? ' ' : '';
      (before, after) = ('$ticks$pad', '$pad$ticks');
    }
    return [
      _Edit(a, null, before),
      for (final pair in target.pairs)
        if (mark != Mark.code && pair.start >= a && pair.end <= b)
          ...pair.removal,
      _Edit(b, null, after, isAfter: true),
    ];
  }

  /// What a mark can go around or inside, but not split: other marks, links
  /// and URLs.
  List<_Pair> _units(SourceLine line, int from) {
    final read = MarkdownLine(text, from, line.end);
    return [
      for (final mark in const [
        Mark.code,
        Mark.strong,
        Mark.emphasis,
        Mark.strikethrough,
      ])
        ..._pairs(line, from, mark),
      for (final MapEntry(key: open, value: close) in read.brackets.entries)
        if (close > open)
          _Pair(
            open > from && text[open - 1] == '!' ? open - 1 : open,
            open + 1,
            close,
            math.min((read.targets[close + 1] ?? close) + 1, line.end),
          ),
      for (final url in _urls.allMatches(text.substring(from, line.end)))
        _Pair(from + url.start, 0, 0, from + url.end, isCode: true),
    ];
  }

  /// The delimiters of [mark] in [line], whose text starts at [from].
  List<_Pair> _pairs(SourceLine line, int from, Mark mark) {
    final read = MarkdownLine(text, from, line.end);
    if (mark == Mark.code) {
      return [
        for (final MapEntry(key: start, value: end) in read.code.entries)
          if (_codeDelimiter(start, end) case final length)
            _Pair(start, start + length, end - length, end, isCode: true),
      ];
    }
    if (_isDelimited(mark)) {
      return [
        for (final (:open, :close, :length, :char) in read.emphasis)
          if ((char == 0x7E) == (mark == Mark.strikethrough) &&
              (mark == Mark.emphasis) == (length == 1))
            _Pair(open, open + length, close, close + length),
      ];
    }
    final (open, close) = _delimiters(mark);
    final pairs = <_Pair>[];
    for (var at = from; ;) {
      final start = text.indexOf(open, at);
      if (start < 0) return pairs;
      final end = text.indexOf(close, start + open.length);
      if (end < 0 || end + close.length > line.end) return pairs;
      at = end + close.length;
      pairs.add(_Pair(start, start + open.length, end, at));
    }
  }

  /// The length of the delimiters of the code from [from] to [to], with the
  /// space that keeps them apart from backticks in the code.
  int _codeDelimiter(int from, int to) {
    var ticks = 0;
    while (text[from + ticks] == '`') {
      ticks++;
    }
    final isPadded =
        ticks > 1 &&
        to - from > 2 * ticks + 2 &&
        text[from + ticks] == ' ' &&
        text[to - ticks - 1] == ' ';
    return isPadded ? ticks + 1 : ticks;
  }

  MarkdownSelection _toggleLines(String Function(int index) markerOf) {
    final items = [
      for (final line in _lines)
        if (line.fence == null) _Item(text, line),
    ];
    // Blank lines between the selected ones stay blank.
    final used = [
      for (final item in items)
        if (items.length == 1 || item.textStart < item.line.end) item,
    ];
    if (used.isEmpty) return this;
    final markers = [
      for (final item in used)
        text.substring(item.markerStart, _headingEnd(item)),
    ];
    // Each level of a list counts for itself.
    final counts = <int, int>{};
    final wanted = [
      for (final item in used)
        markerOf(
          (counts..removeWhere((column, _) => column > item.column)).update(
            item.column,
            (count) => count + 1,
            ifAbsent: () => 0,
          ),
        ),
    ];
    // Any number is a number and any box a box.
    String kind(String marker) => marker
        .replaceFirst(RegExp(r'^\d+[.)]'), '1.')
        .replaceFirst(RegExp('^[*+]'), '-')
        .replaceFirst(RegExp(r'\[[xX]\]'), '[ ]')
        .trimRight();
    final isOn = markers.indexed.every(
      (entry) => kind(entry.$2) == kind(wanted[entry.$1]),
    );
    final (first, last) = (used.first, used.last);
    final isHeading = wanted.first.startsWith('#');
    final isEmpty = _headingEnd(first) >= first.line.end;
    return _apply([
      ?_gapAbove(
        first.line,
        first.quote,
        isNeeded: (above) => isOn
            ? _isText(above) && above.quote == first.quote
            // An item without text cannot follow a paragraph.
            : isEmpty && !isHeading && _isText(above) && !above.isList,
      ),
      ..._withMarkers([
        for (final (index, item) in used.indexed)
          (
            item: item,
            end: _headingEnd(item),
            marker: isOn ? '' : wanted[index],
            by:
                (isOn || isHeading ? 0 : wanted[index].indexOf(' ') + 1) -
                (item.isList ? item.textColumn - item.column : 0),
          ),
      ]),
      ?_gapBelow(
        last.line,
        last.quote,
        isNeeded: (below) => isOn
            ? _interruptsNothing(below) ||
                  isHeading && _isText(below) && !below.isList
            // The next line of a paragraph would go on in the item.
            : !isHeading &&
                  !last.isList &&
                  _isText(below) &&
                  !below.isList &&
                  below.quote == last.quote,
      ),
    ]);
  }

  /// The edits that give items other markers, and move what the items hold by
  /// as much as the new marker is wider than the old one.
  List<_Edit> _withMarkers(
    List<({_Item item, int end, String marker, int by})> changes,
  ) {
    final edits = <_Edit>[];
    final open = <({_Item item, int by})>[];
    final byLine = {for (final it in changes) it.item.line.start: it};
    for (final line in sourceLines(text)) {
      if (open.isEmpty && !byLine.containsKey(line.start)) continue;
      final item = _Item(text, line);
      final change = byLine[line.start];
      if (change == null && _isBlankLine(line, item)) continue;
      if (line.fence != FencePart.code) {
        open.removeWhere(
          (it) =>
              it.item.column >= item.column ||
              it.item.quote.trim() != item.quote.trim(),
        );
      }
      var by = 0;
      for (final it in open) {
        if (item.column >= it.item.textColumn) by += it.by;
      }
      if (by > 0) edits.add(_Edit(line.inside, null, ' ' * by));
      if (by < 0 && !item.indent.contains('\t')) {
        if (_unindented(line, -by) case final edit?) edits.add(edit);
      }
      if (change != null) {
        edits.add(_Edit(item.markerStart, change.end, change.marker));
        if (item.isList) open.add((item: item, by: change.by));
      }
    }
    return edits;
  }

  /// [lines] with all lines of the code blocks that they are in.
  List<SourceLine> _withWholeCode(List<SourceLine> lines) {
    final result = <SourceLine>[];
    final block = <SourceLine>[];
    var isIn = false;
    void endBlock() {
      if (isIn) result.addAll(block);
      block.clear();
      isIn = false;
    }

    for (final line in sourceLines(text)) {
      final isLast = line.start > lines.last.start;
      if (line.fence == null || line.fence == FencePart.open) endBlock();
      if (isLast && !isIn) break;
      block.add(line);
      isIn = isIn || line.start >= lines.first.start && !isLast;
    }
    endBlock();
    return result;
  }

  // Edits at the edges of what changes. Markdown takes a line of text right
  // below another as more of the same paragraph, so an empty line has to go
  // between two that are to be apart, in the quotes [outside].

  _Edit? _gapAbove(
    SourceLine line,
    String outside, {
    required bool Function(_Item above) isNeeded,
  }) {
    final above = sourceLines(text)
        .where((above) => above.next == line.start)
        .firstOrNull;
    if (above == null || above.start == line.start) return null;
    final item = _Item(text, above);
    return _isBlankLine(above, item) || !_isText(item) || !isNeeded(item)
        ? null
        : _Edit(line.start, null, '${outside.trimRight()}\n');
  }

  _Edit? _gapBelow(
    SourceLine line,
    String outside, {
    required bool Function(_Item below) isNeeded,
  }) {
    if (line.next == line.end) return null;
    final below = sourceLines(text)
        .where((below) => below.start == line.next)
        .firstOrNull;
    if (below == null) return null;
    final item = _Item(text, below);
    return _isBlankLine(below, item) || !isNeeded(item)
        ? null
        : _Edit(below.start, null, '${outside.trimRight()}\n', isAfter: true);
  }

  /// Whether the line of [item] has text that the next line can go on with.
  bool _isText(_Item item) =>
      item.line.fence == null &&
      _headingEnd(item) == item.textStart &&
      !isBreakAt(text, item.markerStart, item.line.end);

  /// Whether the line of [item] starts a list, except below a paragraph.
  bool _interruptsNothing(_Item item) => (item.number ?? 1) != 1;

  int _headingEnd(_Item item) {
    final heading = RegExp(
      r'#{1,6}(?:[ \t]+|$)',
      multiLine: true,
    ).matchAsPrefix(text, item.textStart);
    return heading == null
        ? item.textStart
        : math.min(heading.end, item.line.end);
  }

  /// Where the text of [line] starts, after its markers.
  int _textStart(SourceLine line) => _headingEnd(_Item(text, line));

  int _skipBlanks(int from) {
    var to = from;
    while (to < text.length && _isBlank(text[to])) {
      to++;
    }
    return to;
  }

  /// The nearest item above [item] in the same list that is [wanted].
  _Item? _above(_Item item, bool Function(_Item above) wanted) {
    _Item? found;
    for (final line in sourceLines(text)) {
      if (line.start >= item.line.start) break;
      if (line.fence != null) continue;
      final above = _Item(text, line);
      if (_isBlankLine(line, above)) continue;
      if (above.quote.trim() != item.quote.trim()) {
        found = null;
      } else if (above.isList) {
        if (wanted(above)) {
          found = above;
        } else if (above.column < item.column) {
          // It starts a list of its own, nested in this item.
          found = null;
        }
      } else if (above.column == 0) {
        found = null;
      }
    }
    return found;
  }

  bool _isBlankLine(SourceLine line, _Item item) =>
      !item.isList && item.textStart >= line.end;

  /// [lines], which start with a list item, and the lines after them that
  /// belong to the last one.
  List<SourceLine> _withChildren(List<SourceLine> lines) {
    final column = [
      for (final line in lines)
        if (_Item(text, line) case final item when !_isBlankLine(line, item))
          item.column,
    ].reduce(math.min);
    final result = [...lines];
    var blanks = <SourceLine>[];
    for (final line in sourceLines(text)) {
      if (line.start <= lines.last.start) continue;
      final item = _Item(text, line);
      if (_isBlankLine(line, item)) {
        blanks.add(line);
      } else if (item.column > column) {
        result
          ..addAll(blanks)
          ..add(line);
        blanks = [];
      } else {
        break;
      }
    }
    return result;
  }

  /// The number of an item after [item], if that has one.
  int? _numberAfter(_Item item) {
    final number = item.number;
    if (number == null) return null;
    // Some number every item 1, and leave the counting to Markdown.
    final before = _above(item, (above) => above.column == item.column);
    final isCounted = before == null || before.number != number;
    final after = _below(item);
    return isCounted && after?.number != number ? number + 1 : number;
  }

  _Item? _below(_Item item) {
    for (final line in sourceLines(text)) {
      if (line.start <= item.line.start) continue;
      final below = _Item(text, line);
      if (_isBlankLine(line, below) || below.column > item.column) continue;
      return below.column == item.column ? below : null;
    }
    return null;
  }

  /// Gives the first selected item the [number], when it has one.
  MarkdownSelection _numbered(int? number) {
    final item = _Item(text, _lines.first);
    if (number == null || item.number == null) return this;
    return _apply(_withMarkers([_renumber(item, number)]));
  }

  ({_Item item, int end, String marker, int by}) _renumber(
    _Item item,
    int number,
  ) {
    final marker = '$number${item.delimiter}';
    return (
      item: item,
      end: item.markerStart + item.marker.length,
      marker: marker,
      by: marker.length - item.marker.length,
    );
  }

  /// Counts the numbered items around the cursor again, each list from its
  /// own first number.
  MarkdownSelection _renumbered() {
    // Only the list that the cursor is in: from the last line above it that
    // is neither an item nor inside one, to the next.
    var block = <_Item>[];
    var isPast = false;
    for (final line in sourceLines(text)) {
      final item = _Item(text, line);
      final isInside =
          line.fence != null && item.column > 0 ||
          line.fence == null &&
              (item.isList || item.column > 0 || _isBlankLine(line, item));
      if (!isInside ||
          block.isNotEmpty && item.quote.trim() != block.last.quote.trim()) {
        if (isPast) break;
        block = [];
      }
      if (line.start <= start && start <= line.end) isPast = true;
      if (line.fence == null && item.isList) block.add(item);
    }
    final changes = <({_Item item, int end, String marker, int by})>[];
    final open = <({_Item first, int next, int? step})>[];
    for (final item in block) {
      while (open.isNotEmpty && open.last.first.column > item.column) {
        open.removeLast();
      }
      final number = item.number;
      final list = open.lastOrNull;
      if (list == null ||
          list.first.column < item.column ||
          list.first.delimiter != item.delimiter) {
        if (list != null && list.first.column == item.column) {
          open.removeLast();
        }
        open.add((first: item, next: (number ?? 0) + 1, step: null));
        continue;
      }
      if (number == null) continue;
      final step = list.step ?? (number == list.first.number ? 0 : 1);
      final wanted = step == 0 ? number : list.next;
      if (number != wanted) changes.add(_renumber(item, wanted));
      open.last = (first: list.first, next: wanted + 1, step: step);
    }
    return _apply(_withMarkers(changes));
  }

  /// Makes [edits], which are in order, and moves the selection with them.
  MarkdownSelection _apply(List<_Edit> edits) {
    if (edits.isEmpty) return this;
    final result = StringBuffer();
    final sorted = [...edits]..sort(_Edit.inOrder);
    var from = 0;
    var (movedStart, movedEnd) = (start, end);
    for (final edit in sorted) {
      result
        ..write(text.substring(from, edit.from))
        ..write(edit.text);
      from = edit.to;
      movedStart += edit.shift(start);
      movedEnd += edit.shift(end);
    }
    result.write(text.substring(from));
    return MarkdownSelection(
      '$result',
      movedStart,
      math.max(movedStart, movedEnd),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MarkdownSelection &&
      other.text == text &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(text, start, end);

  @override
  String toString() => isCursor
      ? 'MarkdownSelection(${text.replaceRange(start, end, '|')})'
      : 'MarkdownSelection('
            '${text.replaceRange(start, end, '[$selected]')})';
}

final _urls = RegExp(r'\bhttps?://[^\s<>()]+');

final _angles = RegExp('[<>\n]');

final _url = RegExp(r'^(?:https?://|mailto:)[^\s<>()]+$');

/// What a person reads in [markdown], without its marks.
String _read(String markdown, {bool withUrls = false}) =>
    PlainTextWriter(includeLinkUrls: withUrls)
        .write(const MarkdownAdapter().parse(markdown));

bool _isBlank(String char) => char == ' ' || char == '\t' || char == '\r';

bool _isWordPart(String char) =>
    !_isBlank(char) && !'.,;:!?()[]{}<>"*_~`/\\|\n'.contains(char);

bool _isDelimited(Mark mark) =>
    mark == Mark.strong || mark == Mark.emphasis || mark == Mark.strikethrough;

(String, String) _delimiters(Mark mark) => switch (mark) {
  Mark.strong => ('**', '**'),
  Mark.emphasis => ('*', '*'),
  Mark.strikethrough => ('~~', '~~'),
  Mark.code => ('`', '`'),
  Mark.math => (r'$', r'$'),
  Mark.underline => ('<u>', '</u>'),
  Mark.superscript => ('<sup>', '</sup>'),
  Mark.subscript => ('<sub>', '</sub>'),
};

/// The delimiters around marked text, from [start] to [textStart] and from
/// [textEnd] to [end].
class _Pair {
  const _Pair(
    this.start,
    this.textStart,
    this.textEnd,
    this.end, {
    this.isCode = false,
  });

  final int start;
  final int textStart;
  final int textEnd;
  final int end;
  final bool isCode;

  List<_Edit> get removal => [
    _Edit(start, textStart, ''),
    _Edit(textEnd, end, ''),
  ];
}

/// The part of [line] that a mark goes on. Its text starts at [from].
class _Target {
  const _Target(this.line, this.from, this.start, this.end, this.pairs);

  final SourceLine line;
  final int from;
  final int start;
  final int end;
  final List<_Pair> pairs;

  /// The delimiters that are around all of it.
  _Pair? get around {
    for (final pair in pairs) {
      final isInside = start == end
          ? pair.textStart <= start && end <= pair.textEnd
          : pair.start <= start && end <= pair.end;
      if (isInside) return pair;
    }
    return null;
  }
}

/// A replacement of the text from [from] to [to], or an insertion at [from].
class _Edit {
  const _Edit(this.from, int? to, this.text, {this.isAfter = false})
    : to = to ?? from;

  final int from;
  final int to;
  final String text;

  /// Whether an insertion goes after a cursor that is at the same place.
  final bool isAfter;

  /// How far this moves a cursor at [at].
  int shift(int at) {
    if (at < from || at == from && (isAfter || to > from)) return 0;
    if (at >= to) return text.length - (to - from);
    // A cursor in what is replaced stays as far into it as it can.
    return math.min(text.length - (at - from), 0);
  }

  // An insertion comes before a removal at the same place.
  static int inOrder(_Edit a, _Edit b) =>
      a.from != b.from ? a.from - b.from : a.to - b.to;
}

/// A line taken apart: the markers of quotes, the indentation, and the marker
/// of a list item with its box.
class _Item {
  factory _Item(String text, SourceLine line) {
    final source = text.substring(line.inside, line.end);
    final match = _pattern.firstMatch(source)!;
    final quote = text.substring(line.start, line.inside);
    final indent = match[1]!;
    final isItem =
        match[2] != null &&
        line.fence != FencePart.code &&
        !isBreakAt(text, line.inside + indent.length, line.end);
    return _Item._(
      line,
      quote,
      indent,
      isItem ? match[2]! : '',
      isItem ? match[3]! : '',
      isItem ? match[4] ?? '' : '',
    );
  }

  const _Item._(
    this.line,
    this.quote,
    this.indent,
    this.marker,
    this._space,
    this.box,
  );

  static final _pattern = RegExp(
    r'^([ \t]*)'
    r'(?:([-*+]|\d{1,9}[.)])([ \t]+|$)(\[[ xX]\](?:[ \t]+|$))?)?',
  );

  final SourceLine line;
  final String quote;
  final String indent;
  final String marker;
  final String _space;

  /// The box of a task and the space after it, or nothing.
  final String box;

  bool get isList => marker.isNotEmpty;

  /// The space between the marker and the text of the next item. More than
  /// four are the indentation of code.
  String get gap => _space.isEmpty || _space.length > 4 ? ' ' : _space;

  int get markerStart => line.start + quote.length + indent.length;

  int get textStart => markerStart + marker.length + _space.length + box.length;

  /// How far in the line starts. A tab counts as four.
  int get column => indent.replaceAll('\t', '    ').length;

  /// Where a list in this item starts.
  int get textColumn => column + marker.length + gap.length;

  /// The number of an item in a numbered list.
  int? get number =>
      isList ? int.tryParse(marker.substring(0, marker.length - 1)) : null;

  /// What follows the number, or the bullet.
  String get delimiter => isList ? marker[marker.length - 1] : '';
}
