import 'package:collection/collection.dart';
import 'package:kiso/kiso.dart';
import 'package:meta/meta.dart';
import 'package:tagflow/src/adapters/markdown.dart';
import 'package:tagflow/src/adapters/markdown_source.dart';
import 'package:tagflow/src/adapters/markdown_writer.dart';
import 'package:tagflow/src/model/blocks.dart';
import 'package:tagflow/src/model/document.dart';
import 'package:tagflow/src/model/span.dart';
import 'package:tagflow/src/patch/patch.dart';

/// How many times one edit is tried with more and more of the text
/// rewritten, before all of it is.
const _maxAttempts = 6;

const _writer = MarkdownWriter();

/// The Markdown of a document, with the source of each block.
@internal
final class MarkdownBody {
  MarkdownBody._(
    this.text,
    this.children,
    this.footnotes, {
    required this.isCutOff,
  });

  /// Reads [text] with [adapter], as if [usedBlocks] of the policy's budget
  /// were gone.
  static ({MarkdownBody body, List<Block> blocks}) parse(
    MarkdownAdapter adapter,
    String text, {
    int usedBlocks = 0,
  }) {
    final recorder = MarkdownRecorder(text);
    final blocks = parseMarkdownBlocks(
      adapter,
      text,
      usedBlocks: usedBlocks,
      recorder: recorder,
    ).flattened.toList();
    final (:children, :footnotes) = recorder.layout(blocks);
    return (
      body: MarkdownBody._(
        text,
        children,
        footnotes,
        isCutOff: recorder.isCutOff,
      ),
      blocks: blocks,
    );
  }

  /// The Markdown.
  final String text;

  /// The source of the top-level blocks other than [footnotes].
  final SourceChildren children;

  /// The source of the list of footnotes at the end of the document.
  final SourceBlock? footnotes;

  /// Whether the policy's `maxBlocks` left out some of the text.
  final bool isCutOff;

  /// The source of every block that has one, by its id.
  late final Map<String, ({SourceUnit unit, SourceBlock block})> _index = () {
    final index = <String, ({SourceUnit unit, SourceBlock block})>{};
    void visit(SourceChildren? children) {
      for (final unit in children?.units ?? const <SourceUnit>[]) {
        for (final block in unit.blocks) {
          index[block.id] = (unit: unit, block: block);
          visit(block.inner);
        }
      }
    }

    visit(children);
    visit(footnotes?.inner);
    return index;
  }();

  /// This text when all that [ops] did from [before] to [after] is check and
  /// uncheck tasks, or null.
  ///
  /// The state in a plain box changes nothing else for the parser, so the
  /// source of every block stays where it is and nothing is read again.
  MarkdownBody? withTasks(
    TagflowDocument before,
    TagflowDocument after,
    List<BlockOp> ops,
  ) {
    final states = <int, String>{};
    for (final op in ops) {
      if (op is! ReplaceOp<Block>) return null;
      final old = before.find(op.id);
      final next = after.find(op.id);
      if (old is! ListItem || next is! ListItem) return null;
      if (next.withChecked(old.checked) != old) return null;
      if (old.checked == next.checked) continue;
      final box = _index[op.id]?.block.box;
      if (box == null || !box.isPlain || next.checked == null) return null;
      states[box.offset] = _state(next.checked!);
    }
    return MarkdownBody._(
      _spliced(text, 0, text.length, [
        for (final MapEntry(key: offset, value: state) in states.entries)
          _Splice(offset, offset + 1, state),
      ]),
      children,
      footnotes,
      isCutOff: isCutOff,
    );
  }
}

extension on ListItem {
  ListItem withChecked(bool? checked) =>
      ListItem(id: id, children: children, checked: checked);
}

String _state(bool checked) => checked ? 'x' : ' ';

/// The text between two offsets, and what to put in its place.
final class _Splice {
  const _Splice(this.start, this.end, this.text);

  final int start;
  final int end;
  final String text;
}

/// [text] from [start] to [end], with [splices], which do not overlap.
String _spliced(String text, int start, int end, List<_Splice> splices) {
  if (splices.isEmpty) return text.substring(start, end);
  final buffer = StringBuffer();
  var at = start;
  for (final splice in _inOrder(splices)) {
    buffer
      ..write(text.substring(at, splice.start))
      ..write(splice.text);
    at = splice.end;
  }
  buffer.write(text.substring(at, end));
  return '$buffer';
}

/// Whether [splices] can all be made. Blocks that share an HTML block can
/// have the same lines.
bool _areApart(List<_Splice> splices) {
  final sorted = _inOrder(splices);
  for (var i = 1; i < sorted.length; i++) {
    if (sorted[i].start < sorted[i - 1].end) return false;
  }
  return true;
}

List<_Splice> _inOrder(List<_Splice> splices) => splices.sorted(
  (a, b) => a.start != b.start ? a.start - b.start : a.end - b.end,
);

/// How much of a top-level block an edit may keep.
enum _Effort {
  /// Everything but the smallest block that changed.
  smallest,

  /// Its children that did not change, such as the other items of a list.
  child,

  /// Nothing.
  whole,
}

/// Blocks that are written together: those of one [SourceUnit], or new ones.
final class _Piece {
  _Piece(this.blocks, {this.unit, this.isPart = false});

  final List<Block> blocks;

  /// The source of the blocks, among the children being written.
  final SourceUnit? unit;

  /// Whether some blocks of [unit] are missing.
  final bool isPart;

  /// The changes to the source, or null when [lines] replace it.
  List<_Splice>? edits;

  /// The new source, at the level of the children being written.
  List<String> lines = const [];

  /// The marker of a list item that [lines] are the content of.
  ItemMarker? marker;

  /// Whether a blank line belongs on both sides.
  bool isApart = false;

  String get id => blocks.first.id;

  bool get isEmpty => edits == null && lines.isEmpty && marker == null;
}

/// Some lines of the new text: of the source, or new ones.
final class _Chunk {
  _Chunk.source(this.from, this.to, {this.edits = const [], this.piece})
    : lines = null,
      isBlank = false;

