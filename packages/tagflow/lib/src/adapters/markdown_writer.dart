import 'dart:math' show max;

import 'package:collection/collection.dart';
import 'package:meta/meta.dart';
import 'package:tagflow/src/adapters/markdown_inline_writer.dart';
import 'package:tagflow/src/adapters/math.dart';
import 'package:tagflow/src/model/blocks.dart';
import 'package:tagflow/src/model/document.dart';
import 'package:tagflow/src/model/span.dart';
import 'package:tagflow/src/policy/content_policy.dart';

/// Writes a [TagflowDocument] as GitHub-flavored Markdown that
/// `MarkdownAdapter` reads back to the same content.
///
/// Use it to save a document as Markdown. To change a file that a person
/// wrote, use a `MarkdownFile`, which leaves everything but the edited part
/// as it was. The output is what a person would write: marks are
/// `**bold**` and `*italic*`, and a character is escaped only where it would
/// read as markup. Where the delimiters cannot work, as in
/// `a<strong>"b"</strong>c`, the mark is an HTML tag.
///
/// The writer applies no [ContentPolicy], unlike `HtmlWriter`: a link or image
/// is written with the URL it has. Documents from `MarkdownAdapter` and
/// `HtmlAdapter` went through one already. Pass any other that you did not
/// build yourself through [ContentPolicy.apply] first.
///
/// ## What a rewrite changes
///
/// The writer knows only what the document holds, not the text it was read
/// from, so reading a file and writing it again rewrites all of it. The
/// content stays the same, in one style:
///
/// - lists start with `-` or `1.` and count up, `#` starts a heading, `**`
///   and `*` are the marks, `---` is a divider, fences are around code and `$`
///   and `$$` around math;
/// - a wrapped paragraph is on one line, a line break is a backslash, a list
///   has blank lines only where its items need them, and tables are not
///   padded;
/// - character references are the characters they stand for, reference links
///   are inline, and footnotes are superscript numbers and a list.
///
/// What `MarkdownAdapter` does not read is lost:
///
/// - HTML comments, blocks of raw HTML except `<details>` and images, inline
///   tags that are no mark, line break, link or image, and all other
///   attributes, such as `align`;
/// - titles of links and images, and unused definitions;
/// - what follows the language of a code fence, as in `js title="a.js"`;
/// - what its policy rejects. By default that is every relative image, see
///   [ContentPolicy.allowRelativeImages], and the target of links other than
///   `http`, `https`, `mailto` and relative ones, see
///   [ContentPolicy.allowedSchemes].
///
/// Take front matter off before reading a file, as the adapter takes it for
/// content.
///
/// ## What Markdown cannot say
///
/// A few things are written as close as it gets:
///
/// - underline, superscript and subscript marks are written as `<u>`,
///   `<sup>` and `<sub>`, and a disclosure as `<details>` around its
///   content and a `<summary>` of HTML, which GitHub and `MarkdownAdapter`
///   both read;
/// - whitespace at the edges of bold, italic and struck text moves outside
///   it, and spaces around a paragraph are dropped, but not no-break and wide
///   ones;
/// - a bare URL or email address in text without a link stays bare, and so
///   reads as a link, unless markup or a line break is next to it;
/// - math is written as `$...$`, or `` $`...`$ `` where that would not read
///   back, and as `$$` around its own lines; a literal dollar is escaped
///   only where it would read as math;
/// - a task that starts with another block than text has that block on the
///   line after its box, as GitHub reads only text next to the box;
/// - an image with a size is written as an `<img>` tag, as Markdown has no
///   way to size one;
/// - a callout's custom title is dropped;
/// - an embed writes only its children;
/// - a list that starts below 0 or past nine digits starts at the nearest
///   number Markdown has;
/// - a table keeps one header row, and gets an empty one if it has none.
///
/// A table cell holds a single line of text, math and images. In it, line
/// breaks and the ends of blocks become `<br>`, headings and the names of
/// callouts bold text, list items lines that start with their marker,
/// code blocks a code span for each line, and the rows of a nested table
/// lines. Dividers are left out.
///
/// Markdown has no ids. `MarkdownAdapter` derives them from the position of
/// a block, so they survive as long as the positions do: a document that was
/// read from Markdown gets the same ids after a round trip, also where a
/// paragraph or heading was split around its images and display math. They
/// shift after a block that was inserted or removed, and after one that the
/// adapter dropped, such as a comment or an image its policy rejects.
@immutable
final class MarkdownWriter {
  /// Creates a writer.
  const MarkdownWriter();

