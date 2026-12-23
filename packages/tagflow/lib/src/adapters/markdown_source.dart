import 'dart:math';

import 'package:collection/collection.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:meta/meta.dart';
import 'package:tagflow/src/model/blocks.dart';

/// A text in lines, split where the Markdown parser splits it.
@internal
final class SourceText {
  /// Finds the lines of [text].
  SourceText(this.text) {
    var start = 0;
    for (var i = 0; i < text.length; i++) {
      final char = text.codeUnitAt(i);
      if (char != 0x0A && char != 0x0D) continue;
      starts.add(start);
      ends.add(i);
      if (char == 0x0D && i + 1 < text.length && text[i + 1] == '\n') i++;
      start = i + 1;
    }
    if (start < text.length) {
      starts.add(start);
      ends.add(text.length);
    }
  }

  /// The text.
  final String text;

  /// Where each line starts.
  final List<int> starts = [];

  /// Where each line ends, before its line break.
  final List<int> ends = [];

  /// How many lines there are.
  int get length => starts.length;

  /// The line break after [line], or an empty string at the end of the text.
  String breakAfter(int line) => text.substring(
    ends[line],
    line + 1 < length ? starts[line + 1] : text.length,
  );

  /// The line break this text uses first.
  late final String lineBreak = switch (length) {
    0 => '\n',
    _ when breakAfter(0).isEmpty => '\n',
    _ => breakAfter(0),
  };
}

/// Where the front matter and byte order mark at the start of [text] end, and
/// the lines of the front matter, if there is any.
@internal
({int end, String? yaml}) readFrontMatter(String text) {
  final start = text.startsWith('\uFEFF') ? 1 : 0;
  final match = _frontMatter.matchAsPrefix(text, start);
  if (match == null) return (end: start, yaml: null);
  for (final end in _frontMatterEnd.allMatches(text, match.end)) {
    return (end: end.end, yaml: text.substring(match.end, end.start));
  }
  return (end: start, yaml: null);
}

// As in pandoc, a blank line after the dashes makes them a divider.
final _frontMatter = RegExp(r'---[ \t]*(?:\r\n?|\n)(?![ \t]*(?:[\r\n]|$))');
final _frontMatterEnd = RegExp(
  r'(?<=[\r\n])(?:---|\.\.\.)[ \t]*(?:\r\n?|\n|$)',
);

/// What stands before every line of a [SourceLevel].
@internal
sealed class LinePrefix {
  const LinePrefix();

  /// [line] with this prefix.
  String wrap(String line);
}

/// No prefix: the text itself, or Markdown inside an HTML block.
@internal
final class NoPrefix extends LinePrefix {
  /// The absence of a prefix.
  const NoPrefix();

  @override
  String wrap(String line) => line;
}

/// The [marker] of a quote or callout, such as `> `.
@internal
final class QuotePrefix extends LinePrefix {
  /// A prefix of [marker].
  const QuotePrefix(this.marker);

  /// Starts each line.
  final String marker;

  @override
  String wrap(String line) =>
      line.isEmpty ? marker.trimRight() : '$marker$line';
}

/// The [indent] of the content of a list item or footnote.
@internal
final class IndentPrefix extends LinePrefix {
  /// A prefix of [indent].
  const IndentPrefix(this.indent);

  /// Starts each line with content. The parser keeps the indent of a blank
  /// line, as in code, so those have none.
  final String indent;

  @override
  String wrap(String line) => isBlankLine(line) ? line : '$indent$line';
}

/// Whether [line] holds only spaces and tabs.
@internal
bool isBlankLine(String line) {
  for (var i = 0; i < line.length; i++) {
    final char = line.codeUnitAt(i);
    if (char != 0x20 && char != 0x09) return false;
  }
  return true;
}

/// The lines that one run of the block parser reads: those of the text, or
/// of the content of one quote, callout, list item or footnote.
///
/// Every line of a level is the end of a line of the text, after the
/// markers of the containers around it.
@internal
final class SourceLevel {
  SourceLevel._(this.source, this.parent);

  /// The text.
  final SourceText source;

  /// The level that holds the container of this one.
  final SourceLevel? parent;

  /// What stands before the lines within [parent].
  LinePrefix own = const NoPrefix();

  List<md.Line> _lines = const [];
  bool _wasRead = false;