  _Chunk.blankSource(this.from, this.to)
    : lines = null,
      edits = const [],
      piece = null,
      isBlank = true;

  _Chunk.lines(List<String> this.lines, {this.piece})
    : from = 0,
      to = 0,
      edits = const [],
      isBlank = false;

  _Chunk.blank()
    : lines = const [''],
      from = 0,
      to = 0,
      edits = const [],
      piece = null,
      isBlank = true;

  /// The lines of the source, when [lines] is null.
  final int from;
  final int to;
  final List<_Splice> edits;
  final List<String>? lines;
  final bool isBlank;

  /// What the lines are the source of.
  final _Piece? piece;
}

/// A new text, with the lines of its pieces.
typedef _Draft = ({
  String text,
  List<({_Piece piece, int from, int to})> placed,
});

/// Rewrites the source of what changed between two documents.
@internal
final class MarkdownRewriter {
  /// Creates a rewriter for [body], the source of [before] after the front
  /// matter in [head].
  MarkdownRewriter({
    required this.adapter,
    required this.head,
    required this.body,
    required this.before,
    required this.after,
  });

  /// Reads the text.
  final MarkdownAdapter adapter;

  /// What stands before the text of the document.
  final String head;

  /// The source of [before].
  final MarkdownBody body;

  /// The document that [body] holds.
  final TagflowDocument before;

  /// The document to write.
  final TagflowDocument after;

  /// How much to rewrite of each top-level piece, by its id.
  final _efforts = <String, _Effort>{};

  /// The footnotes that keep their place, by their source.
  final _notes = Map<SourceUnit, _Piece>.identity();

  SourceChildren get _root => body.children;
  SourceText get _source => _root.level.source;
  String get _text => body.text;

  late final String _lineBreak =
      _source.length > 0 && _source.breakAfter(0).isNotEmpty
      ? _source.lineBreak
      : SourceText(head).lineBreak;

  late final bool _hasDefinitions = _text.contains(']:');

  /// The new text, which reads as [after].
  MarkdownBody rewrite() {
    for (var i = 0; i < _maxAttempts; i++) {
      final draft = _write();
      final (:body, :failed) = _read(draft);
      if (failed.isEmpty) return body;
      if (!_widen(draft, failed)) break;
    }
    return _read(_writeAll()).body;
  }

  /// Rewrites more around the pieces that [failed]. Returns whether there was
  /// more to rewrite.
  bool _widen(_Draft draft, Set<_Piece> failed) {
    var isWider = false;
    void widen(_Piece piece, _Effort effort) {
      if (_effortOf(piece).index >= effort.index) return;
      _efforts[piece.id] = effort;
      isWider = true;
    }

    for (final (index, (:piece, from: _, to: _)) in draft.placed.indexed) {
      if (!failed.contains(piece)) continue;
      final hasEdits = piece.edits?.isNotEmpty ?? false;
      switch (_effortOf(piece)) {
        case _Effort.smallest when hasEdits:
          widen(piece, _Effort.child);
        case _Effort.smallest || _Effort.child:
          widen(piece, _Effort.whole);
        case _Effort.whole:
          for (final near in [index - 1, index + 1]) {
            if (near < 0 || near >= draft.placed.length) continue;
            widen(draft.placed[near].piece, _Effort.whole);
          }
      }
    }
    return isWider;
  }

  _Effort _effortOf(_Piece piece) => _efforts[piece.id] ?? _Effort.smallest;

  // --- Writing ---

  _Draft _write() {
    _notes.clear();
    var blocks = after.blocks;
    if (body.footnotes case final notes? when _keepNotes(notes)) {
      blocks = [
        for (final block in blocks)
          if (block.id != notes.id) block,
      ];
    }
    final pieces = _piecesOf(_root, blocks);
    for (final piece in pieces) {
      final effort = _effortOf(piece);
      _fill(piece, _root, switch (effort) {
        _Effort.smallest => adapter.policy.maxDepth,
        _Effort.child => 1,
        _Effort.whole => -1,
      });
      if (effort == _Effort.whole) piece.isApart = true;
    }
    return _draftOf(_assemble(_root, _settled(pieces)));
  }

  /// The whole text in the form of [MarkdownWriter].
  _Draft _writeAll() {
    _notes.clear();
    final pieces = _piecesOf(_root, after.blocks);
    for (final piece in pieces) {
      piece.lines = _linesOf(piece.blocks);
    }
    final chunks = <_Chunk>[];
    String? kind;
    for (final piece in _settled(pieces)) {
      kind = _setKind(piece, _kindOf(piece), previous: kind);
      if (chunks.isNotEmpty) chunks.add(_Chunk.blank());
      chunks.add(_Chunk.lines(piece.lines, piece: piece));
    }
    return _draftOf(chunks);
  }

  _Draft _draftOf(List<_Chunk> chunks) {
    final (:text, :placed) = _join(chunks, _root, isText: true);
    // Dashes that moved to the top must not start front matter.
    if (readFrontMatter('$head$text').end == head.length) {
      return (text: text, placed: placed);
    }
    return (
      text: '$_lineBreak$text',
      placed: [
        for (final (:piece, :from, :to) in placed)
          (piece: piece, from: from + 1, to: to + 1),
      ],
    );
  }

  /// Whether the footnotes can stay where they are in the text, with edits.
  bool _keepNotes(SourceBlock notes) {
    if (_efforts[notes.id] == _Effort.whole) return false;
    final old = before.find(notes.id);
    final next = after.blocks.firstWhereOrNull((block) => block.id == notes.id);
    final units = notes.inner?.units;
    if (old is! ListBlock || next is! ListBlock || units == null) return false;
    if (old.items.length != next.items.length) return false;
    final items = {for (final item in next.items) item.id: item};
    final kept = <SourceUnit, _Piece>{};
    for (final unit in units) {
      final source = unit.blocks.single;
      final item = items[source.id];
      final edits = <_Splice>[];
      if (item == null ||
          !_change(source, before.find(source.id)!, item, edits, 2)) {
        return false;
      }
      kept[unit] = _Piece([item], unit: unit)..edits = edits;
    }
    if (kept.length != items.length) return false;
    _notes.addAll(kept);
    return true;
  }