  /// The Markdown for [document], ending in a newline when not empty.
  String write(TagflowDocument document) => writeBlocks(document.blocks);

  /// The Markdown for [blocks], ending in a newline when not empty.
  String writeBlocks(List<Block> blocks) {
    final text = _blocks(blocks);
    return text.isEmpty ? '' : '$text\n';
  }
}

String _blocks(List<Block> blocks) =>
    _parts(blocks).map((part) => part.text).join('\n\n');

/// The Markdown of one block, or of the pieces of one paragraph.
typedef _Part = ({Block block, String text});

/// The Markdown of each of [blocks] that has any.
List<_Part> _parts(List<Block> blocks) {
  final parts = <_Part>[];
  // Two lists in a row would read as one, so every other one of them takes
  // the other marker.
  var alternate = false;
  for (final group in _groups(blocks, InlinePlace.paragraph)) {
    final block = group.first;
    final previous = parts.lastOrNull?.block;
    final isOther =
        block is ListBlock &&
        previous is ListBlock &&
        previous.ordered == block.ordered &&
        !alternate;
    final text = block is ListBlock
        ? _list(block, alternate: isOther)
        : group.length > 1
        ? _line(group)
        : _block(block);
    // An empty list has no text, and so sets nothing apart.
    if (text.isEmpty) continue;
    parts.add((block: block, text: text));
    alternate = isOther;
  }
  return parts;
}

/// [blocks] in the groups that are written together. An embed gives way to
/// its children, and every other block is alone, except for the pieces of a
/// paragraph or heading that was split around its images and display math:
/// `b1` and the `b1.1`, `b1.2` and so on after it.
List<List<Block>> _groups(List<Block> blocks, InlinePlace place) {
  final groups = <List<Block>>[];
  void add(Block block) {
    if (block is EmbedBlock || block is ListItem) {
      block.children.forEach(add);
      return;
    }
    final group = groups.lastOrNull;
    if (group != null &&
        block.id == '${group.first.id}.${group.length}' &&
        _isPiece(block, place) &&
        _isPiece(group.last, place) &&
        _isOneLine(group, block)) {
      group.add(block);
    } else {
      groups.add([block]);
    }
  }

  blocks.forEach(add);
  return groups;
}

/// Whether [next] can have been in one paragraph or heading with [pieces].
bool _isOneLine(List<Block> pieces, Block next) {
  if (next is ImageBlock) return true;
  final last = pieces.reversed.firstWhereOrNull(
    (piece) => piece is! ImageBlock,
  );
  return switch ((last, next)) {
    (null, _) => true,
    // Two texts in a row were never one.
    (ParagraphBlock() || HeadingBlock(), ParagraphBlock() || HeadingBlock())
        when identical(last, pieces.last) =>
      false,
    (HeadingBlock(level: final a), HeadingBlock(level: final b)) => a == b,
    // Display math in a heading is part of its text.
    _ => last is! HeadingBlock && next is! HeadingBlock,
  };
}

/// Whether [block] can stand in a line of text.
bool _isPiece(Block block, InlinePlace place) => switch (block) {
  HeadingBlock(:final spans) =>
    place == InlinePlace.paragraph && plainText(spans).trim().isNotEmpty,
  ParagraphBlock(:final spans) => plainText(spans).trim().isNotEmpty,
  ImageBlock() => true,
  MathBlock(:final tex) =>
    place == InlinePlace.cell ||
        !tex.contains('\n') &&
            MathDelimiter.doubleDollars.readsWhole('\$\$$tex\$\$'),
  _ => false,
};