  /// The recorded nodes, in order.
  final List<md.Element> _nodes = [];

  /// The line of [parent] this level starts at.
  int _offset = 0;

  // Markdown in an HTML block can end in the middle of a line, `_cut`
  // characters before the end of it.
  int? _cutLine;
  int _cut = 0;
  late final SourceLevel? _cutting = _cutLine == null ? parent?._cutting : this;

  /// The number of the first line in the text.
  late final int first = _offset + (parent?.first ?? 0);

  /// Where the content of line number [line] of the text ends.
  int endOf(int line) {
    final level = _cutting;
    if (level == null) return source.ends[line];
    final end = level.parent?.endOf(line) ?? source.ends[line];
    return line == level._cutLine ? end - level._cut : end;
  }

  /// Where the content of line number [line] of the text starts.
  int startOf(int line) {
    final start = endOf(line) - _lines[line - first].content.length;
    return start < source.starts[line] ? source.starts[line] : start;
  }

  /// [line] as a line of the text, after the markers of every container.
  String wrap(String line) {
    final wrapped = own.wrap(line);
    return parent?.wrap(wrapped) ?? wrapped;
  }

  /// What [wrap] puts before a line with content.
  late final String prefix = () {
    final line = wrap('.');
    return line.substring(0, line.length - 1);
  }();
}

/// The source of the blocks made from one piece of Markdown.
///
/// That is one block, unless images or display math split a paragraph or
/// several elements share the lines of an HTML block.
@internal
final class SourceUnit {
  /// The lines from [from] up to [to] at [level].
  SourceUnit(this.level, this.from, this.to, this.blocks);

  /// Where the lines are.
  final SourceLevel level;

  /// The number of the first line in the text.
  final int from;

  /// The number of the line after the last one, without blank lines at the
  /// end.
  final int to;

  /// The blocks, in order.
  final List<SourceBlock> blocks;

  /// Where the source starts, after the markers of the containers.
  int get start => level.startOf(from);

  /// Where the source ends.
  int get end => level.endOf(to - 1);
}

/// What is known about the source of one block.
@internal
final class SourceBlock {
  /// Creates the source of the block [id].
  const SourceBlock(this.id, {this.inner, this.box});

  /// The id of the block.
  final String id;

  /// The source of its children, or null when it is not known.
  final SourceChildren? inner;

  /// The box of a task.
  final TaskBox? box;
}

/// The box of a task: the offset of its state in the text.
///
/// The list parser reads a plain one, right after the marker and before a
/// space, the same whatever its state.
@internal
typedef TaskBox = ({int offset, bool isPlain});

/// How the children of a container stand in the source.
@internal
enum ChildLayout {
  /// Blocks on lines of their own.
  blocks,

  /// List items.
  items,

  /// Blocks after a marker, on the same line as the first one.
  afterMarker,

  /// Footnotes, anywhere in the text.
  footnotes,

  /// Blocks that share lines with something else, such as an HTML tag.
  shared,
}

/// The source of the children of one container, or of the whole text.
@internal
final class SourceChildren {
  /// The lines from [from] up to [to] at [level], in a container at [outer].
  SourceChildren(
    this.level,
    this.from,
    this.to,
    this.units, {
    required this.outer,
    this.layout = ChildLayout.blocks,
  });

  /// Where the lines are.
  final SourceLevel level;

  /// Where the container is.
  final SourceLevel outer;

  /// The number of the first line in the text.
  final int from;

  /// The number of the line after the last one.
  final int to;

  /// The source of the children that have any, in order.
  final List<SourceUnit> units;

  /// How the children stand in the source.
  final ChildLayout layout;

  /// These lines with other [units].
  SourceChildren withUnits(List<SourceUnit> units, {ChildLayout? layout}) =>
      SourceChildren(
        level,
        from,
        to,
        units,
        outer: outer,
        layout: layout ?? this.layout,
      );
}

typedef _Range = ({SourceLevel level, int from, int to});

/// A container that is being parsed, with a level for each part of it.
final class _Frame {
  _Frame(this.level);

  final SourceLevel? level;
  final List<SourceLevel> parts = [];
}

