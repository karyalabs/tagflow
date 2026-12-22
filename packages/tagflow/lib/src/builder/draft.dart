import 'package:meta/meta.dart';
import 'package:tagflow/src/model/blocks.dart';
import 'package:tagflow/src/model/document.dart';
import 'package:tagflow/src/model/span.dart';

/// A block described without an id.
///
/// The functions in `package:tagflow/build.dart` ([paragraph], [heading],
/// [bullets] and the rest) return drafts, and [doc] or
/// `TagflowDocument.edit` turns them into blocks with ids. A draft given an
/// explicit `id` keeps it; every other draft gets one from its position.
@immutable
final class BlockDraft {
  BlockDraft._(
    this._id,
    this._make, {
    this._slots = const [],
    this._isItem = false,
    this._block,
  }) {
    if (_id case final id? when id.trim().isEmpty) {
      throw ArgumentError.value(id, 'id', 'must not be blank');
    }
  }

  /// A draft of a block that already exists, so it can go wherever a draft
  /// goes. The block and everything in it keep their ids.
  factory BlockDraft.of(Block block) => BlockDraft._(
    block.id,
    (_, _) => block,
    isItem: block is ListItem,
    block: block,
  );

  final String? _id;
  final Block Function(String id, List<Block> children) _make;
  final List<_Slot> _slots;
  final bool _isItem;
  final Block? _block;
}

/// A child position of a draft: the `suffix` its assigned id gets after
/// the parent's id, and the `draft` that fills it.
typedef _Slot = ({String suffix, BlockDraft draft});

List<_Slot> _slotsOf(List<BlockDraft> drafts) => [
  for (final (i, draft) in drafts.indexed) (suffix: '$i', draft: draft),
];

/// Hands out ids that are not yet taken.
///
/// An assigned id is its positional candidate, such as `b1.0`. When that is
/// taken, by an explicit id or a block already in the document, it gets a
/// numeric suffix (`b1.0_2`) instead, so an assigned id never collides.
@internal
final class DraftIds {
  /// Creates an allocator that avoids every id in [taken].
  DraftIds([Iterable<String> taken = const []]) : _taken = {...taken};

  final Set<String> _taken;

  /// Gives [id] back, so a draft built after this can use it again.
  void release(String id) => _taken.remove(id);

  /// The first free id of `'$prefix$n'` with `n` counting up from [from].
  String fresh(String prefix, int from) {
    for (var n = from; ; n++) {
      if (_taken.add('$prefix$n')) return '$prefix$n';
    }
  }

  String _claim(String candidate) {
    if (_taken.add(candidate)) return candidate;
    for (var k = 2; ; k++) {
      if (_taken.add('${candidate}_$k')) return '${candidate}_$k';
    }
  }

  /// Reserves every explicit id in [draft], so that no assigned id takes
  /// one of them.
  void reserve(BlockDraft draft) {
    void walk(Block block) {
      _taken.add(block.id);
      block.children.forEach(walk);
    }

    if (draft._block case final block?) return walk(block);
    if (draft._id case final id?) _taken.add(id);
    for (final slot in draft._slots) {
      reserve(slot.draft);
    }
  }

  /// Builds [draft] as the block at [candidate], unless it has its own id.
  ///
  /// Call [reserve] with every draft of a batch first. Throws an
  /// [ArgumentError] when the block is invalid, such as a heading of level 7.
  Block build(BlockDraft draft, String candidate) {
    final id = draft._id ?? _claim(candidate);
    return draft._make(id, [
      for (final slot in draft._slots) build(slot.draft, '$id.${slot.suffix}'),
    ]);
  }

  /// Builds [draft] with [id], which the caller has already settled.
  Block buildAt(BlockDraft draft, String id) => draft._make(id, [
    for (final slot in draft._slots) build(slot.draft, '$id.${slot.suffix}'),
  ]);
}

/// The explicit id of [draft], or null when it gets an assigned one.
@internal
String? explicitIdOf(BlockDraft draft) => draft._id;

/// A document of [blocks] at [revision], with ids assigned by position.
///
/// Ids follow the scheme of `TagflowJson.decodeBlocks(assignIds: true)` and
/// the Markdown adapter: `b0`, `b1`, then `b1.0` for the first child of
/// `b1`. Explicit ids win, and an assigned id that would repeat one gets a
/// suffix instead, so the result never has a duplicate.
///
/// ```dart
/// final notes = doc([
///   heading(1, 'Release notes'),
///   paragraph(['Read the ', link('guide', 'https://example.com'), '.']),
///   bullets(['Faster parsing', 'Smaller output']),
/// ]);
/// ```
TagflowDocument doc(List<BlockDraft> blocks, {int revision = 0}) {
  final ids = DraftIds();
  blocks.forEach(ids.reserve);
  return TagflowDocument(
    revision: revision,
    blocks: [for (final (i, draft) in blocks.indexed) ids.build(draft, 'b$i')],
  );
}

