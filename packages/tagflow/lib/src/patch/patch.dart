import 'package:kiso/kiso.dart';
import 'package:meta/meta.dart';
import 'package:tagflow/src/model/blocks.dart';
import 'package:tagflow/src/model/document.dart';

/// One tree operation on a document's blocks: `replace`, `insert`, `remove`
/// or `move`, addressed by block id. See kiso's [TreeOp].
typedef BlockOp = TreeOp<Block>;

/// An ordered list of [BlockOp]s based on one document revision. It applies
/// all or nothing; see `TagflowDocument.apply`.
///
/// ```dart
/// final patch = DocumentPatch(
///   baseRevision: document.revision,
///   ops: [
///     BlockOp.replace('intro', ParagraphBlock(id: 'intro', spans: [...])),
///     BlockOp.insert([DividerBlock(id: 'rule')], at: Place.after('intro')),
///     BlockOp.move('summary', to: Place.start()),
///   ],
/// );
/// ```
///
/// Span-level edits are a `replace` of the block that holds the spans.
typedef DocumentPatch = Patch<BlockOp>;

/// How tree patches see blocks: by id, through their children.
///
/// Only a [ContainerBlock] can take new children, and only children it
/// allows; anything else rejects the patch as invalid. Blocks inside table
/// cells can be found but not edited, so a table changes as one block.
final blockTree = TreeAccess<Block>(
  id: (block) => block.id,
  children: (block) => block.children,
  withChildren: (block, children) {
    if (block is! ContainerBlock) return null;
    try {
      return block.withChildren(children);
      // A container rejects children it can't hold with an ArgumentError;
      // for a patch that is an invalid request, not a programmer error.
      // ignore: avoid_catching_errors
    } on ArgumentError {
      return null;
    }
  },
);

/// The ops that turn the top-level [previous] blocks into [next], matching
/// blocks by id.
///
/// Blocks missing from [next] are removed, new ones inserted, blocks whose
/// content changed replaced, and as few blocks as possible moved. Equal
/// blocks are left alone, so a renderer keeps their state. Any producer that
/// rebuilds a document, such as a model writing a reply, can stream its
/// changes this way:
///
/// ```dart
/// final patch = DocumentPatch(
///   baseRevision: current.revision,
///   ops: diffBlocks(current.blocks, rebuilt),
/// );
/// ```
///
/// Changes inside a block come out as one `replace` of that top-level block.
List<BlockOp> diffBlocks(List<Block> previous, List<Block> next) {
  // Most updates change the end of a document, so skip what they share.
  var start = 0;
  while (start < previous.length &&
      start < next.length &&
      identical(previous[start], next[start])) {
    start++;
  }
  final before = {
    for (var i = start; i < previous.length; i++) previous[i].id: i,
  };
  final nextIds = {for (var i = start; i < next.length; i++) next[i].id};
  // Blocks change before any of them moves: a block that leaves its parent
  // for the top level must be gone from the parent by then, or placing the
  // parent next to it would move the parent into itself.
  final ops = <BlockOp>[
    for (final id in before.keys)
      if (!nextIds.contains(id)) BlockOp.remove(id),
    for (final block in next.skip(start))
      if (before[block.id] case final index? when previous[index] != block)
        BlockOp.replace(block.id, block),
  ];
  final staying = longestIncreasing([
    for (var i = start; i < next.length; i++) ?before[next[i].id],
  ]);
  // Going forward, every block before `i` is in place, so the next one goes
  // directly after its new neighbor unless it can stay where it is.
  for (var i = start; i < next.length; i++) {
    final block = next[i];
    final place = i == 0 ? Place.start() : Place.after(next[i - 1].id);
    final index = before[block.id];
    if (index == null) {
      final from = i;
      while (i + 1 < next.length && !before.containsKey(next[i + 1].id)) {
        i++;
      }
      ops.add(BlockOp.insert(next.sublist(from, i + 1), at: place));
      continue;
    }
    if (!staying.contains(index)) ops.add(BlockOp.move(block.id, to: place));
  }
  return ops;
}

/// The longest run of increasing [values], not necessarily next to each
/// other. The values are distinct.
@internal
Set<int> longestIncreasing(List<int> values) {
  // `ends[n]` is the position of the smallest value that ends a run of
  // n + 1 values, and `links` leads from a position to the one before it.
  final ends = <int>[];
  final links = List.filled(values.length, -1);
  for (var i = 0; i < values.length; i++) {
    var low = 0;
    var high = ends.length;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (values[ends[middle]] < values[i]) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    if (low > 0) links[i] = ends[low - 1];
    low == ends.length ? ends.add(i) : ends[low] = i;
  }
  return {
    for (var i = ends.isEmpty ? -1 : ends.last; i >= 0; i = links[i]) values[i],
  };
}

/// One change to a live document: the [document] after it and the [patch]
/// that produced it.
///
/// Producers such as `MarkdownStream` publish these. Apply [patch] to a
/// remote copy, or render [document] directly.
@immutable
final class DocumentUpdate {
  /// Creates an update.
  const DocumentUpdate({
    required this.document,
    required this.patch,
    this.isClosed = false,
  });

  /// The document after this update.
  final TagflowDocument document;

  /// The patch that turned the previous document into [document]. Blocks it
  /// does not touch are the same instances as before.
  ///
  /// A producer may publish an empty patch with its final update.
  final DocumentPatch patch;

  /// Whether this is the producer's last update.
  final bool isClosed;
}
