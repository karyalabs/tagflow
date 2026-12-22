import 'dart:async';

import 'package:collection/collection.dart';
import 'package:tagflow/src/adapters/inline_memory.dart';
import 'package:tagflow/src/adapters/markdown.dart';
import 'package:tagflow/src/adapters/open_markdown.dart';
import 'package:tagflow/src/model/blocks.dart';
import 'package:tagflow/src/model/document.dart';
import 'package:tagflow/src/patch/patch.dart';

/// How many places one update tries to split the tail at.
const _maxAttempts = 3;

/// Builds a [TagflowDocument] from Markdown that arrives in chunks, such as
/// an AI answer streamed token by token.
///
/// Append text with [add] (or [addStream]) and call [close] when the source
/// is done. [document] always holds the current document, and [updates]
/// publishes one [DocumentUpdate], with its [DocumentPatch], per
/// change. Each update advances the document's revision by one.
///
/// ## What shows while text arrives
///
/// Readers never see Markdown that is about to turn into formatting. Each
/// update shows the text so far as if it ended well:
///
/// - Bold, italic and struck through text and code show formatted from the
///   first character, without waiting for the closing delimiter.
/// - A code block shows once the line of its opening fence is complete, so
///   its language does not change, and then grows line by line and
///   character by character.
/// - A link shows its text once its target starts, and becomes a link when
///   the target is complete. An image shows when it is complete.
/// - A summary of `<details>` shows as it arrives, and the content below it
///   grows inside the disclosure.
/// - A footnote reference shows its number right away, and a reference link
///   its text. Definitions usually come last, so footnotes and link targets
///   appear on [close].
///
/// Text that could still become something else is held back, usually for a
/// token or two: a trailing run of `*`, `_`, `` ` `` or `~`; the marker of a
/// list item, task, quote, alert, heading, thematic break or setext
/// underline until its content follows; a first table row until the
/// delimiter row below it; an unfinished tag or character reference; a
/// bracket until it is clear whether it is a link; and math until its
/// closing delimiter (`$5` for a price still shows). When an opener turns
/// out to be plain text, it shows as such once its paragraph ends.
///
/// ## What stays put
///
/// Only the open end of the text is parsed again. A top-level block, and an
/// item of an open top-level list, is finished once the text after it
/// starts another one that cannot merge back into it. Finished blocks keep
/// their ids and instances, and only [close] can still change one, when a
/// definition or HTML further down reaches back to it. An open code block
/// grows without being parsed at all. The cost of an update depends on the
/// size of the open block, list item or code block, not on the size of the
/// document.
///
/// [close] parses the full text once, so the final document always equals
/// what [MarkdownAdapter.parse] makes of it.
final class MarkdownStream {
  /// Creates an empty stream that parses with [adapter].
  MarkdownStream({this.adapter = const MarkdownAdapter()});

  /// The adapter that parses the text.
  final MarkdownAdapter adapter;

  final StreamController<DocumentUpdate> _updates = StreamController.broadcast(
    sync: true,
  );

  final StringBuffer _text = StringBuffer();

  /// The start of a line break or character that a chunk ended in.
  String _split = '';

  /// The finished top-level blocks, how many blocks of Markdown they came
  /// from, and how many blocks they count for the policy.
  final List<Block> _finished = [];
  int _finishedGroups = 0;
  int _finishedCount = 0;

  /// The text after the finished blocks, or after the finished items of
  /// [_openList]. Empty while [_openCode] takes the text.
  String _tail = '';

  /// The last places in [_tail] where a block or an item was found not to
  /// end. More text does not change that.
  int _notBlockEnd = 0;
  int _notItemEnd = 0;

  /// The list the tail continues, with only its finished items.
  ListBlock? _openList;
  int _openListCount = 0;

  /// The code block the tail is in.
  _OpenCode? _openCode;

  final InlineMemory _memory = InlineMemory();

  /// The number of every footnote referenced so far.
  final Map<String, int> _footnotes = {};

  TagflowDocument _document = TagflowDocument.empty();
  bool _closed = false;
  bool _disposed = false;

  /// The current document.
  TagflowDocument get document => _document;

