import 'package:meta/meta.dart';
import 'package:tagflow/src/adapters/math.dart';
import 'package:tagflow/src/model/blocks.dart';
import 'package:tagflow/src/model/document.dart';
import 'package:tagflow/src/model/span.dart';

/// Writes a [TagflowDocument] as GitHub-flavored Markdown that
/// `MarkdownAdapter` reads back to the same blocks.
///
/// Use it to save a document that is stored as Markdown after a change,
/// such as a checked task. Everything `MarkdownAdapter` produces round
/// trips, ids included. A few things Markdown cannot say are written as
/// close as it gets:
///
/// - underline, superscript and subscript marks are written as `<u>`,
///   `<sup>` and `<sub>`, and a disclosure as `<details>` and `<summary>`
///   around its content, the HTML that GitHub and `MarkdownAdapter` read;
/// - math is written as `$...$`, or `` $`...`$ `` where that would not read
///   back, and as `$$` around its own lines; a literal dollar is escaped
///   only where it would read as math;
/// - a callout's custom title is dropped (an alert has only its tone);
/// - an embed writes only its children;
/// - a table without a header row gets an empty one, and hard line breaks
///   in headings and table cells become spaces.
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

String _blocks(List<Block> blocks) => _parts(blocks).join('\n\n');

/// The Markdown of each of [blocks] that has any.
List<String> _parts(List<Block> blocks) {
  final written = <String>[];
  // Two lists in a row would read as one, so every other one of them takes
  // the other marker.
  ListBlock? previous;
  var alternate = false;
  for (final block in blocks) {
    final isNext = block is ListBlock && previous?.ordered == block.ordered;
    alternate = isNext && !alternate;
    final text = block is ListBlock
        ? _list(block, alternate: alternate)
        : _block(block);
    if (text.isEmpty) continue;
    written.add(text);
    previous = block is ListBlock ? block : null;
  }
  return written;
}

String _block(Block block) => switch (block) {
  ParagraphBlock(:final spans) => _inline(spans),
  HeadingBlock(:final level, :final spans) =>
    '${'#' * level} ${_inline(spans, breaks: false)}',
  ListBlock() => _list(block),
  ListItem() => _blocks(block.children),
  QuoteBlock(:final children) => _quote(_blocks(children)),
  CalloutBlock(:final tone, :final children) => _quote(
    [
      '[!${tone.name.toUpperCase()}]',
      _blocks(children),
    ].where((text) => text.isNotEmpty).join('\n'),
  ),
  DisclosureBlock() => _details(block),
  CodeBlock(:final text, :final language) => _code(text, language),
  MathBlock(:final tex) => _math(tex),
  ImageBlock() => _image(block),
  DividerBlock() => '---',
  TableBlock() => _table(block),
  EmbedBlock(:final children) => _blocks(children),
};

String _list(ListBlock list, {bool alternate = false}) {
  // A list stays tight unless an item holds more than one text block.
  final loose = list.items.any(
    (item) => item.children.where((child) => child is! ListBlock).length > 1,
  );
  final bullet = alternate ? '* ' : '- ';
  final delimiter = alternate ? ')' : '.';
  final items = [
    for (final (index, item) in list.items.indexed)
      _item(
        item,
        list.ordered ? '${list.start + index}$delimiter ' : bullet,
        loose: loose,
      ),
  ];
  return items.join(loose ? '\n\n' : '\n');
}

String _item(ListItem item, String marker, {required bool loose}) {
  final task = switch (item.checked) {
    true => '[x] ',
    false => '[ ] ',
    null => '',
  };
  final body = _parts(item.children).join(loose ? '\n\n' : '\n');
  final pad = ' ' * marker.length;
  final lines = '$task$body'.split('\n');
  return [
    '$marker${lines.first}'.trimRight(),
    for (final line in lines.skip(1))
      if (line.isEmpty) '' else '$pad$line',
  ].join('\n');
}