String _block(Block block) => switch (block) {
  ParagraphBlock(:final spans) => writeInline(
    inlineRuns(spans),
    InlinePlace.paragraph,
  ),
  HeadingBlock() => _heading(block.level, inlineRuns(block.spans)),
  ListBlock() => _list(block),
  ListItem() || EmbedBlock() => _blocks(block.children),
  QuoteBlock(:final children) => _quote(_blocks(children)),
  CalloutBlock(:final tone, :final children) => _quote(
    [
      '[!${tone.name.toUpperCase()}]',
      _blocks(children),
    ].where((text) => text.isNotEmpty).join('\n'),
  ),
  DisclosureBlock() => _details(block),
  CodeBlock(:final text, :final language) => _code(text, language ?? ''),
  MathBlock(:final tex) => _math(tex),
  ImageBlock() => writeImage(block),
  DividerBlock() => '---',
  TableBlock() => _table(block),
};

/// The paragraph or heading that was split into [pieces].
String _line(List<Block> pieces) {
  final heading = pieces.whereType<HeadingBlock>().firstOrNull;
  return heading == null
      ? writeInline(
          _pieces(pieces, InlinePlace.paragraph),
          InlinePlace.paragraph,
        )
      : _heading(heading.level, _pieces(pieces, InlinePlace.heading));
}

String _heading(int level, List<InlineRun> content) {
  final text = writeInline(content, InlinePlace.heading);
  return [('#' * level), if (text.isNotEmpty) text].join(' ');
}

/// The largest number an ordered list can hold.
const _maxNumber = 999999999;

String _list(ListBlock list, {bool alternate = false}) {
  final bodies = [for (final item in list.items) _parts(item.children)];
  // A list stays tight unless the blocks of an item need a blank line.
  final loose = bodies.any((parts) {
    for (var i = 1; i < parts.length; i++) {
      if (!_canFollow(parts[i - 1], parts[i])) return true;
    }
    return false;
  });
  final bullet = alternate ? '* ' : '- ';
  final delimiter = alternate ? ')' : '.';
  final start = list.start.clamp(0, _maxNumber - max(0, list.items.length - 1));
  final separator = loose ? '\n\n' : '\n';
  return [
    for (final (index, item) in list.items.indexed)
      _item(
        list.ordered ? '${start + index}$delimiter ' : bullet,
        item.checked,
        [
          if (item.checked != null && !_isText(bodies[index].firstOrNull)) '',
          bodies[index].map((part) => part.text).join(separator),
        ].join('\n'),
      ),
  ].join(separator);
}

/// Whether [part], the first of a task, can go on the line of its box. GitHub
/// reads nothing but text there, so any other block starts on the next line.
bool _isText(_Part? part) =>
    part == null || part.block is ParagraphBlock || part.block is ImageBlock;

/// Whether [next] can start on the line after [part] in a list item: a list
/// can, unless it would read as more of the paragraph.
bool _canFollow(_Part part, _Part next) =>
    next.block is ListBlock &&
    switch (part.block) {
      // The block of a tag goes on until a blank line.
      final ImageBlock image when _isTag(image) => false,
      ParagraphBlock() || ImageBlock() => _interruptingList.hasMatch(next.text),
      HeadingBlock() || CodeBlock() || ListBlock() => true,
      _ => false,
    };

/// A list that ends a paragraph above it: with text, and numbered from 1.
final _interruptingList = RegExp(r'^(?:[-*]|1[.)]) \S');

final _blank = RegExp(r'^[ \t]*$');
final _divider = RegExp(r'^([-*])(?:[ \t]*\1){2,}[ \t]*$');