/// Records where a Markdown parser finds blocks.
///
/// `package:markdown` does not say, and its nested parsers see lines without
/// the markers around them. Its containers do hand those on line by line, so
/// this keeps the lines of every parser as a [SourceLevel], with the first
/// line it stands for.
@internal
final class MarkdownRecorder {
  /// Creates a recorder for one parse of [text].
  MarkdownRecorder(String text) : source = SourceText(text);

  /// The text.
  final SourceText source;

  /// Whether the policy's `maxBlocks` left out some of the text.
  bool isCutOff = false;

  /// The level of the text itself.
  late final SourceLevel root = SourceLevel._(source, null);

  final _ranges = Map<md.Node, _Range>.identity();

  // The level inside each container, and the box of each task.
  final _levels = Map<md.Node, SourceLevel>.identity();
  final _boxes = Map<md.Node, TaskBox>.identity();

  /// The nodes that became the children of each block, with their ids.
  final _placed = <String?, List<(String, md.Node)>>{};

  final _frames = <_Frame>[];
  final _parsers = Expando<SourceLevel>();
  bool _hasRoot = false;

  // Where in which HTML block the last piece of Markdown started.
  md.Node? _html;
  int _htmlOffset = 0;
  int _htmlLine = 0;
  int _htmlLineStart = 0;

  List<md.BlockSyntax>? _syntaxes;

  /// A document that parses like [document] and records what it finds.
  ///
  /// It reads the text, or the Markdown between [start] and [end] in the raw
  /// HTML block [html].
  md.Document document(
    md.Document document, {
    md.Element? html,
    int start = 0,
    int end = 0,
  }) {
    if (html == null) {
      // A document that only reads inline content is never parsed.
      final level = _hasRoot ? SourceLevel._(source, null) : root;
      _hasRoot = true;
      return _RecordingDocument(document, this, level);
    }
    return _RecordingDocument(document, this, _pieceOf(html, start, end));
  }

  SourceLevel _pieceOf(md.Element html, int start, int end) {
    final range = _ranges[html];
    if (range == null) return SourceLevel._(source, null);
    final text = html.attributes['html']!;
    if (!identical(html, _html) || start < _htmlOffset) {
      _html = html;
      _htmlOffset = 0;
      _htmlLineStart = 0;
      // The parser can start a block with a line break of its own.
      _htmlLine = text.startsWith('\n') ? range.from - 1 : range.from;
    }
    void skipTo(int offset) {
      for (; _htmlOffset < offset; _htmlOffset++) {
        if (text.codeUnitAt(_htmlOffset) != 0x0A) continue;
        _htmlLine++;
        _htmlLineStart = _htmlOffset + 1;
      }
    }

    skipTo(start);
    final level = SourceLevel._(source, range.level).._offset = _htmlLine;
    // What is left of the last line. The parser trims the end of the block,
    // and ends one in a list with a line break.
    skipTo(end);
    var line = _htmlLine;
    var length = end - _htmlLineStart;
    if (end > start && text[end - 1] == '\n') {
      line--;
      length = end - 1 - (end < 2 ? 0 : text.lastIndexOf('\n', end - 2) + 1);
    }
    if (line < level._offset) return level;
    level
      .._cutLine = range.level.first + line
      .._cut = range.level._lines[line].content.length - length;
    return level;
  }

  /// Notes that [node] becomes the block [id] in the block [parent], or at
  /// the top level.
  void place(String? parent, String id, md.Node node) =>
      (_placed[parent] ??= []).add((id, node));

  /// Notes that a `<details>` element starts in the raw HTML block [html].
  void open(md.Element details, md.Node html) {
    if (_ranges[html] case final range?) _ranges[details] = range;
  }

  /// Notes that a `<details>` element ends with the block [last].
  void close(md.Element details, md.Node last) {
    final range = _ranges[details];
    final end = _ranges[last];
    if (range == null || end == null || range.level != end.level) return;
    if (end.to <= range.to) return;
    _ranges[details] = (level: range.level, from: range.from, to: end.to);
  }

  void _create() {
    final frame = _frames.last;
    frame.parts.add(SourceLevel._(source, frame.level));
  }

  SourceLevel _levelOf(md.BlockParser parser) {
    if (_parsers[parser] case final level?) return level;
    final level = _frames.last.parts.last
      .._lines = parser.lines
      .._wasRead = true;
    _parsers[parser] = level;
    return level;
  }