  /// All text added so far.
  String get text => '$_text';

  /// Whether [close] was called.
  bool get isClosed => _closed;

  /// One event per change of [document]. The stream is done after the final
  /// update from [close], or after [dispose].
  Stream<DocumentUpdate> get updates => _updates.stream;

  /// Appends [chunk] and updates [document].
  ///
  /// Throws a [StateError] after [close] or [dispose].
  void add(String chunk) {
    if (_closed || _disposed) {
      throw StateError('Cannot add Markdown to a closed stream.');
    }
    if (chunk.isEmpty) return;
    _text.write(chunk);
    // Once the policy's budget is used up, nothing more can show.
    if (_finishedCount + _openListCount >= adapter.policy.maxBlocks) return;
    final added = _wholeCharacters(chunk);
    if (added.isNotEmpty) _update(added);
  }

  /// Adds every chunk of [chunks], then calls [close] when [closeOnDone] is
  /// true.
  ///
  /// The returned future completes when [chunks] is done. When [chunks]
  /// reports an error, the stream still closes (if [closeOnDone]) with the
  /// text that arrived, and the future completes with that error.
  Future<void> addStream(
    Stream<String> chunks, {
    bool closeOnDone = true,
  }) async {
    try {
      await for (final chunk in chunks) {
        if (_disposed) return;
        add(chunk);
      }
    } finally {
      if (closeOnDone && !_disposed) close();
    }
  }

  /// Marks the text as complete and publishes the final document.
  ///
  /// Calling [close] more than once has no effect.
  void close() {
    if (_closed) return;
    _closed = true;
    _publish(_reuse(adapter.parse(text).blocks, 0), force: true);
    unawaited(_updates.close());
  }

  /// Stops publishing updates and ends [updates]. The stream takes no more
  /// text afterwards.
  void dispose() {
    _disposed = true;
    unawaited(_updates.close());
  }

  /// [chunk] with `\n` for every line break, without a line break or
  /// character that ends in the next chunk.
  String _wholeCharacters(String chunk) {
    final text = _split + chunk;
    final last = text.codeUnitAt(text.length - 1);
    final isSplit = last == 0x0D || last & 0xFC00 == 0xD800;
    final end = isSplit ? text.length - 1 : text.length;
    _split = text.substring(end);
    return text
        .substring(0, end)
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
  }

  void _update(String added) {
    _memory.turn();
    if (_openCode case final code?) {
      final rest = code.add(added);
      if (rest != null) _finishCode(code, rest);
    } else {
      _tail += added;
    }
    if (_openCode == null && added.contains('\n')) _finishTail();
    _publish([..._finished, ..._openBlocks()]);
  }

  /// The blocks after the finished ones, as they should show now.
  List<Block> _openBlocks() {
    if (_openCode case final code?) return [code.block];
    final groups = _parseTail(openMarkdown(_tail));
    final list = _openList;
    if (list == null) return _reuse(groups.flattened, _finished.length);
    // Only the items after the finished ones can have changed.
    final shown = _document.blocks.elementAtOrNull(_finished.length);
    final items = _itemsOf(groups);
    return [
      _join(list, [
        for (final (index, item) in items.indexed)
          _reuseBlock(
            shown is ListBlock
                ? shown.items.elementAtOrNull(list.items.length + index)
                : null,
            item,
          ) as ListItem,
      ]),
      ..._reuse(groups.skip(1).flattened, _finished.length + 1),
    ];
  }

  /// Finishes what the complete lines of the tail allow.
  void _finishTail() {
    do {
      while (_startCode()) {}
      if (_openCode != null) return;
    } while (_finishBlocks());
    _finishItems();
  }

  /// Reads the tail as a code block when it starts with a fence. Returns
  /// whether that block is finished and there may be another one.
  bool _startCode() {
    final end = _tail.indexOf('\n');
    if (_openList != null || end < 0) return false;
    final fence = codeFence(_tail.substring(0, end));
    if (fence == null || isMath(fence.info)) return false;
    final block = _parse(_tail.substring(0, end + 1)).flattened.singleOrNull;
    if (block is! CodeBlock) return false;
    final code = _OpenCode(block, fence.marker, fence.indent);
    final rest = code.add(_tail.substring(end + 1));
    if (rest == null) {
      _openCode = code;
      _tail = '';
      return false;
    }
    _finishCode(code, rest);
    return true;
  }