String _item(String marker, bool? checked, String body) {
  final task = switch (checked) {
    true => '[x] ',
    false => '[ ] ',
    null => '',
  };
  final lines = '$task$body'.split('\n');
  // Markers and dashes on one line can read as a divider, and dashes under
  // the box of a task as the line under a heading.
  if (marker == '- ' && lines.first == '---') lines.first = '***';
  if (checked != null && lines.length > 1 && lines[1] == '---') {
    lines[1] = '***';
  }
  final pad = ' ' * marker.length;
  final first = '$marker${lines.first}';
  return [
    if (_divider.hasMatch(first)) ...[
      marker.trimRight(),
      '$pad${lines.first}',
    ] else if (lines.first.isEmpty)
      marker.trimRight()
    else
      // GitHub needs the space after the box of a task without text.
      first,
    for (final line in lines.skip(1))
      // `MarkdownAdapter` keeps the indent of a line of spaces, as in code.
      if (_blank.hasMatch(line)) line else '$pad$line',
  ].join('\n');
}

String _details(DisclosureBlock block) {
  final open = '<details${block.initiallyExpanded ? ' open' : ''}>';
  final text = writeInline(inlineRuns(block.summary), InlinePlace.summary);
  final summary = '<summary>$text</summary>';
  final content = _blocks(block.children);
  // A blank line after the summary lets the content be Markdown again.
  return content.isEmpty
      ? '$open\n$summary\n</details>'
      : '$open\n$summary\n\n$content\n\n</details>';
}

String _quote(String text) => [
  for (final line in text.split('\n'))
    if (line.isEmpty) '>' else '> $line',
].join('\n');

String _code(String text, String language) {
  final info = language
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(_escapingBackslash, r'\\')
      .replaceAll(characterReference, '&amp;');
  // Only a tilde fence can hold a backtick in its language.
  final mark = info.contains('`') ? '~' : '`';
  final longest = longestRun(mark, text);
  final fence = mark * (longest < 3 ? 3 : longest + 1);
  final space = info.startsWith('~') ? ' ' : '';
  return '$fence$space$info\n$text\n$fence';
}

final _escapingBackslash = RegExp(r'\\(?=[!-/:-@\[-`{-~])');

String _math(String tex) {
  final text = trimTex(tex);
  if (text.isEmpty) return '';
  // Dollars around the lines cannot hold a blank line or more dollars.
  return text.contains(_blankLine) || text.contains(r'$$')
      ? _code(text, 'math')
      : '\$\$\n$text\n\$\$';
}

final _blankLine = RegExp(r'\n[ \t]*\n');

String _table(TableBlock table) {
  if (table.columns.isEmpty) return '';
  String row(List<TableCell> cells) {
    final line = ['|', for (final cell in cells) ' ${_cell(cell)} |'].join();
    // Dashes alone would be the line under a header.
    return _delimiterRow.hasMatch(line) ? line.replaceFirst('-', r'\-') : line;
  }

  final header = table.headerRows > 0
      ? table.rows.first
      : [for (final _ in table.columns) TableCell(children: const [])];
  final body = table.headerRows > 0 ? table.rows.skip(1) : table.rows;
  return [
    row(header),
    [
      '|',
      for (final column in table.columns)
        switch (column) {
          ColumnAlignment.start => ' --- |',
          ColumnAlignment.center => ' :---: |',
          ColumnAlignment.end => ' ---: |',
        },
    ].join(),
    for (final cells in body) row(cells),
  ].join('\n');
}

final _delimiterRow = RegExp(r'^[-:| ]*$');

/// The content of a table cell on one line.
String _cell(TableCell cell) => writeInline(
  _joined(_cellLines(cell.children)),
  InlinePlace.cell,
  // A bar ends the cell wherever it is, even in code and math.
).replaceAllMapped(_openBar, (match) => '${match[1]}\\|');

final _openBar = RegExp(r'(?<!\\)((?:\\\\)*)\|');