  /// Runs [parse] and records the node it returns.
  T _record<T extends md.Node?>(
    md.BlockParser parser,
    T Function(md.BlockParser parser) parse, {
    bool isUnderline = false,
  }) {
    final level = _levelOf(parser);
    final at = _positionOf(parser);
    // A setext heading starts where the text over the line does.
    final from = isUnderline ? at + 1 - parser.linesToConsume.length : at;
    final frame = _Frame(level);
    _frames.add(frame);
    final T node;
    try {
      node = parse(parser);
    } finally {
      _frames.removeLast();
    }
    if (node is! md.Element) return node;
    var to = _positionOf(parser);
    while (to > from + 1 && level._lines[to - 1].isBlankLine) {
      to--;
    }
    level._nodes.add(node);
    _ranges[node] = (level: level, from: from, to: to);
    switch (node.tag) {
      case 'ul' || 'ol':
        _recordItems(node, level, from, to, frame.parts);
      case 'blockquote':
        _recordContent(node, frame, from, _quotePrefix(level, from));
      case 'div':
        // The first line is the type of an alert.
        final next = from + 1 < to ? from + 1 : from;
        _recordContent(node, frame, from + 1, _quotePrefix(level, next));
      case 'li':
        _recordContent(node, frame, from, const IndentPrefix('    '));
    }
    return node;
  }

  void _recordContent(
    md.Element node,
    _Frame frame,
    int from,
    LinePrefix prefix,
  ) {
    final level = frame.parts.singleOrNull;
    if (level == null || !level._wasRead) return;
    level
      .._offset = from
      ..own = prefix;
    _levels[node] = level;
  }

  static final _quoteMarker = RegExp(r'^ {0,3}>[ \t]?');

  LinePrefix _quotePrefix(SourceLevel level, int line) {
    final content = level._lines[line].content;
    final marker = _quoteMarker.stringMatch(content);
    return QuotePrefix(marker == null || marker == content ? '> ' : marker);
  }

  /// Finds the lines of each item of [list], which are not told. Every line
  /// of the list belongs to an item, whose parser gets them all except for
  /// blank ones at both ends.
  void _recordItems(
    md.Element list,
    SourceLevel level,
    int from,
    int to,
    List<SourceLevel> parts,
  ) {
    final items = [...?list.children];
    if (items.length != parts.length) return;
    final ranges = <(int, int)>[];
    final boxes = <TaskBox?>[];
    var line = from;
    for (final part in parts) {
      while (line < to && level._lines[line].isBlankLine) {
        line++;
      }
      if (line >= to) return;
      final content = level._lines[line].content;
      final marker = ItemMarker.of(content);
      if (marker == null) return;
      var start = marker.end;
      final box = _box.matchAsPrefix(content, start);
      if (box != null) start = box.end;
      final startsBlank = isBlankLine(content.substring(start));
      if (!part._wasRead && !startsBlank) return;
      part
        .._offset = startsBlank ? line + 1 : line
        ..own = IndentPrefix(marker.indent);
      var end = part._offset + part._lines.length;
      if (end > to && !startsBlank) return;
      if (part._lines.isNotEmpty) {
        final first = level._lines[part._offset].content;
        if (!first.endsWith(part._lines.first.content.trimLeft())) return;
      }
      final next = end;
      while (end > line + 1 && level._lines[end - 1].isBlankLine) {
        end--;
      }
      ranges.add((line, end < line + 1 ? line + 1 : end));
      boxes.add(switch (box) {
        null => null,
        // Counted from the end of the line, as every level is.
        final box => (offset: box.end - 3 - content.length, isPlain: true),
      });
      line = next < line + 1 ? line + 1 : next;
    }
    for (; line < to; line++) {
      if (!level._lines[line].isBlankLine) return;
    }
    for (final (index, item) in items.indexed) {
      final (from, to) = ranges[index];
      _ranges[item] = (level: level, from: from, to: to);
      _levels[item] = parts[index];
      if (boxes[index] case final box?) _boxes[item] = box;
    }
  }

  static final _box = RegExp(r' {0,3}\[[ xX]\][ \t]');