  void _finishCode(_OpenCode code, String rest) {
    _openCode = null;
    _finish([
      [code.closedBlock],
    ], rest);
  }

  void _finish(List<List<Block>> groups, String rest) {
    final blocks = groups.flattened.toList();
    _finished.addAll(_reuse(blocks, _finished.length));
    _finishedGroups += groups.length;
    _finishedCount += _countBlocks(blocks);
    _openList = null;
    _openListCount = 0;
    _continueWith(rest);
  }

  /// Finishes the blocks before the last one that starts in the tail.
  bool _finishBlocks() {
    final complete = _completeLines(_tail);
    final starts = _untried(blockStarts(complete), _notBlockEnd);
    if (starts.isEmpty) return false;
    final whole = _parse(complete);
    for (final start in starts) {
      final head = _parse(complete.substring(0, start));
      if (head.isEmpty) continue;
      final rest = _parseAfter(
        complete.substring(start),
        finishedGroups: head.length,
        usedBlocks: _finishedCount + _countBlocks(head.flattened),
      );
      // Without a block after it, the head may still go on.
      if (rest.isEmpty) return false;
      if (!_equal([...head, ...rest], whole)) continue;
      _finish(head, _tail.substring(start));
      return true;
    }
    _notBlockEnd = starts.first;
    return false;
  }

  /// Finishes the items before the last one of a list that starts the tail.
  void _finishItems() {
    final complete = _completeLines(_tail);
    final starts = _untried(itemStarts(complete), _notItemEnd);
    if (starts.isEmpty) return;
    final whole = _parse(complete);
    for (final start in starts) {
      final head = _parse(complete.substring(0, start)).flattened.singleOrNull;
      if (head is! ListBlock) continue;
      final count = _countBlocks(head.items);
      final rest = _parseAfter(
        complete.substring(start),
        finishedItems: head.items.length,
        usedBlocks: _finishedCount + count,
      );
      if (rest.length != whole.length ||
          _join(head, _itemsOf(rest)) != whole.first.firstOrNull ||
          !_equal(rest.skip(1), whole.skip(1))) {
        continue;
      }
      _openList = _reuse([head], _finished.length).single as ListBlock;
      _openListCount = count;
      _continueWith(_tail.substring(start));
      return;
    }
    _notItemEnd = starts.first;
  }

  void _continueWith(String tail) {
    _tail = tail;
    _notBlockEnd = 0;
    _notItemEnd = 0;
  }

  /// The blocks of [markdown], a piece of the tail from its start, one entry
  /// per block of Markdown.
  List<List<Block>> _parse(String markdown) {
    final list = _openList;
    final groups = _parseTail(markdown);
    return list == null
        ? groups
        : [
            [_join(list, _itemsOf(groups))],
            ...groups.skip(1),
          ];
  }

  /// Like [_parse], but a list the tail continues has only its new items.
  List<List<Block>> _parseTail(String markdown) => _parseAfter(
    markdown,
    finishedItems: _openList?.items.length ?? 0,
    usedBlocks: _finishedCount + _openListCount,
  );

  List<List<Block>> _parseAfter(
    String markdown, {
    required int usedBlocks,
    int finishedGroups = 0,
    int finishedItems = 0,
  }) => parseMarkdownBlocks(
    adapter,
    withoutReferences(
      markdown,
      (label) => _footnotes.putIfAbsent(label, () => _footnotes.length + 1),
    ),
    firstIndex: _finishedGroups + finishedGroups,
    firstItem: finishedItems,
    usedBlocks: usedBlocks,
    memory: _memory,
  );

  /// [blocks] with the instances of [document] for those that are the same.
  /// The first one is at [offset] in the document.
  List<Block> _reuse(Iterable<Block> blocks, int offset) => [
    for (final (index, block) in blocks.indexed)
      _reuseBlock(_document.blocks.elementAtOrNull(offset + index), block),
  ];

