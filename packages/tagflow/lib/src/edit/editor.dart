import 'package:kiso/kiso.dart';
import 'package:tagflow/src/builder/draft.dart';
import 'package:tagflow/src/model/blocks.dart';
import 'package:tagflow/src/model/document.dart';
import 'package:tagflow/src/patch/patch.dart';

/// Writes patches in terms of what changes, rather than raw [BlockOp]s.
extension TagflowDocumentEditing on TagflowDocument {
  /// A patch based on this document's revision, holding the ops that
  /// [changes] makes through a [DocumentEditor].
  ///
  /// ```dart
  /// final patch = document.edit(
  ///   (e) => e
  ///     ..toggleTask('b2.0')
  ///     ..insertAfter('b0', paragraph('A new paragraph.'))
  ///     ..remove('b3'),
  /// );
  /// final result = document.apply(patch);
  /// ```
  ///
  /// The patch is plain data: apply it here, or send it with
  /// `TagflowJson.encodePatch`.
  DocumentPatch edit(void Function(DocumentEditor editor) changes) {
    final editor = DocumentEditor._(this);
    changes(editor);
    return DocumentPatch(baseRevision: revision, ops: editor._ops);
  }
}

/// Records edits to a document as [BlockOp]s; see
/// [TagflowDocumentEditing.edit].
///
/// Each edit sees the ones before it, so a block inserted first can be
/// moved or toggled next. An edit that the document would reject, such as
/// one naming a missing id, throws an [ArgumentError] at once instead of
/// producing a patch that fails later.
///
/// Drafts without an explicit id get a fresh one from their place: the
/// first free `b<n>` at the top level, or `<parent>.<n>` inside a block,
/// counting from the number of blocks already there. An assigned id never
/// repeats one in the document or one removed earlier in the same edit.
final class DocumentEditor {
  DocumentEditor._(TagflowDocument document)
    : _current = document,
      _ids = DraftIds(document.allBlocks.map((block) => block.id));

  TagflowDocument _current;
  final DraftIds _ids;
  final _ops = <BlockOp>[];

  void _record(BlockOp op) {
    final result = blockTree.apply(_current.blocks, [op]);
    if (!result.isChanged) {
      throw ArgumentError.value(op, 'op', result.message);
    }
    _current = TagflowDocument(blocks: result.value!);
    _ops.add(op);
  }

  Block _require(String id) =>
      _current.find(id) ??
      (throw ArgumentError.value(id, 'id', 'no block with this id'));

  /// Inserts [draft] at [at] and returns the id it got.
  String insert(BlockDraft draft, {required Place at}) {
    _ids.reserve(draft);
    final id =
        explicitIdOf(draft) ??
        switch (at.id) {
          // A sibling place: the new block joins the sibling's parent.
          final sibling? when !_isParentPlace(at) => _fresh(_parentOf(sibling)),
          final parent => _fresh(parent),
        };
    _record(BlockOp.insert([_ids.buildAt(draft, id)], at: at));
    return id;
  }

  bool _isParentPlace(Place at) =>
      at == Place.start(of: at.id) || at == Place.end(of: at.id);

  String? _parentOf(String id) {
    _require(id);
    return _current.parentOf(id)?.id;
  }

  String _fresh(String? parent) => parent == null
      ? _ids.fresh('b', _current.blocks.length)
      : _ids.fresh('$parent.', _require(parent).children.length);

  /// Inserts [draft] right after the block [id] and returns its id.
  String insertAfter(String id, BlockDraft draft) =>
      insert(draft, at: Place.after(id));

  /// Inserts [draft] right before the block [id] and returns its id.
  String insertBefore(String id, BlockDraft draft) =>
      insert(draft, at: Place.before(id));

  /// Adds [draft] as the last block of the document, or of the block [to],
  /// and returns its id.
  String append(BlockDraft draft, {String? to}) =>
      insert(draft, at: Place.end(of: to));

  /// Adds [draft] as the first block of the document, or of the block [to],
  /// and returns its id.
  String prepend(BlockDraft draft, {String? to}) =>
      insert(draft, at: Place.start(of: to));

  /// Replaces the block [id], and everything in it, with [draft].
  ///
  /// The new block keeps [id] unless [draft] has its own, so a renderer
  /// keeps its place. Returns the new block's id.
  String replace(String id, BlockDraft draft) {
    void release(Block block) {
      _ids.release(block.id);
      block.children.forEach(release);
    }

    release(_require(id));
    _ids.reserve(draft);
    final newId = explicitIdOf(draft) ?? id;
    _record(BlockOp.replace(id, _ids.buildAt(draft, newId)));
    return newId;
  }

  /// Removes the block [id] and everything in it.
  void remove(String id) => _record(BlockOp.remove(id));

  /// Moves the block [id], with everything in it, to [to].
  void move(String id, {required Place to}) =>
      _record(BlockOp.move(id, to: to));

  /// Sets the task item [id] to [checked].
  ///
  /// Throws an [ArgumentError] when [id] is not a task item.
  void setTask(String id, {required bool checked}) {
    final item = _task(id);
    if (item.checked == checked) return;
    _record(
      BlockOp.replace(
        id,
        ListItem(id: id, children: item.children, checked: checked),
      ),
    );
  }

  /// Checks the task item [id] when it is open, and opens it when checked.
  ///
  /// Throws an [ArgumentError] when [id] is not a task item.
  void toggleTask(String id) => setTask(id, checked: !_task(id).checked!);

  ListItem _task(String id) => switch (_require(id)) {
    final ListItem item when item.checked != null => item,
    _ => throw ArgumentError.value(id, 'id', 'not a task item'),
  };

  /// Sets the text of the paragraph or heading [id] to inline [content]
  /// (a `String`, a `Span` or a list of them; see `spans`), keeping its id
  /// and heading level.
  ///
  /// Throws an [ArgumentError] when [id] holds no text of its own.
  void setText(String id, Object content) {
    final text = spans(content);
    _record(
      BlockOp.replace(id, switch (_require(id)) {
        ParagraphBlock() => ParagraphBlock(id: id, spans: text),
        HeadingBlock(:final level) => HeadingBlock(
          id: id,
          level: level,
          spans: text,
        ),
        _ => throw ArgumentError.value(id, 'id', 'not a paragraph or heading'),
      }),
    );
  }
}