  /// [blocks] in the pieces that are written together.
  List<_Piece> _piecesOf(SourceChildren children, List<Block> blocks) {
    final units = <String, SourceUnit>{
      for (final unit in children.units)
        for (final block in unit.blocks) block.id: unit,
    };
    final used = Set<SourceUnit>.identity();
    final pieces = <_Piece>[];
    var i = 0;
    while (i < blocks.length) {
      final start = i;
      final unit = units[blocks[i].id];
      if (unit != null) {
        final ids = unit.blocks.map((block) => block.id);
        i++;
        while (i < blocks.length && identical(units[blocks[i].id], unit)) {
          i++;
        }
        final piece = blocks.sublist(start, i);
        pieces.add(
          used.add(unit)
              ? _Piece(
                  piece,
                  unit: unit,
                  isPart: !const IterableEquality<String>().equals(
                    ids,
                    piece.map((block) => block.id),
                  ),
                )
              : _Piece(piece),
        );
        continue;
      }
      // The parts of a paragraph that is split around its images.
      final end = _endOfPart(blocks, i++);
      while (i < end && !units.containsKey(blocks[i].id)) {
        i++;
      }
      pieces.add(_Piece(blocks.sublist(start, i)));
    }
    return pieces;
  }

  /// Decides on the source of [piece], one of [children]: edits of what it
  /// has, going [depth] containers deep, or new lines.
  void _fill(_Piece piece, SourceChildren children, int depth) {
    final unit = piece.unit;
    if (unit != null && !piece.isPart && depth >= 0) {
      final edits = <_Splice>[];
      final isEdited = unit.blocks.indexed.every((entry) {
        final (index, source) = entry;
        final old = before.find(source.id)!;
        return _change(source, old, piece.blocks[index], edits, depth);
      });
      if (isEdited && _areApart(edits)) {
        piece.edits = edits;
        return;
      }
    }
    if (unit == null) piece.isApart = true;
    final moved = unit == null && depth >= 0 ? _sourceOf(piece) : null;
    if (piece.blocks case [final ListItem item]
        when children.layout == ChildLayout.items) {
      piece
        ..marker = unit == null ? null : _markerOf(unit)
        ..lines = moved == null ? _itemLines(item) : _withoutMarker(moved);
      return;
    }
    piece.lines = moved ?? _linesOf(piece.blocks, escape: depth < 0);
    if (unit == null || piece.isEmpty) return;
    final first = before.find(piece.id);
    if (piece.blocks.first.runtimeType != first.runtimeType) {
      // The lines next to it may not end the new kind of block.
      piece.isApart = true;
    }
    // A list keeps its marker, unless it became another kind of list.
    if (_kindOf(piece) case final kind?) {
      final own = _markerOf(unit)?.kind ?? kind;
      if (_isNumbered(own) == _isNumbered(kind)) _relabel(piece, own);
    }
  }

  /// [pieces] that have any source. Blocks that shared some HTML, and are
  /// written anew, get a piece each.
  List<_Piece> _settled(List<_Piece> pieces) {
    final settled = <_Piece>[];
    for (final piece in pieces) {
      final blocks = piece.blocks;
      var end = _endOfPart(blocks, 0);
      if (piece.edits != null || end == blocks.length) {
        if (!piece.isEmpty) settled.add(piece);
        continue;
      }
      var unit = piece.unit;
      for (var start = 0; start < blocks.length; start = end) {
        end = _endOfPart(blocks, start);
        final part = _Piece(
          blocks.sublist(start, end),
          unit: unit,
          isPart: true,
        );
        part
          ..lines = _linesOf(part.blocks)
          ..isApart = piece.isApart || start > 0;
        if (part.isEmpty) continue;
        settled.add(part);
        unit = null;
      }
    }
    return settled;
  }

  /// Where the paragraph at [start] ends, which can be split around its
  /// images, or the other block that is there.
  static int _endOfPart(List<Block> blocks, int start) {
    final first = blocks[start];
    if (first is ContainerBlock) return start + 1;
    var end = start + 1;
    // The numbers skip an image that the policy rejected.
    while (end < blocks.length &&
        blocks[end] is! ContainerBlock &&
        blocks[end].id.startsWith('${first.id}.') &&
        !blocks[end].id.contains('.', first.id.length + 1)) {
      end++;
    }
    return end;
  }

  /// [blocks] with the ids that make [MarkdownWriter] write them as one
  /// paragraph, if they were one.
  static List<Block> _asParts(List<Block> blocks) => [
    for (final (index, block) in blocks.indexed)
      if (index == 0) block else _withId(block, '${blocks.first.id}.$index'),
  ];

  static Block _withId(Block block, String id) => switch (block) {
    ParagraphBlock(:final spans) => ParagraphBlock(id: id, spans: spans),
    HeadingBlock(:final level, :final spans) => HeadingBlock(
      id: id,
      level: level,
      spans: spans,
    ),
    MathBlock(:final tex) => MathBlock(id: id, tex: tex),
    ImageBlock() => ImageBlock(
      id: id,
      url: block.url,
      alt: block.alt,
      link: block.link,
      width: block.width,
      height: block.height,
    ),
    _ => block,
  };

  /// The source of a block that moved here unchanged, or null.
  List<String>? _sourceOf(_Piece piece) {
    final block = piece.blocks.singleOrNull;
    final source = body._index[block?.id]?.unit;
    if (block == null || source == null || source.blocks.length > 1) {
      return null;
    }
    if (before.find(block.id) != block) return null;
    // A footnote has a marker of its own.
    if (body.footnotes?.inner?.units.contains(source) ?? false) return null;
    return [
      for (var line = source.from; line < source.to; line++)
        _lineAt(source.level, line),
    ];
  }

