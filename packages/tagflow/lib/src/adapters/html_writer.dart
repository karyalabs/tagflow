import 'dart:convert';

import 'package:meta/meta.dart';
import 'package:tagflow/src/adapters/html.dart';
import 'package:tagflow/src/adapters/html_tag.dart';
import 'package:tagflow/src/model/blocks.dart';
import 'package:tagflow/src/model/document.dart';
import 'package:tagflow/src/model/span.dart';
import 'package:tagflow/src/policy/content_policy.dart';

/// A value of the `rel` attribute the [HtmlWriter] puts on links.
enum LinkRel {
  /// The opened page gets no handle on the page that opened it.
  noopener,

  /// The opened page is not told which page linked to it.
  noreferrer,

  /// Search engines should not follow the link or credit its target.
  nofollow,

  /// The link was written by users, such as in a comment.
  ugc,
}

/// Writes a [TagflowDocument] as clean, semantic HTML that `HtmlAdapter`
/// reads back to the same blocks.
///
/// Every text and attribute is escaped, and the document goes through
/// [policy] first, so a document built in code or decoded from JSON cannot
/// smuggle a `javascript:` link or a `data:` image into the output. The
/// output has no styles and no scripts; style it with the classes below.
///
/// **Math needs a safe typesetter.** The policy does not look inside TeX,
/// which can hold a link to any URL, such as `\href{javascript:...}{x}`. A
/// page that shows documents from others and typesets their math must
/// - with MathJax, load its safe extension (`loader: {load: ['ui/safe']}`),
///   which rejects `javascript:` and `data:` links but is off by default;
/// - with KaTeX, leave its `trust` option at the default of `false`.
///
/// - paragraphs and headings are `<p>` and `<h1>` to `<h6>`;
/// - lists are `<ul>` or `<ol start>`; a task list has the class
///   `contains-task-list`, and each task is an `<li class="task-list-item">`
///   that starts with a disabled checkbox;
/// - a quote is a `<blockquote>`;
/// - a callout is an `<aside class="callout callout-note">` (the tone's
///   name after `callout-`), starting with a `<p class="callout-title">`
///   when it has a title;
/// - a disclosure is a `<details>`, `open` when expanded, with a
///   `<summary>`;
/// - code is `<pre><code class="language-dart">`;
/// - inline math is a `<span class="math math-inline">\(...\)</span>` and
///   display math a `<div class="math math-display">\[...\]</div>`, which
///   MathJax and KaTeX's auto-render extension typeset;
/// - an image is an `<img>` with `src`, `alt`, `width` and `height`, in an
///   `<a>` when it has a link;
/// - a divider is an `<hr>`;
/// - a table has a `<thead>` for its header rows and a `<tbody>`; centered
///   and end-aligned cells get a `text-align` style;
/// - an embed is a `<div data-tagflow-embed="type">` around its children,
///   with its attributes as JSON in `data-tagflow-attributes`.
///
/// Ids a block got from its position (`b0`, `b2.1`) are not written, since
/// a reader derives them again; any other id becomes the element's `id`, so
/// anchors such as `#install` keep working. Text keeps its line breaks as
/// `<br>`, but runs of spaces collapse when HTML is read, as they do in a
/// browser.
@immutable
final class HtmlWriter {
  /// Creates a writer that applies [policy] and marks links with
  /// [linkRel].
  ///
  /// With [openLinksInNewTab], links get `target="_blank"` and always
  /// [LinkRel.noopener] and [LinkRel.noreferrer].
  const HtmlWriter({
    this.policy = const ContentPolicy(),
    this.openLinksInNewTab = false,
    this.linkRel = const {},
  });

  /// The policy the document goes through before it is written.
  final ContentPolicy policy;

  /// Whether links open in a new tab.
  final bool openLinksInNewTab;

  /// The `rel` values written on every link.
  final Set<LinkRel> linkRel;

  /// The HTML for [document], ending in a newline when not empty.
  String write(TagflowDocument document) =>
      _finish(_Writer(this).blocks(policy.apply(document).blocks));