  /// The source of [blocks], which the parse made, and of the footnotes at
  /// the end of them.
  ({SourceChildren children, SourceBlock? footnotes}) layout(
    List<Block> blocks,
  ) {
    var placed = _placed[null] ?? const [];
    var content = blocks;
    SourceBlock? footnotes;
    if ((placed.lastOrNull, blocks.lastOrNull)
        case (
          (final id, md.Element(tag: 'section', :final children?)),
          final ListBlock list,
        )
        when list.id == id) {
      placed = placed.sublist(0, placed.length - 1);
      content = blocks.sublist(0, blocks.length - 1);
      footnotes = SourceBlock(
        id,
        inner: _items(
          list,
          children.first as md.Element,
          root,
          0,
          source.length,
          ChildLayout.footnotes,
        ),
      );
    }
    final children =
        _children(content, placed, root, root, 0, source.length) ??
        // Something unforeseen: one unit for all of it.
        SourceChildren(root, 0, source.length, [
          if (content.isNotEmpty)
            SourceUnit(root, 0, source.length, [
              for (final block in content) SourceBlock(block.id),
            ]),
        ], outer: root);
    return (
      // Top-level lines are nobody else's, whatever they hold.
      children: children.withUnits(children.units, layout: ChildLayout.blocks),
      footnotes: footnotes,
    );
  }

  SourceChildren? _items(
    ListBlock list,
    md.Element node,
    SourceLevel level,
    int from,
    int to,
    ChildLayout layout,
  ) => _children(
    list.items,
    [
      for (final (index, item)
          in (node.children ?? const [])
              .whereType<md.Element>()
              .where((item) => item.tag == 'li')
              .indexed)
        ('${list.id}.$index', item),
    ],
    level,
    level,
    from,
    to,
    layout,
  );

  /// The source of [blocks], the children of one container that were made
  /// from the nodes in [placed]. Null when a place is not known.
  SourceChildren? _children(
    List<Block> blocks,
    List<(String, md.Node)> placed,
    SourceLevel level,
    SourceLevel outer,
    int from,
    int to, [
    ChildLayout layout = ChildLayout.blocks,
  ]) {
    final ranges = _rangesOf(placed, level, from, to);
    if (ranges == null) return null;
    final units = <SourceUnit>[];
    var shared = false;
    var at = 0;
    for (final (index, (id, node)) in placed.indexed) {
      final start = at;
      while (at < blocks.length && _isFrom(blocks[at].id, id)) {
        at++;
      }
      if (at == start) continue;
      final range = ranges[index];
      final sources = [
        for (var i = start; i < at; i++)
          if (at - start == 1 && blocks[i].id == id)
            _block(blocks[i], node, range)
          else
            SourceBlock(blocks[i].id),
      ];
      final first = range.level.first + range.from;
      final end = range.level.first + range.to;
      if (range.level != level) shared = true;
      if (layout != ChildLayout.footnotes &&
          units.isNotEmpty &&
          first < units.last.to) {
        // Elements of one HTML block.
        shared = true;
        var from = first;
        var to = end;
        final merged = <SourceBlock>[];
        while (units.isNotEmpty && units.last.to > first) {
          final last = units.removeLast();
          from = min(from, last.from);
          to = max(to, last.to);
          merged.insertAll(0, last.blocks);
        }
        units.add(SourceUnit(level, from, to, [...merged, ...sources]));
      } else {
        units.add(SourceUnit(range.level, first, end, sources));
      }
    }
    if (at != blocks.length) return null;
    return SourceChildren(
      level,
      from,
      to,
      units,
      outer: outer,
      layout: shared ? ChildLayout.shared : layout,
    );
  }

  /// Whether a block with [id] was made from the node placed as [node].
  bool _isFrom(String id, String node) =>
      id.startsWith(node) &&
      (id.length == node.length || id[node.length] == '.');

