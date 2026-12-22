import 'package:meta/meta.dart';
import 'package:tagflow/src/model/blocks.dart';
import 'package:tagflow/src/model/document.dart';
import 'package:tagflow/src/model/span.dart';

/// Writes a [TagflowDocument] as readable plain text, for copy and share,
/// notifications, search indexes and model context.
///
/// Blocks are separated by a blank line and keep the shape a reader
/// expects:
///
/// - headings and paragraphs are their text;
/// - list items start with `- ` or their number, and tasks with `[x] ` or
///   `[ ] `; nested lists are indented;
/// - quotes and callouts start each line with `> `, and a callout starts
///   with its title or its tone (`Warning`);
/// - a disclosure is its summary followed by all of its content;
/// - code is written as it is, and math as its TeX source;
/// - an image is its alt text, and a decorative image is left out;
/// - a divider is `---`;
/// - a table is one line per row, with cells separated by tabs;
/// - an embed is the text of its children.
///
/// Marks are dropped. A link is its text, followed by its URL in
/// parentheses with [includeLinkUrls] unless the text already says it. A
/// linked image is written the same way, and is only the URL when it has no
/// alt text.
@immutable
final class PlainTextWriter {
  /// Creates a writer.
  const PlainTextWriter({this.includeLinkUrls = false});

  /// Whether a link is followed by its URL, as in `docs (https://a.dev)`.
  final bool includeLinkUrls;

  /// The text of [document], without a trailing newline.
  String write(TagflowDocument document) => writeBlocks(document.blocks);

  /// The text of [blocks], without a trailing newline.
  String writeBlocks(List<Block> blocks) => _blocks(blocks, '\n\n');

  /// The text of [spans], with link URLs when [includeLinkUrls] is set.
  String writeSpans(List<Span> spans) {
    if (!includeLinkUrls) return plainText(spans);
    final out = StringBuffer();
    var index = 0;
    while (index < spans.length) {
      final link = spans[index].link;
      final run = StringBuffer();
      while (index < spans.length && spans[index].link == link) {
        run.write(spans[index++].text);
      }
      out.write(_linked('$run', link));
    }
    return out.toString();
  }

  /// [text] with the URL of its [link] when it is wanted and not there yet.
  String _linked(String text, Uri? link) {
    if (!includeLinkUrls || link == null || _saysUrl(text, link)) return text;
    return text.isEmpty ? '$link' : '$text ($link)';
  }

  String _blocks(List<Block> blocks, String separator) =>
      [for (final block in blocks) _block(block)]
          .where((text) => text.isNotEmpty)
          .join(separator);

  String _block(Block block) => switch (block) {
    ParagraphBlock(:final spans) ||
    HeadingBlock(:final spans) => writeSpans(spans).trim(),
    ListBlock() => _list(block),
    ListItem(:final children) => _blocks(children, '\n'),
    QuoteBlock(:final children) => _quote(writeBlocks(children)),
    CalloutBlock(:final tone, :final title, :final children) => _quote(
      [
        if (title.isEmpty) _toneName(tone) else writeSpans(title).trim(),
        writeBlocks(children),
      ].where((text) => text.isNotEmpty).join('\n'),
    ),
    DisclosureBlock(:final summary, :final children) => [
      writeSpans(summary).trim(),
      writeBlocks(children),
    ].where((text) => text.isNotEmpty).join('\n\n'),
    CodeBlock(:final text) => text,
    MathBlock(:final tex) => tex,
    ImageBlock(:final alt, :final link) => _linked(alt.trim(), link),
    DividerBlock() => '---',
    TableBlock(:final rows) => [
      for (final row in rows)
        [
          for (final cell in row)
            _blocks(cell.children, ' ').replaceAll(RegExp(r'\s+'), ' '),
        ].join('\t'),
    ].join('\n'),
    EmbedBlock(:final children) => writeBlocks(children),
  };

  String _list(ListBlock list) => [
    for (final (index, item) in list.items.indexed)
      _indent(
        list.ordered ? '${list.start + index}. ' : '- ',
        [
          switch (item.checked) {
            true => '[x] ',
            false => '[ ] ',
            null => '',
          },
          _block(item),
        ].join(),
      ),
  ].join('\n');
}

/// [text] after [marker], with its later lines indented by the marker's
/// width.
String _indent(String marker, String text) {
  final pad = ' ' * marker.length;
  final lines = text.split('\n');
  return [
    '$marker${lines.first}'.trimRight(),
    for (final line in lines.skip(1))
      if (line.isEmpty) '' else '$pad$line',
  ].join('\n');
}

String _quote(String text) => [
  for (final line in text.split('\n'))
    if (line.isEmpty) '>' else '> $line',
].join('\n');

String _toneName(CalloutTone tone) =>
    '${tone.name[0].toUpperCase()}${tone.name.substring(1)}';

/// Whether link [text] already shows [url], as an autolink does.
bool _saysUrl(String text, Uri url) {
  final shown = text.trim();
  final full = '$url';
  return shown == full ||
      (url.scheme == 'mailto' && shown == url.path) ||
      full.replaceFirst(RegExp('^[a-z]+://'), '') == shown;
}