  String _lineAt(SourceLevel level, int line) =>
      _text.substring(level.startOf(line), level.endOf(line));

  ItemMarker? _markerOf(SourceUnit unit) =>
      ItemMarker.of(_lineAt(unit.level, unit.from));

  /// The content of the item in [lines].
  List<String> _withoutMarker(List<String> lines) {
    final marker = ItemMarker.of(lines.first);
    if (marker == null) return lines;
    final indent = marker.indent;
    return [
      if (lines.first.length <= marker.text.length)
        ''
      else
        lines.first.substring(marker.text.length),
      for (final line in lines.skip(1))
        if (line.startsWith(indent))
          line.substring(indent.length)
        else if (isBlankLine(line))
          line
        else
          line.trimLeft(),
    ];
  }

  /// The content of [item], with its box.
  List<String> _itemLines(ListItem item) {
    final lines = _linesOf([
      ListBlock(id: item.id, items: [item]),
    ]);
    return [
      if (lines.first.length < 2) '' else lines.first.substring(2),
      for (final line in lines.skip(1))
        if (line.startsWith('  ') && !isBlankLine(line))
          line.substring(2)
        else
          line,
    ];
  }

  // Stands for a bracket until the text around it is written.
  static const _bracket = '\uE000';

  /// [blocks] as [MarkdownWriter] writes them.
  ///
  /// With [escape], a `[` in text is escaped wherever a definition in the
  /// file could make a link of it.
  List<String> _linesOf(List<Block> blocks, {bool escape = false}) {
    final parts = _endOfPart(blocks, 0) == blocks.length
        ? _asParts(blocks)
        : blocks;
    var text = _writer.writeBlocks(parts);
    if (escape &&
        _hasDefinitions &&
        text.contains('[') &&
        !text.contains(_bracket)) {
      text = _writer
          .writeBlocks([for (final block in parts) _marked(block)])
          // An escaped bracket can open math.
          .replaceAll(_bracket, _text.contains(r'\]') ? '&#91;' : r'\[');
    }
    return text.isEmpty
        ? const []
        : text.substring(0, text.length - 1).split('\n');
  }

  static Block _marked(Block block) {
    List<Span> spans(List<Span> spans) => [
      for (final span in spans)
        if (span.has(Mark.code) || span.has(Mark.math))
          span
        else
          Span(
            span.text.replaceAll('[', _bracket),
            marks: span.marks,
            link: span.link,
          ),
    ];
    return switch (block) {
      ParagraphBlock() => ParagraphBlock(
        id: block.id,
        spans: spans(block.spans),
      ),
      HeadingBlock(:final level) => HeadingBlock(
        id: block.id,
        level: level,
        spans: spans(block.spans),
      ),
      TableBlock() => TableBlock(
        id: block.id,
        columns: block.columns,
        headerRows: block.headerRows,
        rows: [
          for (final row in block.rows)
            [
              for (final cell in row)
                TableCell(children: [...cell.children.map(_marked)]),
            ],
        ],
      ),
      ContainerBlock() => block.withChildren([...block.children.map(_marked)]),
      CodeBlock() || MathBlock() || ImageBlock() || DividerBlock() => block,
    };
  }

  /// Adds the edits of [source] that turn [old] into [next], going [depth]
  /// containers deep. Returns false when all of it must be written anew.
  bool _change(
    SourceBlock source,
    Block old,
    Block next,
    List<_Splice> edits,
    int depth,
  ) {
    if (old == next) return true;
    final children = source.inner;
    switch ((old, next)) {
      case (final ListItem old, final ListItem next):
        if (old.checked != next.checked &&
            !_check(source, next.checked, edits)) {
          return false;
        }
      case (final ListBlock old, final ListBlock next):
        if (old.ordered != next.ordered || old.start != next.start) {
          return false;
        }
      case (QuoteBlock(), QuoteBlock()):
        break;
      case (final CalloutBlock old, final CalloutBlock next):
        if (old.tone != next.tone) return false;
      case (final DisclosureBlock old, final DisclosureBlock next):
        if (old.initiallyExpanded != next.initiallyExpanded ||
            !const ListEquality<Span>().equals(old.summary, next.summary)) {
          return false;
        }
      case (final CodeBlock old, final CodeBlock next):
        return old.language == next.language &&
            _changeCode(source, next, edits);
      case _:
        return false;
    }
    if (const ListEquality<Block>().equals(old.children, next.children)) {
      return true;
    }
    return children != null &&
        depth > 0 &&
        _changeChildren(children, next, edits, depth - 1);
  }

  /// Sets the box of the task [source] to [checked], or adds or removes it.
  bool _check(SourceBlock source, bool? checked, List<_Splice> edits) {
    final box = source.box;
    if (box != null) {
      final start = box.offset;
      if (checked != null) {
        edits.add(_Splice(start, start + 1, _state(checked)));
        return true;
      }
      if (!box.isPlain) return false;
      edits.add(_Splice(start - 1, start + 3, ''));
      return true;
    }
    final (:unit, block: _) = body._index[source.id]!;
    final children = source.inner;
    // The content must start next to the marker.
    if (checked == null || children == null || children.units.isEmpty) {
      return false;
    }
    final first = children.units.first;
    if (first.from != unit.from) return false;
    edits.add(_Splice(first.start, first.start, '[${_state(checked)}] '));
    return true;
  }

  static final _fence = RegExp('^( {0,3})(`{3,}|~{3,})');

  /// Puts the text of [next] between the fences around it.
  bool _changeCode(SourceBlock source, CodeBlock next, List<_Splice> edits) {
    final (:unit, block: _) = body._index[source.id]!;
    final level = unit.level;
    if (unit.blocks.length > 1 || unit.to < unit.from + 2) return false;
    final fence = _fence.firstMatch(_lineAt(level, unit.from));
    if (fence == null) return false;
    final closing = RegExp('^ {0,3}${fence[2]}${fence[2]![0]}*[ \\t]*\$');
    if (!closing.hasMatch(_lineAt(level, unit.to - 1))) return false;
    final lines = next.text.isEmpty ? const <String>[] : next.text.split('\n');
    if (lines.any(closing.hasMatch)) return false;
    edits.add(
      _Splice(
        level.endOf(unit.from),
        level.endOf(unit.to - 2),
        [
          for (final line in lines)
            '$_lineBreak${level.wrap(line.isEmpty ? '' : '${fence[1]}$line')}',
        ].join(),
      ),
    );
    return true;
  }