  /// The HTML for [blocks], ending in a newline when not empty.
  ///
  /// Throws an [ArgumentError] when two blocks share an id.
  String writeBlocks(List<Block> blocks) =>
      write(TagflowDocument(blocks: blocks));

  String _finish(String html) => html.isEmpty ? '' : '$html\n';
}

final class _Writer {
  _Writer(HtmlWriter writer) : _linkAttributes = _linkAttributesOf(writer);

  /// The attributes after `href` on every link, already escaped.
  final String _linkAttributes;

  static String _linkAttributesOf(HtmlWriter writer) {
    final rel = {
      ...writer.linkRel,
      if (writer.openLinksInNewTab) ...[LinkRel.noopener, LinkRel.noreferrer],
    };
    final names = [
      for (final value in LinkRel.values)
        if (rel.contains(value)) value.name,
    ];
    return [
      if (writer.openLinksInNewTab) ' target="_blank"',
      if (names.isNotEmpty) ' rel="${names.join(' ')}"',
    ].join();
  }

  String blocks(List<Block> blocks) =>
      [for (final block in blocks) this.block(block)]
          .where((html) => html.isNotEmpty)
          .join('\n');

  String block(Block block) => switch (block) {
    ParagraphBlock(:final spans) =>
      spans.isEmpty ? '' : '<p${_id(block)}>${inline(spans)}</p>',
    HeadingBlock(:final level, :final spans) =>
      '<h$level${_id(block)}>${inline(spans)}</h$level>',
    ListBlock() => _list(block),
    ListItem() => _item(block),
    QuoteBlock(:final children) =>
      '<blockquote${_id(block)}>\n${blocks(children)}\n</blockquote>',
    CalloutBlock(:final tone, :final title, :final children) => [
      '<aside${_id(block)} class="callout callout-${tone.name}">',
      if (title.isNotEmpty) '<p class="callout-title">${inline(title)}</p>',
      if (children.isNotEmpty) blocks(children),
      '</aside>',
    ].join('\n'),
    DisclosureBlock(:final summary, :final children) => [
      '<details${_id(block)}${block.initiallyExpanded ? ' open' : ''}>',
      '<summary>${inline(summary)}</summary>',
      if (children.isNotEmpty) blocks(children),
      '</details>',
    ].join('\n'),
    CodeBlock(:final text, :final language) => [
      '<pre${_id(block)}><code',
      if (language != null && language.isNotEmpty)
        ' class="language-${_attribute(language)}"',
      // A trailing newline, as CommonMark writes it; readers drop one.
      '>${_text(text)}\n</code></pre>',
    ].join(),
    MathBlock(:final tex) =>
      '<div${_id(block)} class="math math-display">\\[${_text(tex)}\\]</div>',
    ImageBlock(
      :final url,
      :final alt,
      :final link,
      :final width,
      :final height,
    ) =>
      [
        if (link != null) _openLink(link),
        '<img${_id(block)} src="${_attribute('$url')}"',
        ' alt="${_attribute(alt)}"',
        if (width != null) ' width="${writePixels(width)}"',
        if (height != null) ' height="${writePixels(height)}"',
        '>',
        if (link != null) '</a>',
      ].join(),
    DividerBlock() => '<hr${_id(block)}>',
    TableBlock() => _table(block),
    EmbedBlock(:final type, :final attributes, :final children) => [
      '<div${_id(block)} data-tagflow-embed="${_attribute(type)}"',
      if (attributes.isNotEmpty)
        ' data-tagflow-attributes="${_attribute(jsonEncode(attributes))}"',
      '>',
      if (children.isNotEmpty) '\n${blocks(children)}\n',
      '</div>',
    ].join(),
  };

  String _list(ListBlock list) {
    final tag = list.ordered ? 'ol' : 'ul';
    final tasks = list.items.any((item) => item.checked != null);
    return [
      '<$tag${_id(list)}',
      if (list.ordered && list.start != 1) ' start="${list.start}"',
      if (tasks) ' class="contains-task-list"',
      '>\n',
      [for (final item in list.items) _item(item)].join('\n'),
      '\n</$tag>',
    ].join();
  }