  /// Where each of the [placed] nodes is, on the lines of [level] from
  /// [start] to [end], or null when that is not known.
  ///
  /// The paragraphs of a tight list lose their node, and those of a task get
  /// another one, so they are matched in order.
  List<_Range>? _rangesOf(
    List<(String, md.Node)> placed,
    SourceLevel level,
    int start,
    int end,
  ) {
    for (final (_, node) in placed) {
      // Footnotes in an HTML block are collected in it, not in the text.
      if (node case md.Element(tag: 'section', :final children?)) {
        final notes = [
          for (final note in (children.first as md.Element).children!)
            ?_ranges[note],
        ];
        if (notes.isEmpty) continue;
        _ranges[node] = (
          level: notes.first.level,
          from: notes.map((range) => range.from).min,
          to: notes.map((range) => range.to).max,
        );
      }
    }
    if (placed.every((entry) => _ranges.containsKey(entry.$2))) {
      return [for (final (_, node) in placed) _ranges[node]!];
    }
    final known = Set<md.Node>.identity()
      ..addAll(placed.map((entry) => entry.$2));
    final wanted = placed
        .where((entry) => !_ranges.containsKey(entry.$2))
        .length;
    // Text and a footnote next to it read as one paragraph in a tight list,
    // and as two in a loose one.
    final paragraphs = [true, false]
        .map(
          (isTight) => _paragraphs(level, start, end, known, isTight: isTight),
        )
        .firstWhereOrNull((paragraphs) => paragraphs.length == wanted);
    if (paragraphs == null) return null;
    var next = 0;
    final ranges = <_Range>[];
    for (final (_, node) in placed) {
      final range = _ranges[node];
      if (range == null && !(node is md.Element && node.tag == 'p')) {
        return null;
      }
      ranges.add(range ?? paragraphs[next++]);
    }
    for (var i = 1; i < ranges.length; i++) {
      // The elements of one HTML block can have the same lines.
      if (_ranges.containsKey(placed[i - 1].$2) &&
          _ranges.containsKey(placed[i].$2)) {
        continue;
      }
      final (level: a, :from, to: _) = ranges[i - 1];
      final (level: b, from: next, to: _) = ranges[i];
      if (b.first + next < a.first + from) return null;
    }
    return ranges;
  }

  /// The paragraphs on the lines of [level] from [start] to [end], other than
  /// the [known] nodes.
  List<_Range> _paragraphs(
    SourceLevel level,
    int start,
    int end,
    Set<md.Node> known, {
    required bool isTight,
  }) {
    final paragraphs = <_Range>[];
    md.Element? previous;
    for (final node in level._nodes) {
      final isNote = node.tag == 'li';
      final range = _ranges[node]!;
      final line = level.first + range.from;
      if (line < start || line >= end) continue;
      if (known.contains(node) ||
          !isNote && (node.tag != 'p' || !_hasText(range))) {
        previous = null;
        continue;
      }
      // A footnote inside a container is only its text, without a node.
      final goesOn = switch (previous?.tag) {
        null => false,
        'li' => isNote || isTight,
        _ => isNote && isTight,
      };
      if (goesOn) {
        final (:level, :from, to: _) = paragraphs.removeLast();
        paragraphs.add((level: level, from: from, to: range.to));
      } else {
        paragraphs.add(range);
      }
      previous = node;
    }
    return paragraphs;
  }

  /// Whether [range] holds more than whitespace, which includes what does not
  /// make a line blank for the parser: a form feed and `&nbsp;`.
  static bool _hasText(_Range range) => range.level._lines
      .getRange(range.from, range.to)
      .any((line) => line.content.replaceAll(_space, '').trim().isNotEmpty);

  static final _space = RegExp('&(?:nbsp|#160|#[xX][aA]0);');

  SourceBlock _block(Block block, md.Node node, _Range range) {
    final id = block.id;
    final from = range.level.first + range.from;
    final to = range.level.first + range.to;
    final placed = _placed[id] ?? const <(String, md.Node)>[];
    switch (block) {
      case ListBlock() when node is md.Element:
        return SourceBlock(
          id,
          inner: _items(block, node, range.level, from, to, ChildLayout.items),
        );
      case ListItem(:final checked):
        final level = _levels[node];
        if (level == null) return SourceBlock(id);
        final box = checked == null
            ? null
            : _boxOf(node, range, level, checked: checked);
        return SourceBlock(
          id,
          box: box,
          inner: _children(
            block.children,
            placed,
            level,
            range.level,
            level.first,
            to,
            ChildLayout.afterMarker,
          ),
        );
      case QuoteBlock() || CalloutBlock():
        final level = _levels[node];
        if (level == null) return SourceBlock(id);
        return SourceBlock(
          id,
          inner: _children(
            block.children,
            placed,
            level,
            range.level,
            level.first,
            to,
          ),
        );
      case DisclosureBlock():
        return SourceBlock(
          id,
          inner: _children(
            block.children,
            placed,
            range.level,
            range.level,
            from,
            to,
          ),
        );
      case _:
        return SourceBlock(id);
    }
  }