  /// Adds the edits of [children] that give their container the children of
  /// [next].
  bool _changeChildren(
    SourceChildren children,
    Block next,
    List<_Splice> edits,
    int depth,
  ) {
    var pieces = _piecesOf(children, next.children);
    for (final piece in pieces) {
      _fill(piece, children, depth);
    }
    pieces = _settled(pieces);
    final units = children.units;
    final isSame =
        pieces.length == units.length &&
        pieces.indexed.every((entry) {
          final (index, piece) = entry;
          return identical(piece.unit, units[index]);
        });
    if (isSame) {
      if (next is ListBlock) _markItems(children, next, pieces);
      for (final piece in pieces) {
        final unit = piece.unit!;
        if (piece.edits case final changes?) {
          edits.addAll(changes);
          continue;
        }
        edits.add(
          _Splice(
            unit.start,
            unit.end,
            [
              piece.lines.first,
              ...piece.lines.skip(1).map(unit.level.wrap),
            ].join(_lineBreak),
          ),
        );
      }
      return true;
    }
    final last = children.to - 1;
    if (pieces.isEmpty ||
        units.isEmpty ||
        children.layout == ChildLayout.shared ||
        // An HTML tag follows on the same line.
        children.level.endOf(last) != _source.ends[last]) {
      return false;
    }
    // The first block shares its line with the marker.
    if (children.layout == ChildLayout.afterMarker &&
        !identical(pieces.first.unit, units.first)) {
      return false;
    }
    if (next is ListBlock) _markItems(children, next, pieces);
    final (:text, placed: _) = _join(_assemble(children, pieces), children);
    edits.add(
      _Splice(
        // The marker and box of an item stay.
        children.layout == ChildLayout.afterMarker
            ? units.first.start
            : children.outer.startOf(children.from),
        children.level.endOf(last),
        text,
      ),
    );
    return true;
  }

  /// Gives the items in [pieces] the markers of [list], whose source has
  /// [children].
  void _markItems(
    SourceChildren children,
    ListBlock list,
    List<_Piece> pieces,
  ) {
    final units = children.units;
    final sample = _markerOf(units.first);
    if (sample == null) return;
    // Some number every item alike and leave the counting to Markdown.
    final isUniform =
        units.length > 1 && _markerOf(units[1])?.number == sample.number;
    int? previous;
    for (final piece in pieces) {
      final own = piece.unit == null ? null : _markerOf(piece.unit!);
      var marker = own ?? sample;
      if (list.ordered) {
        final number = previous == null
            ? list.start
            : own?.number ?? (isUniform ? previous : previous + 1);
        if (number != marker.number && number >= 0 && number <= 999999999) {
          marker = marker.withToken('$number${marker.kind}');
        }
        previous = number;
      }
      if (piece.edits case final edits?) {
        if (own == null || own.token == marker.token) continue;
        final start = piece.unit!.start + own.lead.length;
        edits.add(_Splice(start, start + own.token.length, marker.token));
        continue;
      }
      final IndentPrefix(:wrap) = IndentPrefix(marker.indent);
      piece
        ..marker = marker
        ..lines = [
          if (piece.lines.firstOrNull case final first? when first.isNotEmpty)
            '${marker.text}$first'
          else
            marker.text.trimRight(),
          ...piece.lines.skip(1).map(wrap),
        ];
    }
  }

  /// What tells the list that [piece] is from another next to it, or null
  /// when it is no list. With [atEnd], that is the last block of an HTML
  /// block.
  String? _kindOf(_Piece piece, {bool atEnd = false}) {
    final blocks = piece.blocks;
    if ((atEnd ? blocks.last : blocks.first) is! ListBlock) return null;
    if (piece.edits == null) return ItemMarker.of(piece.lines.first)?.kind;
    final sources = piece.unit!.blocks;
    final list = atEnd ? sources.last : sources.first;
    final item = list.inner?.units.firstOrNull;
    return item == null ? null : _markerOf(item)?.kind;
  }

  static bool _isNumbered(String kind) => kind == '.' || kind == ')';

  /// Gives the list that [piece] is a marker other than the lists before and
  /// after it have. Returns its marker.
  String? _setKind(
    _Piece piece,
    String? kind, {
    String? previous,
    String? next,
  }) {
    if (kind == null || kind != previous && kind != next) return kind;
    final kinds = _isNumbered(kind) ? '.)' : '-*+';
    final others = kinds
        .split('')
        .where((other) => other != kind && other != previous);
    final other =
        others.firstWhereOrNull((other) => other != next) ??
        (kind == previous ? others.first : kind);
    _relabel(piece, other);
    return other;
  }

  void _relabel(_Piece piece, String kind) {
    final edits = piece.edits;
    if (edits == null) {
      piece.lines = [
        for (final line in piece.lines)
          switch (ItemMarker.of(line)) {
            // Only the items of the list itself are not indented.
            final marker? when marker.lead.isEmpty =>
              // With another marker it would be a divider.
              kind == '*' && line == '- ***'
                  ? '* ---'
                  : line.replaceRange(
                      marker.token.length - 1,
                      marker.token.length,
                      kind,
                    ),
            _ => line,
          },
      ];
      return;
    }
    final items = piece.unit!.blocks.first.inner?.units;
    if (edits.isNotEmpty || items == null) {
      piece
        ..edits = null
        ..lines = _linesOf(piece.blocks);
      if (piece.lines.isNotEmpty) _relabel(piece, kind);
      return;
    }
    for (final item in items) {
      if (_markerOf(item) case final marker?) {
        final end = item.start + marker.lead.length + marker.token.length;
        edits.add(_Splice(end - 1, end, kind));
      }
    }
  }