  void _publish(List<Block> blocks, {bool force = false}) {
    final patch = DocumentPatch(
      baseRevision: _document.revision,
      ops: diffBlocks(_document.blocks, blocks),
    );
    if (patch.ops.isEmpty && !force) return;
    if (patch.ops.isNotEmpty) {
      // The same as applying the patch, without visiting every block.
      _document = TagflowDocument.trusted(
        blocks: blocks,
        revision: patch.revision,
      );
    }
    if (_disposed) return;
    _updates.add(
      DocumentUpdate(document: _document, patch: patch, isClosed: _closed),
    );
  }
}

/// An open top-level code block, which grows without being parsed.
final class _OpenCode {
  _OpenCode(this._empty, this._marker, this._indent);

  /// The block without its text.
  final CodeBlock _empty;
  final String _marker;
  final int _indent;

  /// The code in complete lines, and the start of the next line.
  String _lines = '';
  String _line = '';

  /// Adds [text]. Returns the text after the closing fence, or null while
  /// the block is open.
  String? add(String text) {
    final lines = StringBuffer();
    final pending = _line + text;
    var start = 0;
    String? rest;
    while (rest == null) {
      final end = pending.indexOf('\n', start);
      if (end < 0) break;
      final line = pending.substring(start, end);
      start = end + 1;
      final fence = codeFence(line);
      if (fence != null &&
          fence.marker.startsWith(_marker) &&
          fence.info.isEmpty) {
        rest = pending.substring(start);
      } else {
        lines.writeln(_dedent(line));
      }
    }
    _line = rest == null ? pending.substring(start) : '';
    if (lines.isNotEmpty) _lines += '$lines';
    return rest;
  }

  /// The block to show while it is open, without trailing blank lines.
  CodeBlock get block {
    if (!mayCloseFence(_line)) return _with(_lines + _dedent(_line));
    var end = _lines.length;
    while (end > 0 && _lines[end - 1] == '\n') {
      end--;
    }
    return _with(_lines.substring(0, end));
  }

  /// The block once its closing fence arrived.
  CodeBlock get closedBlock =>
      _with(_lines.isEmpty ? '' : _lines.substring(0, _lines.length - 1));

  CodeBlock _with(String text) =>
      CodeBlock(id: _empty.id, text: text, language: _empty.language);

  /// [line] without the spaces its opening fence is indented by.
  String _dedent(String line) {
    var spaces = 0;
    while (spaces < _indent && spaces < line.length && line[spaces] == ' ') {
      spaces++;
    }
    return line.substring(spaces);
  }
}

/// The last of [starts] past [tried], latest first.
List<int> _untried(List<int> starts, int tried) => [
  for (final start in starts.reversed.take(_maxAttempts))
    if (start > tried) start,
];

String _completeLines(String text) =>
    text.substring(0, text.lastIndexOf('\n') + 1);

int _countBlocks(Iterable<Block> blocks) =>
    blocks.fold(0, (count, block) => count + 1 + _countBlocks(block.children));

bool _equal(Iterable<List<Block>> a, Iterable<List<Block>> b) =>
    const IterableEquality(ListEquality<Block>()).equals(a, b);

/// The items of the list that [groups] start with.
List<ListItem> _itemsOf(List<List<Block>> groups) =>
    switch (groups.firstOrNull?.firstOrNull) {
      ListBlock(:final items) => items,
      _ => const [],
    };

/// [list] with [more] items after its own.
ListBlock _join(ListBlock list, List<ListItem> more) => ListBlock(
  id: list.id,
  ordered: list.ordered,
  start: list.start,
  items: [...list.items, ...more],
);

/// [next], or the parts of [previous] that it repeats.
Block _reuseBlock(Block? previous, Block next) {
  if (previous == null || previous.id != next.id) return next;
  if (previous == next) return previous;
  if (previous is! ContainerBlock || next is! ContainerBlock) return next;
  final children = previous.children;
  return next.withChildren([
    for (final (index, child) in next.children.indexed)
      _reuseBlock(children.elementAtOrNull(index), child),
  ]);
}