  static final _boxLine = RegExp(r'^[ \t]*\[([ xX])\][ \t]*$');
  static final _strippedBox = RegExp(r'^[ \t]*\[([ xX])\][ \t]');

  TaskBox? _boxOf(
    md.Node item,
    _Range range,
    SourceLevel content, {
    required bool checked,
  }) {
    TaskBox? at(int offset, {required bool isPlain}) {
      final text = source.text;
      if (offset < 1 || offset + 1 >= text.length) return null;
      final matches = text[offset - 1] == '[' && text[offset + 1] == ']';
      return matches && (text[offset] != ' ') == checked
          ? (offset: offset, isPlain: isPlain)
          : null;
    }

    final level = range.level;
    final first = level.first + range.from;
    if (_boxes[item] case (:final offset, isPlain: _)) {
      return at(level.endOf(first) + offset, isPlain: true);
    }
    // A box on a line of its own, without a space after it, starts the first
    // paragraph, which goes on after it.
    if (content._nodes.firstOrNull case final node?
        when node.tag == 'p' && _ranges[node]!.from < content._lines.length) {
      final paragraph = _ranges[node]!;
      final line = content._lines[paragraph.from].content;
      if (_boxLine.firstMatch(line) case final match?) {
        _ranges[node] = (
          level: content,
          from: paragraph.from + 1,
          to: paragraph.to,
        );
        final offset = line.indexOf('[', match.start) + 1 - line.length;
        return at(
          content.endOf(content.first + paragraph.from) + offset,
          isPlain: false,
        );
      }
    }
    // After a marker alone on its line, the parser takes the box off every
    // line, and the last one counts.
    for (var i = content._lines.length - 1; i >= 0; i--) {
      final line = content.first + i;
      final before = level._lines[line - level.first].content;
      final match = _strippedBox.firstMatch(before);
      if (match != null &&
          content._lines[i].content.length <= before.length - match.end) {
        final offset = before.indexOf('[') + 1 - before.length;
        return at(level.endOf(line) + offset, isPlain: false);
      }
    }
    return null;
  }
}

/// The marker that starts a list item.
@internal
final class ItemMarker {
  ItemMarker._(this.lead, this.token, this.gap);

  /// The marker at the start of [line], or null when there is none.
  static ItemMarker? of(String line) {
    final match = _pattern.firstMatch(line);
    if (match == null) return null;
    final after = line.substring(match.end);
    if (after.isNotEmpty && after[0] != ' ' && after[0] != '\t') return null;
    var gap = 0;
    while (gap < after.length && (after[gap] == ' ' || after[gap] == '\t')) {
      gap++;
    }
    // Code in an item is indented by more, and a marker can stand alone.
    final isPlain = gap > 0 && gap <= 4 && gap < after.length;
    return ItemMarker._(
      match[1]!,
      match[2]!,
      isPlain ? after.substring(0, gap) : ' ',
    ).._hasGap = after.isNotEmpty;
  }

  static final _pattern = RegExp(r'^( {0,3})(\d{1,9}[.)]|[-*+])');

  /// The spaces before the marker.
  final String lead;

  /// The marker, such as `-` or `12.`.
  final String token;

  /// The space after the marker.
  final String gap;

  bool _hasGap = false;

  /// Where the content starts, after one space.
  int get end => lead.length + token.length + (_hasGap ? 1 : 0);

  /// What tells the lists apart: `-`, `*`, `+`, `.` or `)`.
  String get kind => token[token.length - 1];

  /// The number of an ordered item.
  int? get number => int.tryParse(token.substring(0, token.length - 1));

  /// The start of the first line of an item.
  String get text => '$lead$token$gap';

  /// The start of the lines after it.
  String get indent => text.replaceAll(RegExp(r'[^\t]'), ' ');

  /// This marker with another [token].
  ItemMarker withToken(String token) => ItemMarker._(lead, token, gap);
}

/// How many lines [parser] has read.
int _positionOf(md.BlockParser parser) {
  // `peek` is the only way to tell, and is null past the end.
  var low = 0;
  var high = parser.lines.length;
  while (low < high) {
    final middle = (low + high) >> 1;
    if (parser.peek(middle) == null) {
      high = middle;
    } else {
      low = middle + 1;
    }
  }
  return parser.lines.length - low;
}