  /// The lines of [children] with [pieces] in place of their units, and
  /// everything between them as it was.
  List<_Chunk> _assemble(SourceChildren children, List<_Piece> pieces) {
    final units = children.units;
    final level = children.level;
    final isList = children.layout == ChildLayout.items;
    final order = Map<SourceUnit, int>.identity();
    for (final (index, unit) in units.indexed) {
      order[unit] = index;
    }
    final staying = longestIncreasing([
      for (final piece in pieces) ?order[piece.unit],
    ]);
    // The other pieces follow the one before them that stays.
    final following = <int, List<_Piece>>{};
    final inPlace = <int, _Piece>{};
    final nexts = Map<_Piece, _Piece?>.identity();
    var last = -1;
    for (final (at, piece) in pieces.indexed) {
      nexts[piece] = pieces.elementAtOrNull(at + 1);
      final index = order[piece.unit];
      if (index != null && staying.contains(index)) {
        inPlace[last = index] = piece;
      } else {
        piece.isApart = true;
        (following[last] ??= []).add(piece);
      }
    }

    bool isBlank(int line) => isBlankLine(_lineAt(level, line));

    // A tight list has no blank lines between its items.
    final isLoose =
        !isList || units.skip(1).any((unit) => isBlank(unit.from - 1));

    final chunks = <_Chunk>[];
    // Whether something was left out since the last chunk, and whether that
    // one needs a blank line after it.
    var hasGap = false;
    var isApart = false;
    // The marker of the list just before, and its place in the source.
    String? kind;
    var place = -2;

    void separate({required bool isApartToo}) {
      if (!isLoose || chunks.isEmpty || chunks.last.isBlank) return;
      if (hasGap || isApart || isApartToo) chunks.add(_Chunk.blank());
    }

    void add(_Piece piece) {
      final next = nexts[piece];
      final index = order[piece.unit] ?? -2;
      if (!isList) {
        // Lists that stood next to each other are apart already.
        final wasNext =
            place == index - 1 && !piece.isApart && piece.edits != null;
        final own = _kindOf(piece);
        final nextKind = piece.edits == null && next?.edits != null
            ? _kindOf(next!)
            : null;
        kind = _setKind(
          piece,
          own,
          previous: wasNext ? null : kind,
          next: nextKind,
        );
        if (piece.blocks.length > 1) kind = _kindOf(piece, atEnd: true);
      }
      final isNested =
          children.layout == ChildLayout.afterMarker &&
          !hasGap &&
          piece.edits == null &&
          _canFollow(chunks.lastOrNull?.piece, piece);
      if (!isNested) separate(isApartToo: piece.isApart);
      chunks.add(
        piece.edits == null
            ? _Chunk.lines(piece.lines, piece: piece)
            : _Chunk.source(
                piece.unit!.from,
                piece.unit!.to,
                edits: piece.edits!,
                piece: piece,
              ),
      );
      hasGap = false;
      isApart = piece.isApart;
      place = piece.isApart || piece.edits == null ? -2 : index;
    }

    /// Adds the lines up to [end], which no unit holds.
    void addRest(int from, int end) {
      var line = from;
      while (line < end) {
        final start = line;
        final blank = isBlank(line);
        while (line < end && isBlank(line) == blank) {
          line++;
        }
        if (!blank) {
          separate(isApartToo: false);
          chunks.add(_Chunk.source(start, line));
          hasGap = false;
          isApart = false;
          kind = null;
        } else if (!hasGap || chunks.isNotEmpty && !chunks.last.isBlank) {
          chunks.add(_Chunk.blankSource(start, line));
          hasGap = false;
        } else if (chunks.isNotEmpty && line == children.to) {
          // What was left out was last, so the blank lines after it stay
          // rather than those before it.
          chunks.last = _Chunk.blankSource(start, line);
          hasGap = false;
        }
      }
    }

    final marks = [
      ...units,
      if (identical(children, _root)) ...?body.footnotes?.inner?.units,
    ]..sortBy<num>((unit) => unit.from);
    final firstStaying = inPlace.keys.minOrNull;
    var isPlaced = following[-1] == null;
    // Whatever stands before the first block of an item stays.
    var line = children.layout == ChildLayout.afterMarker
        ? units.first.from
        : children.from;
    for (final unit in marks) {
      addRest(line, unit.from);
      line = unit.to;
      final index = order[unit];
      // Without a unit that stays, new pieces take the place of the first.
      if (!isPlaced && (firstStaying == null || index == firstStaying)) {
        isPlaced = true;
        following[-1]?.forEach(add);
      }
      if (index == null) {
        final note = _notes[unit];
        if (note == null) {
          hasGap = true;
          continue;
        }
        separate(isApartToo: false);
        chunks.add(
          _Chunk.source(unit.from, unit.to, edits: note.edits!, piece: note),
        );
        hasGap = false;
        isApart = false;
        kind = null;
        continue;
      }
      final piece = inPlace[index];
      if (piece == null) {
        hasGap = true;
        continue;
      }
      add(piece);
      following[index]?.forEach(add);
    }
    addRest(line, children.to);
    if (hasGap && chunks.isNotEmpty && chunks.last.isBlank) {
      chunks.removeLast();
    }
    if (!isPlaced) {
      isApart = true;
      following[-1]?.forEach(add);
    }
    return chunks;
  }

  static final _interruptingList = RegExp(r'^(?:[-*+]|1[.)]) \S');

  /// Whether the list [next] can start on the line after [previous] in a
  /// list item.
  bool _canFollow(_Piece? previous, _Piece next) =>
      next.blocks.first is ListBlock &&
      _interruptingList.hasMatch(next.lines.first) &&
      switch (previous?.blocks.last) {
        ParagraphBlock() || HeadingBlock() || CodeBlock() => true,
        _ => false,
      };