String _details(DisclosureBlock block) {
  final open = '<details${block.initiallyExpanded ? ' open' : ''}>';
  final summary = '<summary>${_inline(block.summary, breaks: false)}</summary>';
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

String _code(String text, String? language) {
  final longest = RegExp('`+')
      .allMatches(text)
      .fold(0, (max, match) => match[0]!.length > max ? match[0]!.length : max);
  final fence = '`' * (longest < 3 ? 3 : longest + 1);
  return '$fence${language ?? ''}\n$text\n$fence';
}

String _math(String tex) {
  final text = trimTex(tex);
  if (text.isEmpty) return '';
  // Dollars around the lines cannot hold a blank line or more dollars.
  return text.contains(_blankLine) || text.contains(r'$$')
      ? _code(text, 'math')
      : '\$\$\n$text\n\$\$';
}

final _blankLine = RegExp(r'\n[ \t]*\n');

String _image(ImageBlock image) {
  final alt = _escape(image.alt, close: '&#93;').replaceAll(r'$', r'\$');
  return '![$alt](${_url(image.url)})';
}

String _table(TableBlock table) {
  String row(List<TableCell> cells) =>
      ['|', for (final cell in cells) ' ${_cell(cell)} |'].join();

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

/// The content of a table cell on one line: its text, math and images.
String _cell(TableCell cell) {
  final parts = [
    for (final block in cell.children)
      switch (block) {
        ParagraphBlock(:final spans) => _inline([
          for (final span in spans)
            if (span.has(Mark.math))
              Span(_cellTex(span.text), marks: span.marks, link: span.link)
            else
              span,
        ], breaks: false),
        MathBlock(:final tex) =>
          '\$\$${_cellTex(trimTex(tex)).replaceAll('\n', ' ')}\$\$',
        ImageBlock() => _image(block),
        _ => '',
      },
  ];
  // A bar ends the cell wherever it is, even in code and math.
  return parts
      .where((part) => part.isNotEmpty)
      .join(' ')
      .replaceAllMapped(_openBar, (match) => '${match[1]}\\|');
}

final _openBar = RegExp(r'(?<!\\)((?:\\\\)*)\|');
final _doubleBar = RegExp(r'(?<!\\)((?:\\\\)*)\\\|');

/// [tex] with `\|` as `\Vert`, which is the same symbol: in a table `\|`
/// reads as a single bar.
String _cellTex(String tex) =>
    tex.replaceAllMapped(_doubleBar, (match) => '${match[1]}\\Vert ');

/// The marks Markdown can write, outermost first. HTML tags go outside the
/// Markdown delimiters, so those always sit next to text and flank the way
/// CommonMark needs. Code is innermost because nothing can nest inside a
/// code span. Math is written as part of the text.
const _written = [
  Mark.underline,
  Mark.superscript,
  Mark.subscript,
  Mark.strong,
  Mark.emphasis,
  Mark.strikethrough,
  Mark.code,
];

const _opening = {
  Mark.underline: '<u>',
  Mark.superscript: '<sup>',
  Mark.subscript: '<sub>',
  Mark.strong: '**',
  Mark.emphasis: '*',
  Mark.strikethrough: '~~',
};

const _closing = {
  Mark.underline: '</u>',
  Mark.superscript: '</sup>',
  Mark.subscript: '</sub>',
  Mark.strong: '**',
  Mark.emphasis: '*',
  Mark.strikethrough: '~~',
};

/// Writes [spans] with a stack of open marks, so a mark shared by
/// neighboring spans stays open across them. Delimiters always sit next to
/// text, never whitespace, so they flank the way CommonMark needs.
String _inline(List<Span> spans, {bool breaks = true}) {
  final out = StringBuffer();
  // Open marks, outermost first; a link counts as one outermost entry.
  final open = <Object>[];
  // Where literal dollars are in `out`.
  final dollars = <int>{};
  // `\[` opens display math if there is a `\]` after it, which only code
  // and math hold as it is.
  final openBracket =
      spans.any(
        (span) =>
            (span.has(Mark.code) || span.has(Mark.math)) &&
            span.text.contains(r'\]'),
      )
      ? '&#91;'
      : r'\[';
  var pending = '';

  void close(Object entry) {
    out.write(switch (entry) {
      final Uri url => '](${_url(url)})',
      final Mark mark => _closing[mark]!,
      _ => '',
    });
  }

  void closeTo(int depth) {
    while (open.length > depth) {
      close(open.removeLast());
    }
  }

  final lineBreak = breaks ? '\\\n' : ' ';
  String lines(String text) => text.replaceAll('\n', lineBreak);

  for (final (index, span) in spans.indexed) {
    final isMath = span.has(Mark.math);
    final text = isMath ? trimTex(span.text) : span.text;
    final core = isMath ? text : text.trim();
    if (core.isEmpty) {
      pending += lines(text);
      continue;
    }
    final start = text.indexOf(core);
    final lead = lines(text.substring(0, start));
    final trail = lines(text.substring(start + core.length));
    final wanted = <Object>[
      ?span.link,
      for (final mark in _written)
        if (mark != Mark.code && span.marks.contains(mark)) mark,
    ];
    var keep = 0;
    while (keep < open.length &&
        keep < wanted.length &&
        open[keep] == wanted[keep]) {
      keep++;
    }
    closeTo(keep);
    out.write(pending + lead);
    pending = trail;
    for (final entry in wanted.skip(keep)) {
      open.add(entry);
      out.write(entry is Uri ? '[' : _opening[entry as Mark]);
    }
    if (isMath) {
      final next = index + 1 < spans.length ? spans[index + 1].text : '';
      out.write(_mathSpan(core.replaceAll('\n', ' '), next));
    } else if (span.has(Mark.code)) {
      out.write(_codeSpan(core.replaceAll('\n', ' ')));
    } else {
      final escaped = _bareUrls(
        span,
        lines(
          _escape(
            core,
            open: openBracket,
            close: span.link == null ? ']' : '&#93;',
          ),
        ),
      );
      dollars.addAll(
        r'$'.allMatches(escaped).map((match) => out.length + match.start),
      );
      out.write(escaped);
    }
  }
  closeTo(0);
  out.write(pending);
  return _escapeLineStarts(_escapeDollars('$out', dollars)).trim();
}

/// Inline math [tex], followed by the text [next].
String _mathSpan(String tex, String next) {
  final written = '\$$tex\$';
  final reads = !isDigit(next) && MathDelimiter.dollars.readsWhole(written);
  // A backtick before a dollar would end the other form; TeX does not mind
  // a space there.
  return reads ? written : '\$`${tex.replaceAll(r'`$', r'` $')}`\$';
}

/// [text] with a backslash before each of the literal [dollars] that would
/// open math.
String _escapeDollars(String text, Set<int> dollars) {
  final out = StringBuffer();
  var written = 0;
  for (final at in dollarsToEscape(text, dollars)) {
    out
      ..write(text.substring(written, at))
      ..write(r'\');
    written = at;
  }
  out.write(text.substring(written));
  return '$out';
}

/// The [written] text of [span], with bare URLs escaped where the delimiters
/// of its marks would become part of them.
String _bareUrls(Span span, String written) =>
    span.link == null || span.marks.isEmpty
    ? written
    : written.replaceAllMapped(_urlMark, (match) => '\\${match[0]}');

// The character that makes text a URL or an email address.
final _urlMark = RegExp(r'(?<=\w):(?=//)|(?<=www)\.|(?<=\w)@(?=\w)');

String _codeSpan(String text) {
  final longest = RegExp('`+')
      .allMatches(text)
      .fold(0, (max, match) => match[0]!.length > max ? match[0]!.length : max);
  final ticks = '`' * (longest + 1);
  final pad = text.startsWith('`') || text.endsWith('`') ? ' ' : '';
  return '$ticks$pad$text$pad$ticks';
}

final _special = RegExp(r'[\\`*_\[\]<>&~|]');

/// [text] with a backslash before what Markdown would read as markup, and
/// its brackets written as [open] and [close].
///
/// Only a link needs its closing brackets written another way, and `\]`
/// would not do, as it can close display math.
String _escape(String text, {String open = r'\[', String close = ']'}) =>
    text.replaceAllMapped(
      _special,
      (match) => switch (match[0]!) {
        '[' => open,
        ']' => close,
        final char => '\\$char',
      },
    );

final _lineStart = RegExp(r'^( {0,3})([#+\-=]|\d+(?=[.)]))', multiLine: true);

/// Escapes what would start a heading, list or setext underline at the
/// start of a line.
String _escapeLineStarts(String text) =>
    text.replaceAllMapped(_lineStart, (match) {
      final marker = match[2]!;
      return RegExp(r'^\d').hasMatch(marker)
          ? '${match[1]}$marker\\'
          : '${match[1]}\\$marker';
    });

/// A link destination. One with parentheses or spaces goes in angle
/// brackets, which keep it exactly.
String _url(Uri url) {
  final text = url.toString();
  return text.contains(RegExp(r'[\s()]')) ? '<$text>' : text;
}