/// The lines a table cell shows for [blocks].
List<List<InlineRun>> _cellLines(List<Block> blocks) => [
  for (final group in _groups(blocks, InlinePlace.cell))
    if (group.length > 1)
      _pieces(group, InlinePlace.cell)
    else
      ...switch (group.first) {
        ParagraphBlock(:final spans) => [inlineRuns(spans)],
        HeadingBlock(:final spans) => [inlineRuns(_bold(spans))],
        ListBlock(:final ordered, :final start, :final items) => [
          for (final (index, item) in items.indexed)
            ..._itemLines(item, ordered ? '${start + index}. ' : '- '),
        ],
        CalloutBlock(:final tone, :final title, :final children) => [
          inlineRuns(
            _bold(title.isEmpty ? [Span(tone.name.toUpperCase())] : title),
          ),
          ..._cellLines(children),
        ],
        DisclosureBlock(:final summary, :final children) => [
          inlineRuns(summary),
          ..._cellLines(children),
        ],
        CodeBlock(:final text) => [
          for (final line in text.split(lineEnd))
            inlineRuns([
              Span(line, marks: const {Mark.code}),
            ]),
        ],
        MathBlock() || ImageBlock() => [_pieces(group, InlinePlace.cell)],
        TableBlock(:final rows) => [
          for (final row in rows)
            _joined([
              for (final cell in row) _joined(_cellLines(cell.children)),
            ], ' | '),
        ],
        QuoteBlock(:final children) ||
        ListItem(:final children) ||
        EmbedBlock(:final children) => _cellLines(children),
        DividerBlock() => const [],
      },
];

List<List<InlineRun>> _itemLines(ListItem item, String marker) {
  final task = switch (item.checked) {
    true => '[x] ',
    false => '[ ] ',
    null => '',
  };
  final lines = _cellLines(item.children);
  return [
    [
      InlineRun(InlineKind.text, '$marker$task'),
      if (lines.isNotEmpty) ...lines.first,
    ],
    ...lines.skip(1),
  ];
}

List<Span> _bold(List<Span> spans) => [
  for (final span in spans)
    Span(span.text, marks: {...span.marks, Mark.strong}, link: span.link),
];

/// [lines] that have any content as one, with [separator] between them.
///
/// There is only a space around an image and display math, where the reader
/// splits a paragraph anyway.
List<InlineRun> _joined(
  List<List<InlineRun>> lines, [
  String separator = '\n',
]) {
  final joined = <InlineRun>[];
  for (final line in lines) {
    if (line.every((run) => run.text.isEmpty)) continue;
    if (joined.isNotEmpty) {
      final nextToBlock =
          joined.last.kind == InlineKind.block ||
          line.first.kind == InlineKind.block;
      joined.add(InlineRun(InlineKind.text, nextToBlock ? ' ' : separator));
    }
    joined.addAll(line);
  }
  return joined;
}

/// Whether [image] is written as a tag with nothing around it, which starts
/// a block of HTML when it is alone on a line.
bool _isTag(ImageBlock image) =>
    image.link == null && (image.width != null || image.height != null);

/// The pieces of one paragraph or heading as its content.
List<InlineRun> _pieces(List<Block> pieces, InlinePlace place) {
  final runs = <InlineRun>[];
  Block? previous;
  for (final piece in pieces) {
    if (previous != null) {
      runs.add(
        // A row of images, such as badges, has each on its own line. A tag
        // alone on the first line would make the others HTML, too.
        place == InlinePlace.paragraph &&
                previous is ImageBlock &&
                piece is ImageBlock &&
                !(previous == pieces.first && _isTag(previous))
            ? InlineRun(InlineKind.block, '\n')
            : InlineRun(InlineKind.text, ' '),
      );
    }
    previous = piece;
    switch (piece) {
      case ParagraphBlock(:final spans) || HeadingBlock(:final spans):
        runs.addAll(inlineRuns(spans));
      case ImageBlock():
        runs.add(InlineRun(InlineKind.block, writeImage(piece)));
      case MathBlock(:final tex):
        final text = trimTex(tex).replaceAll('\n', ' ');
        if (text.isEmpty) break;
        runs.add(InlineRun(InlineKind.block, '\$\$$text\$\$'));
      case _:
        break;
    }
  }
  return runs;
}