  /// The text of [chunks], which replace the lines of [children]. Its first
  /// line has no markers of the containers around it.
  _Draft _join(
    List<_Chunk> chunks,
    SourceChildren children, {
    bool isText = false,
  }) {
    final SourceChildren(:level, :outer, :units, :layout) = children;
    final isAfterMarker = layout == ChildLayout.afterMarker;
    final buffer = StringBuffer();
    final placed = <({_Piece piece, int from, int to})>[];
    var line = 0;
    for (final (index, chunk) in chunks.indexed) {
      final isLast = index == chunks.length - 1;
      final lines = chunk.lines;
      final String content;
      String lineBreak;
      if (lines != null) {
        final first = isAfterMarker && index == 0
            ? lines.first
            : level.wrap(lines.first);
        final skipped =
            index == 0 && !isAfterMarker && first.startsWith(outer.prefix)
            ? outer.prefix.length
            : 0;
        content = [
          first.substring(skipped),
          ...lines.skip(1).map(level.wrap),
        ].join(_lineBreak);
        final isWhole =
            _source.length == 0 ||
            _source.breakAfter(_source.length - 1).isNotEmpty;
        lineBreak = isLast && isText && !isWhole ? '' : _lineBreak;
      } else {
        final start = isAfterMarker && index == 0
            ? units.first.start
            : outer.startOf(chunk.from);
        final prefix = index == 0
            ? ''
            : chunk.from == children.from
            // Its line had the marker of the container.
            ? outer.prefix
            : _text.substring(_source.starts[chunk.from], start);
        final end = level.endOf(chunk.to - 1);
        content = '$prefix${_spliced(_text, start, end, chunk.edits)}';
        lineBreak = _source.breakAfter(chunk.to - 1);
        if (lineBreak.isEmpty && !isLast) lineBreak = _lineBreak;
      }
      buffer.write(content);
      if (!isLast || isText) buffer.write(lineBreak);
      final from = line;
      line += _breaksIn(content) + 1;
      if (chunk.piece case final piece?) {
        placed.add((piece: piece, from: from, to: line));
      }
    }
    return (text: '$buffer', placed: placed);
  }

  static int _breaksIn(String text) {
    var count = 0;
    for (var i = 0; i < text.length; i++) {
      final char = text.codeUnitAt(i);
      if (char == 0x0A) count++;
      if (char == 0x0D &&
          (i + 1 == text.length || text.codeUnitAt(i + 1) != 0x0A)) {
        count++;
      }
    }
    return count;
  }

  // --- Reading back ---

  /// Reads [draft], and finds the pieces that do not read as they should.
  ({MarkdownBody body, Set<_Piece> failed}) _read(_Draft draft) {
    final (body: read, :blocks) = MarkdownBody.parse(
      adapter,
      draft.text,
      // Blocks past the limit of the policy must not come and go.
      usedBlocks: -8 * draft.text.length - 8,
    );
    final root = read.children.level;
    final parsed = read.children.units;
    final failed = Set<_Piece>.identity();
    final units = <SourceUnit>[];
    final notes = <({_Piece piece, int from, int to})>[];
    var unit = 0;
    var block = 0;
    _Piece? previous;

    // Blocks where there should not be any.
    void skipTo(int line, _Piece? next) {
      while (unit < parsed.length && parsed[unit].from < line) {
        block += parsed[unit].blocks.length;
        unit++;
        if (!body.isCutOff) failed.addAll([?previous, ?next]);
      }
    }

    for (final place in draft.placed) {
      final (:piece, :from, :to) = place;
      if (_notes.containsKey(piece.unit)) {
        notes.add(place);
        continue;
      }
      skipTo(from, piece);
      previous = piece;
      final firstUnit = unit;
      final firstBlock = block;
      while (unit < parsed.length && parsed[unit].from < to) {
        block += parsed[unit].blocks.length;
        unit++;
      }
      final found = parsed.sublist(firstUnit, unit);
      final match = found.isNotEmpty && found.last.to > to
          ? null
          : _match(piece.blocks, blocks.sublist(firstBlock, block), found);
      if (match != null && !match.isOpaque && match.units.isNotEmpty) {
        units.addAll(match.units);
        continue;
      }
      if (match == null && !(body.isCutOff && piece.edits != null)) {
        failed.add(piece);
      }
      units.add(
        SourceUnit(root, from, to, [
          for (final block in piece.blocks) SourceBlock(block.id),
        ]),
      );
    }
    skipTo(read.children.to, null);
    final footnotes = notes.isEmpty ? null : _readNotes(notes, read, blocks);
    if (notes.isNotEmpty && footnotes == null) {
      _efforts[body.footnotes!.id] = _Effort.whole;
      failed.add(notes.first.piece);
    }
    return (
      body: MarkdownBody._(
        draft.text,
        read.children.withUnits(units),
        footnotes,
        isCutOff: body.isCutOff,
      ),
      failed: failed,
    );
  }

  SourceBlock? _readNotes(
    List<({_Piece piece, int from, int to})> notes,
    MarkdownBody read,
    List<Block> blocks,
  ) {
    final list = blocks.lastOrNull;
    final root = read.children.level;
    final parsed = {
      if (read.footnotes?.inner case final inner? when list is ListBlock)
        for (final unit in inner.units) unit.from: unit,
    };
    final items = {
      if (list is ListBlock)
        for (final item in list.items) item.id: item,
    };
    final units = <SourceUnit>[];
    for (final (:piece, :from, :to) in notes) {
      final id = piece.id;
      final unit = parsed[from];
      if (unit == null) {
        // Nothing refers to it any more.
        units.add(SourceUnit(root, from, to, [SourceBlock(id)]));
        continue;
      }
      final source = unit.blocks.single;
      final match = _matchBlock(piece.blocks.single, items[source.id]!, source);
      if (match == null) return null;
      units.add(SourceUnit(root, unit.from, unit.to, [match]));
    }
    return SourceBlock(
      body.footnotes!.id,
      inner: SourceChildren(
        root,
        0,
        read.children.to,
        units,
        outer: root,
        layout: ChildLayout.footnotes,
      ),
    );
  }