/// Inline content as spans.
///
/// [content] is a `String`, a [Span], or a list of either (lists may
/// nest), so plain and rich text read alike:
///
/// ```dart
/// spans('Plain text');
/// spans(['Read the ', bold('docs'), ' first.']);
/// ```
///
/// Empty strings are dropped. Throws an [ArgumentError] for anything else.
List<Span> spans(Object content) => switch (content) {
  '' => const [],
  final String text => [Span(text)],
  final Span span => [span],
  final Iterable<Object?> parts => [
    for (final part in parts)
      ...spans(
        part ?? (throw ArgumentError.value(part, 'content', 'null span')),
      ),
  ],
  _ => throw ArgumentError.value(
    content,
    'content',
    'expected a String, a Span or a list of them',
  ),
};

List<Span> _marked(Object content, Mark mark) => [
  for (final span in spans(content))
    Span(span.text, marks: {...span.marks, mark}, link: span.link),
];

/// [content] in bold ([Mark.strong]).
List<Span> bold(Object content) => _marked(content, Mark.strong);

/// [content] in italics ([Mark.emphasis]).
List<Span> italic(Object content) => _marked(content, Mark.emphasis);

/// [content] underlined ([Mark.underline]).
List<Span> underline(Object content) => _marked(content, Mark.underline);

/// [content] struck through ([Mark.strikethrough]).
List<Span> strike(Object content) => _marked(content, Mark.strikethrough);

/// [content] as inline code ([Mark.code]).
List<Span> code(Object content) => _marked(content, Mark.code);

/// Inline math ([Mark.math]) from TeX source without delimiters, such as
/// `math('x^2')`. Use [mathBlock] for math on its own line.
List<Span> math(String tex) => [
  Span(tex, marks: const {Mark.math}),
];

/// [content] raised ([Mark.superscript]).
List<Span> superscript(Object content) => _marked(content, Mark.superscript);

/// [content] lowered ([Mark.subscript]).
List<Span> subscript(Object content) => _marked(content, Mark.subscript);

/// [content] linking to [url]. Marks inside [content] are kept, so
/// `link(bold('docs'), url)` is a bold link.
///
/// Throws a [FormatException] when [url] is not a valid URI.
List<Span> link(Object content, String url) {
  final target = Uri.parse(url);
  return [
    for (final span in spans(content))
      Span(span.text, marks: span.marks, link: target),
  ];
}

/// A paragraph of inline [content] (see [spans]).
BlockDraft paragraph(Object content, {String? id}) {
  final text = spans(content);
  return BlockDraft._(id, (id, _) => ParagraphBlock(id: id, spans: text));
}

/// A heading of [level] 1 to 6 with inline [content] (see [spans]).
BlockDraft heading(int level, Object content, {String? id}) {
  RangeError.checkValueInInterval(level, 1, 6, 'level');
  final text = spans(content);
  return BlockDraft._(
    id,
    (id, _) => HeadingBlock(id: id, level: level, spans: text),
  );
}

/// The blocks of a body: a [BlockDraft], a list of drafts, or inline content
/// that becomes one paragraph.
List<BlockDraft> _body(Object body) => switch (body) {
  final BlockDraft draft => [draft],
  final List<BlockDraft> drafts => drafts,
  final Iterable<Object?> parts when parts.any((p) => p is BlockDraft) =>
    parts.every((p) => p is BlockDraft)
        ? parts.cast<BlockDraft>().toList()
        : throw ArgumentError.value(
            body,
            'body',
            'mixes blocks and inline content',
          ),
  _ => [paragraph(body)],
};

BlockDraft _item(
  Object content,
  List<BlockDraft> children, {
  bool? checked,
  String? id,
}) {
  final head = spans(content);
  return BlockDraft._(
    id,
    (id, built) => ListItem(id: id, checked: checked, children: built),
    slots: _slotsOf([if (head.isNotEmpty) paragraph(head), ...children]),
    isItem: true,
  );
}

/// A list item showing inline [content], followed by [children] such as a
/// nested list.
///
/// Plain strings and other inline content become items on their own when
/// passed to [bullets] or [numbered]; use this for items with more inside.
BlockDraft item(
  Object content, {
  List<BlockDraft> children = const [],
  String? id,
}) => _item(content, children, id: id);

/// A task list item showing inline [content], [done] or not.
BlockDraft task(
  Object content, {
  bool done = false,
  List<BlockDraft> children = const [],
  String? id,
}) => _item(content, children, checked: done, id: id);

BlockDraft _list(
  List<Object> items,
  String? id, {
  required bool ordered,
  int start = 1,
}) => BlockDraft._(
  id,
  (id, built) => ListBlock(
    id: id,
    ordered: ordered,
    start: start,
    items: built.cast<ListItem>(),
  ),
  slots: _slotsOf([
    for (final entry in items)
      switch (entry) {
        BlockDraft(_isItem: true) => entry,
        final BlockDraft block => _item(const <Span>[], [block]),
        _ => _item(entry, const []),
      },
  ]),
);