  String _item(ListItem item) {
    final checked = item.checked;
    final box = switch (checked) {
      true => '<input type="checkbox" disabled checked> ',
      false => '<input type="checkbox" disabled> ',
      null => '',
    };
    return [
      '<li${_id(item)}',
      if (checked != null) ' class="task-list-item"',
      '>$box${_flow(item.children)}</li>',
    ].join();
  }

  String _table(TableBlock table) {
    String row(List<TableCell> cells, String tag) => [
      '<tr>',
      for (final (index, cell) in cells.indexed)
        '<$tag${_align(table.columns[index])}>${_flow(cell.children)}</$tag>',
      '</tr>',
    ].join();

    final head = table.rows.take(table.headerRows);
    final body = table.rows.skip(table.headerRows);
    return [
      '<table${_id(table)}>',
      if (head.isNotEmpty) ...[
        '<thead>',
        for (final cells in head) row(cells, 'th'),
        '</thead>',
      ],
      if (body.isNotEmpty) ...[
        '<tbody>',
        for (final cells in body) row(cells, 'td'),
        '</tbody>',
      ],
      '</table>',
    ].join('\n');
  }

  /// The content of a list item or table cell: a lone paragraph is written
  /// as bare text, the way tight lists and simple cells usually look.
  String _flow(List<Block> children) {
    if (children case [ParagraphBlock(:final id, :final spans)]
        when _isGenerated(id)) {
      return inline(spans);
    }
    return children.isEmpty ? '' : '\n${blocks(children)}\n';
  }

  /// Writes [spans] with a stack of open elements, so a mark shared by
  /// neighboring spans stays one element across them.
  String inline(List<Span> spans) {
    final out = StringBuffer();
    // Open elements, outermost first; a link counts as one entry.
    final open = <Object>[];

    for (final span in spans) {
      final wanted = <Object>[
        ?span.link,
        for (final mark in _markOrder)
          if (span.has(mark) && !(mark == Mark.code && span.has(Mark.math)))
            mark,
      ];
      var keep = 0;
      while (keep < open.length &&
          keep < wanted.length &&
          open[keep] == wanted[keep]) {
        keep++;
      }
      while (open.length > keep) {
        out.write(_close(open.removeLast()));
      }
      for (final entry in wanted.skip(keep)) {
        open.add(entry);
        out.write(switch (entry) {
          final Uri url => _openLink(url),
          _ => '<${_markTags[entry]}>',
        });
      }
      out.write(
        span.has(Mark.math)
            ? '<span class="math math-inline">\\(${_text(span.text)}\\)</span>'
            : _text(span.text).replaceAll('\n', '<br>'),
      );
    }
    while (open.isNotEmpty) {
      out.write(_close(open.removeLast()));
    }
    return out.toString();
  }

  String _openLink(Uri url) =>
      '<a href="${_attribute('$url')}"$_linkAttributes>';

  static String _close(Object entry) =>
      entry is Uri ? '</a>' : '</${_markTags[entry]}>';
}

/// The marks in the order their elements nest, outermost first. Code is
/// innermost, as a code span holds only text. Math is written as part of
/// the text.
const _markOrder = [
  Mark.strong,
  Mark.emphasis,
  Mark.underline,
  Mark.strikethrough,
  Mark.superscript,
  Mark.subscript,
  Mark.code,
];

const _markTags = {
  Mark.strong: 'strong',
  Mark.emphasis: 'em',
  Mark.underline: 'u',
  Mark.strikethrough: 's',
  Mark.superscript: 'sup',
  Mark.subscript: 'sub',
  Mark.code: 'code',
};

bool _isGenerated(String id) => generatedBlockId.hasMatch(id);

String _id(Block block) =>
    _isGenerated(block.id) ? '' : ' id="${_attribute(block.id)}"';

String _align(ColumnAlignment alignment) => switch (alignment) {
  ColumnAlignment.start => '',
  ColumnAlignment.center => ' style="text-align: center"',
  ColumnAlignment.end => ' style="text-align: end"',
};

String _text(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

String _attribute(String text) =>
    _text(text).replaceAll('"', '&quot;').replaceAll("'", '&#39;');