  /// The source of [blocks], whose text reads as [parsed] with the source
  /// [units]. Null when that is something else.
  ///
  /// It is opaque when a block has text that does not read as anything, such
  /// as an image that the policy rejects.
  ({List<SourceUnit> units, bool isOpaque})? _match(
    List<Block> blocks,
    List<Block> parsed,
    List<SourceUnit> units,
  ) {
    final sources = [
      for (final unit in units)
        for (final block in unit.blocks) (unit: unit, block: block),
    ];
    if (sources.length != parsed.length) return null;
    final result = <SourceUnit>[];
    var isOpaque = false;
    SourceUnit? last;
    var at = 0;
    void put(SourceBlock block, int count) {
      final first = sources[at].unit;
      final end = sources[at + count - 1].unit;
      if (result.isNotEmpty && identical(first, last)) {
        final previous = result.last;
        result.last = SourceUnit(previous.level, previous.from, end.to, [
          ...previous.blocks,
          block,
        ]);
      } else {
        result.add(SourceUnit(first.level, first.from, end.to, [block]));
      }
      last = end;
      at += count;
    }

    for (final block in blocks) {
      if (at < sources.length) {
        final match = _matchBlock(block, parsed[at], sources[at].block);
        if (match != null) {
          put(match, 1);
          continue;
        }
      }
      // What the writer documents to change.
      final normal = _normal(block);
      if (normal.isEmpty) {
        if (_linesOf([block]).isNotEmpty) isOpaque = true;
        continue;
      }
      if (at + normal.length > parsed.length) return null;
      for (final (index, block) in normal.indexed) {
        if (!_same(block, parsed[at + index])) return null;
      }
      put(SourceBlock(block.id), normal.length);
    }
    return at == parsed.length ? (units: result, isOpaque: isOpaque) : null;
  }

  /// [block] after writing and reading it on its own.
  List<Block> _normal(Block block) => switch (block) {
    ListItem() => switch (_normal(ListBlock(id: 'list', items: [block]))) {
      [ListBlock(:final items)] => items,
      _ => const [],
    },
    _ => adapter.parse(_writer.writeBlocks([block])).blocks,
  };

  /// The source of [block], which reads as [parsed] with the source [source],
  /// or null when that is something else.
  SourceBlock? _matchBlock(Block block, Block parsed, SourceBlock source) {
    final children = source.inner;
    if (children == null) {
      return _same(block, parsed)
          ? SourceBlock(block.id, box: source.box)
          : null;
    }
    if (!_sameContainer(block, parsed)) return null;
    final match = _match(block.children, parsed.children, children.units);
    if (match == null) return null;
    return SourceBlock(
      block.id,
      box: source.box,
      inner: match.isOpaque ? null : children.withUnits(match.units),
    );
  }

  /// Whether two blocks have the same content, whatever their ids.
  bool _same(Block a, Block b) =>
      identical(a, b) ||
      switch ((a, b)) {
        (final ParagraphBlock a, final ParagraphBlock b) => _sameSpans(
          a.spans,
          b.spans,
        ),
        (final HeadingBlock a, final HeadingBlock b) =>
          a.level == b.level && _sameSpans(a.spans, b.spans),
        (final CodeBlock a, final CodeBlock b) =>
          a.text == b.text && a.language == b.language,
        (MathBlock(tex: final a), MathBlock(tex: final b)) => a == b,
        (final ImageBlock a, final ImageBlock b) =>
          a.url == b.url &&
              a.alt == b.alt &&
              a.link == b.link &&
              a.width == b.width &&
              a.height == b.height,
        (DividerBlock(), DividerBlock()) => true,
        (final TableBlock a, final TableBlock b) =>
          a.headerRows == b.headerRows &&
              const ListEquality<ColumnAlignment>().equals(
                a.columns,
                b.columns,
              ) &&
              a.rows.length == b.rows.length &&
              a.rows.indexed.every((entry) {
                final (index, row) = entry;
                return row.length == b.rows[index].length &&
                    row.indexed.every((entry) {
                      final (column, cell) = entry;
                      return _sameBlocks(
                        cell.children,
                        b.rows[index][column].children,
                      );
                    });
              }),
        (ContainerBlock(), ContainerBlock()) =>
          _sameContainer(a, b) && _sameBlocks(a.children, b.children),
        _ => false,
      };

  bool _sameBlocks(List<Block> a, List<Block> b) =>
      a.length == b.length &&
      a.indexed.every((entry) => _same(entry.$2, b[entry.$1]));

  /// Whether two containers are the same but for their children.
  bool _sameContainer(Block a, Block b) => switch ((a, b)) {
    (final ListBlock a, final ListBlock b) =>
      a.ordered == b.ordered && a.start == b.start,
    (ListItem(checked: final a), ListItem(checked: final b)) => a == b,
    (QuoteBlock(), QuoteBlock()) => true,
    // Markdown has no way to write a title.
    (CalloutBlock(tone: final a), CalloutBlock(tone: final b)) => a == b,
    (final DisclosureBlock a, final DisclosureBlock b) =>
      a.initiallyExpanded == b.initiallyExpanded &&
          _sameSpans(a.summary, b.summary),
    (final EmbedBlock a, final EmbedBlock b) =>
      a.type == b.type &&
          const DeepCollectionEquality().equals(a.attributes, b.attributes),
    _ => false,
  };

  static final _digits = RegExp(r'^\d+$');

  bool _sameSpans(List<Span> a, List<Span> b) =>
      a.length == b.length &&
      a.indexed.every((entry) {
        final (index, span) = entry;
        final other = b[index];
        return span == other ||
            // The number of a footnote depends on the text before it.
            body.footnotes != null &&
                span.has(Mark.superscript) &&
                _digits.hasMatch(span.text) &&
                _digits.hasMatch(other.text) &&
                span.link == other.link &&
                const SetEquality<Mark>().equals(span.marks, other.marks);
      });
}