/// A bulleted list of [items].
///
/// An entry is an [item] or [task], any other draft (which goes inside an
/// item of its own), or inline content (see [spans]):
///
/// ```dart
/// bullets(['Plain', bold('Rich'), task('To do'), task('Done', done: true)]);
/// ```
BlockDraft bullets(List<Object> items, {String? id}) =>
    _list(items, id, ordered: false);

/// A numbered list of [items], counting from [start]. Entries are as in
/// [bullets].
BlockDraft numbered(List<Object> items, {int start = 1, String? id}) =>
    _list(items, id, ordered: true, start: start);

/// A quote of [body]: a draft, a list of drafts, or inline content that
/// becomes one paragraph.
BlockDraft quote(Object body, {String? id}) => BlockDraft._(
  id,
  (id, built) => QuoteBlock(id: id, children: built),
  slots: _slotsOf(_body(body)),
);

/// A callout of [tone] holding [body] (as in [quote]), with an optional
/// inline [title].
BlockDraft callout(
  CalloutTone tone,
  Object body, {
  Object title = const <Span>[],
  String? id,
}) {
  final titleSpans = spans(title);
  return BlockDraft._(
    id,
    (id, built) =>
        CalloutBlock(id: id, tone: tone, title: titleSpans, children: built),
    slots: _slotsOf(_body(body)),
  );
}

/// A disclosure showing inline [summary] and hiding [body] (as in [quote])
/// until the reader opens it.
BlockDraft disclosure(
  Object summary,
  Object body, {
  bool expanded = false,
  String? id,
}) {
  final text = spans(summary);
  return BlockDraft._(
    id,
    (id, built) => DisclosureBlock(
      id: id,
      summary: text,
      initiallyExpanded: expanded,
      children: built,
    ),
    slots: _slotsOf(_body(body)),
  );
}

/// A block of code [text] in [language], such as `dart`.
BlockDraft codeBlock(String text, {String? language, String? id}) =>
    BlockDraft._(
      id,
      (id, _) => CodeBlock(id: id, text: text, language: language),
    );

/// Display math from TeX source without delimiters. Use [math] inside text.
BlockDraft mathBlock(String tex, {String? id}) =>
    BlockDraft._(id, (id, _) => MathBlock(id: id, tex: tex));

/// An image loaded from [url] and described by [alt]. An empty [alt] marks
/// it as decorative. A tap on it leads to [link].
///
/// Throws a [FormatException] when [url] or [link] is not a valid URI.
BlockDraft image(
  String url, {
  String alt = '',
  String? link,
  double? width,
  double? height,
  String? id,
}) {
  final source = Uri.parse(url);
  final target = link == null ? null : Uri.parse(link);
  return BlockDraft._(
    id,
    (id, _) => ImageBlock(
      id: id,
      url: source,
      alt: alt,
      link: target,
      width: width,
      height: height,
    ),
  );
}

/// A thematic break.
BlockDraft divider({String? id}) =>
    BlockDraft._(id, (id, _) => DividerBlock(id: id));

/// A table of [rows], the first [headerRows] of them column headers.
///
/// Each cell is a body as in [quote]: usually a string or other inline
/// content. Every row needs one cell per column; [columns] sets their
/// alignment and defaults to [ColumnAlignment.start] for each.
///
/// ```dart
/// table([
///   ['Name', 'Role'],
///   ['Ada', bold('Engineer')],
/// ], headerRows: 1);
/// ```
BlockDraft table(
  List<List<Object>> rows, {
  int headerRows = 0,
  List<ColumnAlignment>? columns,
  String? id,
}) {
  final alignment =
      columns ??
      List.filled(rows.firstOrNull?.length ?? 0, ColumnAlignment.start);
  // Cell blocks are numbered row.column.block under the table, as the JSON
  // codec does.
  final cells = [
    for (final row in rows) [for (final cell in row) _body(cell)],
  ];
  return BlockDraft._(
    id,
    (id, built) {
      var next = 0;
      return TableBlock(
        id: id,
        columns: alignment,
        headerRows: headerRows,
        rows: [
          for (final row in cells)
            [
              for (final cell in row)
                TableCell(children: built.sublist(next, next += cell.length)),
            ],
        ],
      );
    },
    slots: [
      for (final (i, row) in cells.indexed)
        for (final (j, cell) in row.indexed)
          for (final (k, draft) in cell.indexed)
            (suffix: '$i.$j.$k', draft: draft),
    ],
  );
}

/// An embed of the namespaced [type], such as `acme.chart@1`, with JSON
/// [attributes] and optional [children].
BlockDraft embed(
  String type, {
  Map<String, Object?> attributes = const {},
  List<BlockDraft> children = const [],
  String? id,
}) => BlockDraft._(
  id,
  (id, built) =>
      EmbedBlock(id: id, type: type, attributes: attributes, children: built),
  slots: _slotsOf(children),
);