final class _RecordingDocument extends md.Document {
  _RecordingDocument(md.Document document, this.recorder, this.level)
    : super(
        blockSyntaxes: recorder._syntaxes ??= _recorded(
          document.blockSyntaxes,
          recorder,
        ),
        inlineSyntaxes: document.inlineSyntaxes,
        // The syntaxes above include those of the extension set, and the
        // parser's own.
        extensionSet: md.ExtensionSet.none,
        withDefaultBlockSyntaxes: false,
        encodeHtml: document.encodeHtml,
      );

  final MarkdownRecorder recorder;
  final SourceLevel level;

  // The parser reads this once for each parser it creates, which is the only
  // sign of one for an empty list item.
  @override
  Iterable<md.BlockSyntax> get blockSyntaxes {
    if (recorder._frames.isNotEmpty) recorder._create();
    return super.blockSyntaxes;
  }

  @override
  List<md.Node> parseLineList(List<md.Line> lines) {
    level
      .._lines = lines
      .._wasRead = true;
    recorder._frames.add(_RootFrame(level));
    try {
      return super.parseLineList(lines);
    } finally {
      recorder._frames.removeLast();
    }
  }
}

final class _RootFrame extends _Frame {
  _RootFrame(super.level);

  @override
  List<SourceLevel> get parts => [level!];
}

/// The [syntaxes] and the parser's own, in its order, each recorded.
List<md.BlockSyntax> _recorded(
  Iterable<md.BlockSyntax> syntaxes,
  MarkdownRecorder recorder,
) => [
  _Watcher(recorder),
  for (final syntax in [
    ...syntaxes,
    const md.EmptyBlockSyntax(),
    const md.HtmlBlockSyntax(),
    const md.SetextHeaderSyntax(),
    const md.HeaderSyntax(),
    const md.CodeBlockSyntax(),
    const md.BlockquoteSyntax(),
    const md.HorizontalRuleSyntax(),
    const md.UnorderedListSyntax(),
    const md.OrderedListSyntax(),
    const md.LinkReferenceDefinitionSyntax(),
    const md.ParagraphSyntax(),
  ])
    switch (syntax) {
      // The parser checks for these types.
      md.ParagraphSyntax() => _Paragraph(recorder),
      md.SetextHeaderSyntax() => _SetextHeader(recorder),
      md.CodeBlockSyntax() => _IndentedCode(recorder),
      md.EmptyBlockSyntax() || md.LinkReferenceDefinitionSyntax() => syntax,
      _ => _Recorded(recorder, syntax),
    },
];

/// Sees every parser before it reads a line, and reads nothing itself.
final class _Watcher extends md.BlockSyntax {
  const _Watcher(this.recorder);

  final MarkdownRecorder recorder;

  @override
  RegExp get pattern => _never;

  static final _never = RegExp('(?!)');

  @override
  bool canParse(md.BlockParser parser) {
    recorder._levelOf(parser);
    return false;
  }

  @override
  md.Node? parse(md.BlockParser parser) => null;
}

final class _Recorded extends md.BlockSyntax {
  const _Recorded(this.recorder, this.syntax);

  final MarkdownRecorder recorder;
  final md.BlockSyntax syntax;

  @override
  RegExp get pattern => syntax.pattern;

  @override
  bool canParse(md.BlockParser parser) => syntax.canParse(parser);

  @override
  bool canEndBlock(md.BlockParser parser) => syntax.canEndBlock(parser);

  @override
  md.Node? parse(md.BlockParser parser) =>
      recorder._record(parser, syntax.parse);
}

final class _Paragraph extends md.ParagraphSyntax {
  const _Paragraph(this.recorder);

  final MarkdownRecorder recorder;

  @override
  md.Node? parse(md.BlockParser parser) =>
      recorder._record(parser, super.parse);
}

final class _SetextHeader extends md.SetextHeaderSyntax {
  const _SetextHeader(this.recorder);

  final MarkdownRecorder recorder;

  @override
  md.Node? parse(md.BlockParser parser) =>
      recorder._record(parser, super.parse, isUnderline: true);
}

final class _IndentedCode extends md.CodeBlockSyntax {
  const _IndentedCode(this.recorder);

  final MarkdownRecorder recorder;

  @override
  md.Node parse(md.BlockParser parser) => recorder._record(parser, super.parse);
}
