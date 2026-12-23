import 'package:collection/collection.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:meta/meta.dart';
import 'package:tagflow/src/adapters/html_tag.dart';
import 'package:tagflow/src/adapters/inline_memory.dart';
import 'package:tagflow/src/adapters/markdown_source.dart';
import 'package:tagflow/src/adapters/math.dart';
import 'package:tagflow/src/model/blocks.dart';
import 'package:tagflow/src/model/document.dart';
import 'package:tagflow/src/model/span.dart';
import 'package:tagflow/src/policy/content_policy.dart';

// Synthetic tags that keep raw HTML apart from Markdown text in the parsed
// tree. They never reach the document.
const _rawInlineTag = 'x-tagflow-raw-html';
const _rawBlockTag = 'x-tagflow-raw-html-block';

// A `<details>` element folded together from the raw HTML blocks that open
// and close it and the Markdown blocks between them.
const _detailsTag = 'x-tagflow-details';

// The box of a task with nothing after it. Its content is the source, for
// where it turns out to be text.
const _emptyTaskTag = 'x-tagflow-empty-task';

/// Inline HTML tags read as marks. Any other inline tag is dropped and the
/// text around it kept.
const _htmlMarks = {
  'b': Mark.strong,
  'strong': Mark.strong,
  'i': Mark.emphasis,
  'em': Mark.emphasis,
  'u': Mark.underline,
  'ins': Mark.underline,
  's': Mark.strikethrough,
  'del': Mark.strikethrough,
  'strike': Mark.strikethrough,
  'code': Mark.code,
  'kbd': Mark.code,
  'sup': Mark.superscript,
  'sub': Mark.subscript,
};

const _blockTags = {
  'p',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'ul',
  'ol',
  'blockquote',
  'pre',
  'hr',
  'table',
  'div',
  'section',
  _rawBlockTag,
  _detailsTag,
  mathBlockTag,
};

const _headingLevels = {'h1': 1, 'h2': 2, 'h3': 3, 'h4': 4, 'h5': 5, 'h6': 6};

const _tones = {
  'note': CalloutTone.note,
  'tip': CalloutTone.tip,
  'important': CalloutTone.important,
  'warning': CalloutTone.warning,
  'caution': CalloutTone.caution,
};

/// Converts GitHub-flavored Markdown into a [TagflowDocument].
///
/// Supports headings, paragraphs, emphasis, strong, strikethrough, inline
/// code, links and autolinks, hard line breaks, ordered and unordered
/// lists, task lists (also a `- [ ]` that has no text and no space after it),
/// block quotes, GitHub alerts (as [CalloutBlock]s),
/// fenced and indented code, thematic breaks, images, tables and
/// footnotes. An image inside a paragraph or heading becomes its own
/// [ImageBlock] and splits the text around it, so the badges at the top of a
/// README are one image each. An image inside a link has it as its
/// [ImageBlock.link].
///
/// Footnote references become superscript numbers, and the definitions an
/// ordered list at the end of the document.
///
/// Math is read as TeX unless [math] is off, with nothing inside it taken
/// for Markdown:
///
/// - `$...$`, `` $`...`$ `` and `\(...\)` become spans with [Mark.math];
/// - `$$...$$`, `\[...\]` and fenced code in the language `math` become a
///   [MathBlock], which splits the paragraph around it as an image does. In
///   a heading they become a span.
///
/// Delimiters that text uses for other things need math between them:
///
/// - `$...$` is math only with no space just inside the dollars, no ASCII
///   letter, digit or `{` right after them and brackets that pair up, so
///   `$5 and $10`, `5$-10$`, `$HOME/bin:$PATH`, `$(pwd)/$(id)` and
///   `$AAPL/$TSLA` stay text, as does `\$`. The endings `th`, `st`, `nd`,
///   `rd` and `s` may follow, as in `$n$th` and "the `$x_i$s", and so may
///   anything else, as in `$x$-axis`;
/// - `\(...\)` and `\[...\]` are also escaped brackets, which many converters
///   write for all of them, as in `\[note 1\]` and `\(see below\)`. They are
///   math with a sign of TeX: a command (`\frac`), a `^` or `_` (`x^2`), or,
///   without words, an operator between operands (`x = 5`) or plain brackets
///   (`f(x)`). A `\(...\)` that does not tell, such as `\(2n\)`, goes by the
///   last one before it in the paragraph that did; without one, a single
///   letter is math and anything else keeps its brackets. A `\[...\]` on a line
///   of its own may also be a letter or have words around the operator, as in
///   `\[ PV = nRT \]`, and one whose `\[` has a line of its own is always math.
///
/// Raw HTML is read where Markdown authors and models commonly use it:
///
/// - `<details>` and `<summary>` become a [DisclosureBlock], with the
///   Markdown between the opening and closing tags as its content;
/// - inline `<b>`, `<i>`, `<u>`, `<s>`, `<sup>`, `<sub>`, `<kbd>` and their
///   synonyms become marks, `<br>` a line break, `<a href>` a link and
///   `<img src>` an image with its `width` and `height` in pixels, all under
///   the policy;
/// - the images in a block of other HTML, such as the
///   `<p align="center"><a href="..."><img ...></a></p>` at the top of a
///   README, are kept with their links, and the rest of the block is dropped.
///
/// Other raw HTML is dropped, keeping the text between inline tags, or kept
/// as a [ContentPolicy.placeholder] with source `html` for a block. A tag
/// whose name is no HTML element, as in `List<int>`, is text, and so is one
/// written like a type, as in `Set<Object>`, `List<A>` and `<Button>`. Tags in
/// small letters or capitals, such as `<br>` and `<BR>`, are HTML.
///
/// Every link and image URL goes through [policy]: a rejected link keeps its
/// text or image, and a rejected image becomes a placeholder or disappears,
/// except that in a heading its description stays. The policy's `maxDepth`
/// and `maxBlocks` limits apply too.
///
/// Ids are deterministic: the top-level block made from the n-th Markdown
/// block is `b<n>`, and nested blocks extend their parent's id (`b2.0`,
/// `b2.0.1`). Appending text therefore never changes the ids of earlier
/// blocks, which is what `MarkdownStream` relies on.
@immutable
final class MarkdownAdapter {
  /// Creates a Markdown adapter that applies [policy] and reads [math].
  const MarkdownAdapter({
    this.policy = const ContentPolicy(),
    this.math = true,
  });

  /// The policy applied to links, images, raw HTML and document size.
  final ContentPolicy policy;

  /// Whether TeX between math delimiters becomes math.
  ///
  /// Turn it off for text that was not written with math in mind and is
  /// full of dollars, such as product copy from a CMS.
  final bool math;

  /// Parses [markdown] into a document at revision 0.
  TagflowDocument parse(String markdown) => TagflowDocument(
    blocks: [for (final group in parseMarkdownBlocks(this, markdown)) ...group],
  );
}

/// The blocks made from each top-level Markdown block of [markdown], as if
/// it started at Markdown block [firstIndex] of a larger text whose earlier
/// blocks already used [usedBlocks] of the policy's block budget.
///
/// Entry `i` holds the blocks for Markdown block `firstIndex + i`; it is
/// empty when the policy dropped that block. When [markdown] starts with a
/// list, its items are numbered from [firstItem]. Used by `MarkdownStream` to
/// re-parse only the open tail of a stream, with [memory] of what it read
/// there before. `MarkdownFile` passes a [recorder] to learn where every
/// block is.
@internal
List<List<Block>> parseMarkdownBlocks(
  MarkdownAdapter adapter,
  String markdown, {
  int firstIndex = 0,
  int firstItem = 0,
  int usedBlocks = 0,
  InlineMemory? memory,
  MarkdownRecorder? recorder,
}) {
  final builder = _Builder(adapter, usedBlocks, recorder)
    ..openList = 'b$firstIndex'
    ..firstItem = firstItem;
  final document = builder.document();
  final nodes = (memory?.wrap(document) ?? document).parse(markdown);
  final blocks = [
    for (final (index, group) in builder.fold(_blockNodes(nodes)).indexed)
      List<Block>.unmodifiable([
        // An HTML block that holds several elements numbers them.
        for (final (part, node) in group.indexed)
          ...builder.child(
            node,
            null,
            group.length == 1
                ? 'b${firstIndex + index}'
                : 'b${firstIndex + index}.$part',
            1,
          ),
      ]),
  ];
  recorder?.isCutOff = builder.used >= adapter.policy.maxBlocks;
  return blocks;
}

md.Document _document({required bool math}) => md.Document(
  extensionSet: md.ExtensionSet.gitHubFlavored,
  blockSyntaxes: [
    if (math)
      for (final delimiter in MathDelimiter.values)
        if (delimiter.isDisplay) MathBlockSyntax(delimiter),
    const md.AlertBlockSyntax(),
    const _RawHtmlBlockSyntax(),
  ],
  inlineSyntaxes: [
    // Before everything else, so that TeX is never read as Markdown.
    if (math) ...inlineMathSyntaxes(),
    _CodeSpanSyntax(),
    _ReferenceSyntax(),
    _RawInlineHtmlSyntax(),
    _ImageSyntax(),
    _EmptyTaskSyntax(),
  ],
  encodeHtml: false,
);

/// Folds the raw HTML blocks that open and close a `<details>` element,
/// and the nodes between them, into one [_detailsTag] element.
///
/// CommonMark ends an HTML block at a blank line, so the Markdown inside a
/// `<details>` arrives as sibling blocks between an opening and a closing
/// HTML block. The result has one group per entry of [nodes], holding what
/// that node adds at this level: nothing when it moved into an open
/// details element, and more than one node when an HTML block holds more
/// than one element. A `<details>` that is never closed runs to the end, as
/// in a browser. [read] is the document for the Markdown between two offsets
/// of an HTML block.
List<List<md.Node>> _foldDetails(
  List<md.Node> nodes,
  md.Document Function(md.Element html, int start, int end) read,
  MarkdownRecorder? recorder,
) {
  if (!nodes.any(_hasDetails)) {
    return [
      for (final node in nodes) [node],
    ];
  }
  final groups = <List<md.Node>>[];
  final open = <md.Element>[];
  var last = nodes.first;
  for (final node in nodes) {
    final group = <md.Node>[];
    groups.add(group);

    // Adds to the innermost open details, or to this level.
    void add(md.Node node) => (open.lastOrNull?.children ?? group).add(node);

    if (node is md.Element && node.tag == 'section') {
      // The footnotes of the document, even after an unclosed element.
      group.add(node);
      break;
    }
    last = node;
    if (!_hasDetails(node)) {
      add(node);
      continue;
    }
    final html = (node as md.Element).attributes['html']!;

    // Adds the Markdown in a piece of the raw HTML block.
    void addMarkdown(int start, int end) {
      final markdown = html.substring(start, end);
      if (markdown.trim().isEmpty) return;
      _blockNodes(read(node, start, end).parse(markdown)).forEach(add);
    }

    final tags = HtmlTag.allIn(html).toList();
    final lastSummaryEnd = tags.lastIndexWhere(
      (tag) => tag.name == 'summary' && tag.isClosing,
    );
    var rest = 0;
    for (var i = 0; i < tags.length; i++) {
      final tag = tags[i];
      if (tag.name != 'details') continue;
      addMarkdown(rest, tag.start);
      rest = tag.end;
      if (tag.isClosing) {
        // A stray closing tag closes nothing.
        if (open.isNotEmpty) {
          final details = open.removeLast();
          recorder?.close(details, node);
        }
        continue;
      }
      final details = md.Element(_detailsTag, [])
        ..attributes['open'] = '${tag.attributes.containsKey('open')}';
      final summary = i + 1 < lastSummaryEnd ? tags[i + 1] : null;
      if (summary != null &&
          summary.name == 'summary' &&
          !summary.isClosing &&
          html.substring(rest, summary.start).trim().isEmpty) {
        // A tag inside a summary, even one of details, is part of it.
        i += 2;
        while (tags[i].name != 'summary' || !tags[i].isClosing) {
          i++;
        }
        details.attributes['summary'] = html.substring(
          summary.end,
          tags[i].start,
        );
        rest = tags[i].end;
      }
      // Added while open, so an unclosed element still shows.
      add(details);
      open.add(details);
      recorder?.open(details, node);
    }
    addMarkdown(rest, html.length);
  }
  for (final details in open) {
    recorder?.close(details, last);
  }
  return groups;
}

bool _hasDetails(md.Node node) =>
    node is md.Element &&
    node.tag == _rawBlockTag &&
    HtmlTag.allIn(node.attributes['html']!).any((tag) => tag.name == 'details');

/// Groups loose inline nodes (as in a tight list item) into paragraphs so
/// that every entry is one block-level node.
List<md.Node> _blockNodes(List<md.Node> nodes) {
  final result = <md.Node>[];
  List<md.Node>? inline;
  for (final node in nodes) {
    if (node is md.Element && _blockTags.contains(node.tag)) {
      inline = null;
      result.add(node);
    } else if (node is md.Text && node.text.trim().isEmpty && inline == null) {
      continue;
    } else {
      if (inline == null) {
        inline = [];
        result.add(md.Element('p', inline));
      }
      inline.add(node);
    }
  }
  return result;
}

final class _Builder {
  _Builder(this.adapter, this.used, this.recorder);

  final MarkdownAdapter adapter;
  int used;

  /// Learns which node each block is made from.
  final MarkdownRecorder? recorder;

  /// The id of the list whose items are numbered from [firstItem].
  String? openList;
  int firstItem = 0;

  ContentPolicy get policy => adapter.policy;

  md.Document document([md.Element? html, int start = 0, int end = 0]) {
    final document = _document(math: adapter.math);
    return recorder?.document(document, html: html, start: start, end: end) ??
        document;
  }

  List<List<md.Node>> fold(List<md.Node> nodes) =>
      _foldDetails(nodes, document, recorder);

  /// Whether a block at [depth] fits the policy limits. Counts it when so.
  bool _admit(int depth) {
    if (used >= policy.maxBlocks || depth > policy.maxDepth) return false;
    used++;
    return true;
  }

  List<Block> _rejected(String id, int depth) {
    if (used >= policy.maxBlocks) return const [];
    final placeholder = policy.placeholder(id: id, source: 'depth');
    if (placeholder == null) return const [];
    used++;
    return [placeholder];
  }

  List<Block> _children(List<md.Node> nodes, String id, int depth) => [
    for (final (index, node) in fold(_blockNodes(nodes)).flattened.indexed)
      ...child(node, id, '$id.$index', depth + 1),
  ];

  /// The blocks of [node], a child of the block [parent] or of the document.
  List<Block> child(md.Node node, String? parent, String id, int depth) {
    recorder?.place(parent, id, node);
    return block(node, id, depth);
  }

  List<Block> block(md.Node node, String id, int depth) {
    if (node is! md.Element) return const [];
    final tag = node.tag;
    if (tag == 'p') return _textBlocks(node.children ?? const [], id, depth);
    if (tag == 'section') {
      // Footnote definitions: the section holds their ordered list.
      final list = node.children?.whereType<md.Element>().firstOrNull;
      return list == null ? const [] : block(list, id, depth);
    }
    if (tag == _rawBlockTag) {
      final tags = HtmlTag.allIn(node.attributes['html']!);
      if (tags.any((tag) => tag.name == 'img' && !tag.isClosing)) {
        return _textBlocks(
          [
            for (final tag in tags)
              if (tag.name == 'img' || tag.name == 'a') _rawInline(tag.source),
          ],
          id,
          depth,
        );
      }
      if (!_admit(depth)) return _rejected(id, depth);
      final placeholder = policy.placeholder(id: id, source: 'html');
      return placeholder == null ? const [] : [placeholder];
    }
    final children = node.children ?? const <md.Node>[];
    if (_headingLevels[tag] case final level?) {
      return _textBlocks(children, id, depth, headingLevel: level);
    }
    if (!_admit(depth)) return _rejected(id, depth);
    return switch (tag) {
      'ul' || 'ol' => [
        ListBlock(
          id: id,
          ordered: tag == 'ol',
          start: int.tryParse(node.attributes['start'] ?? '') ?? 1,
          items: [
            for (final (index, item)
                in children
                    .whereType<md.Element>()
                    // The way back from a footnote that ends with a list.
                    .where((item) => item.tag == 'li')
                    .indexed)
              ?_item(
                item,
                '$id.${id == openList ? index + firstItem : index}',
                depth + 1,
              ),
          ],
        ),
      ],
      'blockquote' => [
        QuoteBlock(id: id, children: _children(children, id, depth)),
      ],
      'div' => [_callout(node, id, depth)],
      _detailsTag => [_details(node, id, depth)],
      'pre' => [_code(node, id)],
      mathBlockTag => [MathBlock(id: id, tex: node.attributes[mathTex]!)],
      'hr' => [DividerBlock(id: id)],
      'table' => [_table(node, id, depth)],
      _ => const [],
    };
  }

  ListItem? _item(md.Element node, String id, int depth) {
    if (!_admit(depth)) return null;
    var children = node.children ?? const <md.Node>[];
    final first = children.firstOrNull;
    var checked = _checkbox(first);
    if (checked != null) {
      children = children.skip(1).toList();
    } else if (first is md.Element && first.tag == 'p') {
      // Loose task lists wrap the checkbox in the first paragraph.
      final inner = first.children ?? const <md.Node>[];
      checked = _checkbox(inner.firstOrNull);
      if (checked != null) {
        children = [
          if (inner.length > 1) md.Element('p', inner.skip(1).toList()),
          ...children.skip(1),
        ];
      }
    }
    return ListItem(
      id: id,
      checked: checked,
      children: _children(children, id, depth),
    );
  }

  CalloutBlock _callout(md.Element node, String id, int depth) {
    final classes = (node.attributes['class'] ?? '').split(' ');
    final tone = classes
        .map((name) => _tones[name.replaceFirst('markdown-alert-', '')])
        .nonNulls
        .firstOrNull;
    // The first child is the title paragraph the alert syntax adds.
    final content = (node.children ?? const <md.Node>[]).skip(1).toList();
    return CalloutBlock(
      id: id,
      tone: tone ?? CalloutTone.note,
      children: _children(content, id, depth),
    );
  }

  DisclosureBlock _details(md.Element node, String id, int depth) {
    final summary = node.attributes['summary'];
    final spans = summary == null
        ? const <Span>[]
        : _spans(document().parseInline(summary.trim()));
    return DisclosureBlock(
      id: id,
      // Browsers show "Details" when there is no summary.
      summary: spans.isEmpty ? [Span('Details')] : spans,
      initiallyExpanded: node.attributes['open'] == 'true',
      children: _children(node.children ?? const [], id, depth),
    );
  }

  Block _code(md.Element node, String id) {
    final code = node.children?.whereType<md.Element>().firstOrNull;
    var text = (code ?? node).textContent;
    if (text.endsWith('\n')) text = text.substring(0, text.length - 1);
    final language = (code?.attributes['class'] ?? '')
        .split(' ')
        .where((name) => name.startsWith('language-'))
        .map((name) => name.substring('language-'.length))
        .where((name) => name.isNotEmpty)
        .firstOrNull;
    return adapter.math && language == 'math'
        ? MathBlock(id: id, tex: trimTex(text))
        : CodeBlock(id: id, text: text, language: language);
  }

  TableBlock _table(md.Element node, String id, int depth) {
    var headerRows = 0;
    final rows = <md.Element>[];
    for (final section in node.children ?? const <md.Node>[]) {
      if (section is! md.Element) continue;
      final sectionRows = section.tag == 'tr'
          ? [section]
          : section.children?.whereType<md.Element>() ?? const [];
      rows.addAll(sectionRows);
      if (section.tag == 'thead') headerRows += sectionRows.length;
    }
    final header = rows.firstOrNull?.children?.whereType<md.Element>();
    final columns = [
      for (final cell in header ?? const <md.Element>[]) _alignment(cell),
    ];
    return TableBlock(
      id: id,
      columns: columns,
      headerRows: headerRows,
      rows: [
        for (final (r, row) in rows.indexed)
          _row(row, columns.length, '$id.$r', depth + 1),
      ],
    );
  }

  List<TableCell> _row(md.Element row, int columns, String id, int depth) {
    final cells = [...?row.children?.whereType<md.Element>()];
    return [
      for (var c = 0; c < columns; c++)
        TableCell(
          children: _textBlocks(
            cells.elementAtOrNull(c)?.children ?? const [],
            '$id.$c',
            depth,
            firstId: '$id.$c.0',
          ),
        ),
    ];
  }

  /// A paragraph of [nodes], or a heading with a [headingLevel], split around
  /// any images and display math in it. The first piece takes [firstId], or
  /// [id] without one; later pieces extend [id] (`$id.1`, `$id.2`, ...).
  ///
  /// In a heading, display math stays in the text, and so does the
  /// description of an image that the policy rejects.
  List<Block> _textBlocks(
    List<md.Node> nodes,
    String id,
    int depth, {
    String? firstId,
    int? headingLevel,
  }) {
    final pieces = <Block? Function(String id)>[];
    final buffer = _SpanBuffer();
    void addText(List<Span> spans) => pieces.add(
      (id) => headingLevel == null
          ? ParagraphBlock(id: id, spans: spans)
          : HeadingBlock(id: id, level: headingLevel, spans: spans),
    );
    void flush() {
      final taken = buffer.take();
      if (taken.any((span) => span.text.trim().isNotEmpty)) {
        addText(_trim(taken));
      }
    }

    void addBlock(Block? Function(String id) build) {
      flush();
      pieces.add(build);
    }

    _inline(
      nodes,
      const {},
      null,
      buffer,
      onImage: (node, link) {
        final url = policy.image(node.attributes['src'] ?? '');
        if (url == null && headingLevel != null) return false;
        addBlock((id) => _image(node, url, link, id));
        return true;
      },
      onMath: headingLevel == null
          ? (tex) => addBlock((id) => MathBlock(id: id, tex: tex))
          : null,
    );
    flush();
    if (pieces.isEmpty && headingLevel != null) addText(const []);

    final blocks = <Block>[];
    for (final (index, build) in pieces.indexed) {
      final pieceId = index == 0 ? firstId ?? id : '$id.$index';
      if (!_admit(depth)) {
        blocks.addAll(_rejected(pieceId, depth));
      } else if (build(pieceId) case final block?) {
        blocks.add(block);
      }
    }
    return blocks;
  }

  Block? _image(md.Element node, Uri? url, Uri? link, String id) {
    if (url == null) return policy.placeholder(id: id, source: 'image');
    return ImageBlock(
      id: id,
      url: url,
      alt: node.attributes['alt'] ?? '',
      link: link,
      width: readPixels(node.attributes['width']),
      height: readPixels(node.attributes['height']),
    );
  }

  List<Span> _spans(List<md.Node> nodes) {
    final spans = _SpanBuffer();
    _inline(nodes, const {}, null, spans);
    return _trim(spans.take());
  }

  /// Adds the text of [nodes] to [out].
  ///
  /// Images and display math go to [onImage], with the link around them, and
  /// [onMath]. An image is its alt text when [onImage] is null or returns
  /// false, and display math is a span when [onMath] is null.
  void _inline(
    List<md.Node> nodes,
    Set<Mark> marks,
    Uri? link,
    _SpanBuffer out, {
    bool Function(md.Element image, Uri? link)? onImage,
    void Function(String tex)? onMath,
  }) {
    // Marks and a link opened by raw HTML tags among [nodes], which apply
    // to the siblings up to the closing tag. A link ends the one before it.
    final htmlMarks = <(String, Mark)>[];
    ({Uri? url})? htmlLink;
    var current = marks;
    var target = link;
    // Open raw `script` and `style` tags, whose content is never shown.
    var hidden = 0;
    void restyle() {
      current = {...marks, for (final (_, mark) in htmlMarks) mark};
      target = htmlLink == null ? link : htmlLink.url;
    }

    void add(String text) {
      if (hidden == 0) out.add(text, current, target);
    }

    void image(md.Element node) {
      if (onImage == null || !onImage(node, target)) {
        add(node.attributes['alt'] ?? '');
      }
    }

    for (final node in nodes) {
      if (node is md.Text) {
        add(node.text.replaceAll('\n', ' '));
        continue;
      }
      if (node is! md.Element) continue;
      final children = node.children ?? const <md.Node>[];
      void nest(Set<Mark> extra, [Uri? to]) => _inline(
        children,
        {...current, ...extra},
        to ?? target,
        out,
        onImage: onImage,
        onMath: onMath,
      );
      final classes = node.attributes['class'] ?? '';
      switch (node.tag) {
        case 'br':
          add('\n');
        case 'img':
          image(node);
        case mathTag:
          final tex = node.attributes[mathTex]!;
          if (hidden > 0) break;
          if (onMath != null && node.attributes.containsKey(mathDisplay)) {
            onMath(tex);
          } else {
            // As in a code span, a line break in the source is a space.
            out.addMath(tex.replaceAll('\n', ' '), current, target);
          }
        case 'input':
          // Task checkboxes are read from the list item.
          break;
        case _rawInlineTag:
          final tag = HtmlTag.readAt(node.attributes['html']!, 0);
          if (tag == null) break;
          final HtmlTag(:name, isClosing: closing) = tag;
          switch (name) {
            case 'script' || 'style':
              if (!closing) {
                hidden++;
              } else if (hidden > 0) {
                hidden--;
              }
            case 'br' when !closing:
              add('\n');
            case 'img' when !closing:
              image(_imageNode(tag));
            case 'a' when closing:
              htmlLink = null;
            case 'a':
              // A rejected link keeps its text.
              final href = tag.attributes['href'];
              htmlLink = (url: href == null ? null : policy.link(href));
            case _ when _htmlMarks.containsKey(name):
              if (!closing) {
                // Tags nobody closes must not slow down the rest.
                if (htmlMarks.length < policy.maxDepth) {
                  htmlMarks.add((name, _htmlMarks[name]!));
                }
              } else if (htmlMarks.lastIndexWhere((open) => open.$1 == name)
                  case final index when index >= 0) {
                htmlMarks.removeAt(index);
              }
          }
          restyle();
        case 'code':
          _inline(children, {...current, Mark.code}, target, out);
        case 'strong':
          nest(const {Mark.strong});
        case 'em':
          nest(const {Mark.emphasis});
        case 'del':
          nest(const {Mark.strikethrough});
        case 'sup' when classes.contains('footnote-ref'):
          // A footnote reference: its number, without the link to an
          // anchor the document does not have.
          _inline(
            [md.Text(node.textContent)],
            {...current, Mark.superscript},
            null,
            out,
          );
        case 'sup':
          nest(const {Mark.superscript});
        case 'sub':
          nest(const {Mark.subscript});
        case 'a' when classes.contains('footnote-backref'):
          // The way back from a footnote to its reference.
          break;
        case 'a':
          // A rejected link keeps its text.
          nest(const {}, policy.link(node.attributes['href'] ?? ''));
        default:
          nest(const {});
      }
    }
  }
}

/// Collects text into spans, merging neighbours with the same marks and
/// link, except math.
final class _SpanBuffer {
  final _spans = <Span>[];

  // The last span, whose text can still grow. Joining strings piece by piece
  // would take quadratic time in a long paragraph.
  final _text = StringBuffer();
  Set<Mark> _marks = const {};
  Uri? _link;

  void add(String text, Set<Mark> marks, Uri? link) {
    if (text.isEmpty) return;
    if (link != _link || !const SetEquality<Mark>().equals(marks, _marks)) {
      _finish();
      _marks = marks;
      _link = link;
    }
    _text.write(text);
  }

  void addMath(String tex, Set<Mark> marks, Uri? link) {
    _finish();
    _spans.add(Span(tex, marks: {...marks, Mark.math}, link: link));
  }

  void _finish() {
    if (_text.isEmpty) return;
    _spans.add(Span('$_text', marks: _marks, link: _link));
    _text.clear();
  }

  /// The spans added since the last call.
  List<Span> take() {
    _finish();
    final spans = [..._spans];
    _spans.clear();
    return spans;
  }
}

/// The inline tag that [html] is.
md.Element _rawInline(String html) =>
    md.Element.empty(_rawInlineTag)..attributes['html'] = html;

/// The Markdown image that the `img` [tag] stands for.
md.Element _imageNode(HtmlTag tag) =>
    md.Element.empty('img')..attributes.addAll(tag.attributes);

/// Removes the leading and trailing whitespace of a run of [spans], keeping
/// hard line breaks inside it. Math is kept as it is.
List<Span> _trim(List<Span> spans) {
  Span trimmed(Span span, {bool start = false, bool end = false}) {
    final text = span.text;
    var from = 0;
    var to = text.length;
    while (start && from < to && _isBlank(text[from])) {
      from++;
    }
    while (end && to > from && _isBlank(text[to - 1])) {
      to--;
    }
    return to - from == text.length
        ? span
        : Span(text.substring(from, to), marks: span.marks, link: span.link);
  }

  bool isBlank(Span span) =>
      !span.has(Mark.math) && trimmed(span, start: true).text.isEmpty;

  final first = spans.indexWhere((span) => !isBlank(span));
  if (first < 0) return const [];
  final last = spans.lastIndexWhere((span) => !isBlank(span));
  return [
    for (var i = first; i <= last; i++)
      if (spans[i].has(Mark.math))
        spans[i]
      else
        trimmed(spans[i], start: i == first, end: i == last),
  ];
}

bool _isBlank(String char) => char == ' ' || char == '\t';

/// Whether the box [node] of a task is checked, or null when it is no box.
bool? _checkbox(md.Node? node) => switch (node) {
  md.Element(tag: 'input', attributes: {'type': 'checkbox'}) =>
    node.attributes.containsKey('checked'),
  md.Element(tag: _emptyTaskTag) => node.textContent != '[ ]',
  _ => null,
};

ColumnAlignment _alignment(md.Element cell) {
  final align =
      cell.attributes['align'] ??
      RegExp(r'text-align:\s*(\w+)')
          .firstMatch(cell.attributes['style'] ?? '')
          ?.group(1);
  return switch (align) {
    'center' => ColumnAlignment.center,
    'right' => ColumnAlignment.end,
    _ => ColumnAlignment.start,
  };
}

/// Reads inline tags. A tag that is text, see [isTextTag], is left to the
/// parser, which keeps it.
final class _RawInlineHtmlSyntax extends md.InlineHtmlSyntax {
  @override
  bool tryMatch(md.InlineParser parser, [int? startMatchPos]) =>
      !isTextTag(parser.source, startMatchPos ?? parser.pos) &&
      super.tryMatch(parser, startMatchPos);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(_rawInline(match[0]!));
    return true;
  }
}

/// Reads `[ ]` or `[x]` on a line of its own at the start of a text, which
/// is a task if the text starts a list item.
///
/// GitHub wants a space after the box, but editors strip it from a task that
/// has no text yet.
final class _EmptyTaskSyntax extends md.InlineSyntax {
  _EmptyTaskSyntax() : super(r'\[[ xX]\](?=\n|$)', startCharacter: 0x5B);

  @override
  bool tryMatch(md.InlineParser parser, [int? startMatchPos]) =>
      (startMatchPos ?? parser.pos) == 0 &&
      // A definition of `[x]` makes it a link.
      (parser.source.startsWith('[ ]') ||
          !parser.document.linkReferences.containsKey('x')) &&
      super.tryMatch(parser, startMatchPos);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text(_emptyTaskTag, match[0]!));
    return true;
  }
}

final class _RawHtmlBlockSyntax extends md.HtmlBlockSyntax {
  const _RawHtmlBlockSyntax();

  @override
  md.Node parse(md.BlockParser parser) {
    if (startsTextTag(parser.current.content)) {
      // Declining would leave the block to the parser's own HTML syntax,
      // which does not read the Markdown in it. A paragraph is null only
      // before a setext underline, which counts only after the parser's own
      // paragraphs.
      return const md.ParagraphSyntax().parse(parser)!;
    }
    final html = (super.parse(parser) as md.Text).text;
    return md.Element.empty(_rawBlockTag)..attributes['html'] = html;
  }
}

/// Keeps the description of an image as text. The syntax it extends escapes
/// quotes and angle brackets for HTML, whatever `encodeHtml` says.
final class _ImageSyntax extends md.ImageSyntax {
  @override
  md.Element createNode(
    String destination,
    String? title, {
    required List<md.Node> Function() getChildren,
  }) {
    final children = getChildren();
    final alt = StringBuffer();
    for (final child in children) {
      alt.write(switch (child) {
        md.Element(tag: 'img', attributes: {'alt': final alt}) => alt,
        _ => child.textContent,
      });
    }
    return super.createNode(destination, title, getChildren: () => children)
      ..attributes['alt'] = '$alt';
  }
}

/// Reads character references also after a backtick, where the syntax it
/// extends leaves them as they are.
final class _ReferenceSyntax extends md.DecodeHtmlSyntax {
  @override
  bool tryMatch(md.InlineParser parser, [int? startMatchPos]) {
    final match = pattern.matchAsPrefix(
      parser.source,
      startMatchPos ?? parser.pos,
    );
    if (match == null) return false;
    // One that names no character decodes to itself.
    parser.writeText();
    onMatch(parser, match);
    parser.consume(match[0]!.length);
    return true;
  }
}

/// Reads code spans in linear time.
///
/// The parser's own syntax searches the rest of the text for the end of
/// every run of backticks, which takes minutes for many runs of different
/// lengths.
final class _CodeSpanSyntax extends md.InlineSyntax {
  _CodeSpanSyntax() : super('`+', startCharacter: 0x60);

  // For every run of backticks in `_source`, by its offset, where the next
  // run of the same length starts.
  String? _source;
  Map<int, int> _closers = const {};

  @override
  bool tryMatch(md.InlineParser parser, [int? startMatchPos]) {
    final source = parser.source;
    final start = startMatchPos ?? parser.pos;
    // After an escaped backtick, the rest of the run opens nothing.
    if (source[start] != '`' || start > 0 && source[start - 1] == '`') {
      return false;
    }
    if (!identical(source, _source)) {
      _source = source;
      _closers = _closersIn(source);
    }
    final length = pattern.matchAsPrefix(source, start)!.end - start;
    final close = _closers[start];
    if (close == null) {
      parser.advanceBy(length);
      return true;
    }
    var code = source.substring(start + length, close).replaceAll('\n', ' ');
    // One space at each end only keeps backticks apart, as in `` ` ``.
    if (code.startsWith(' ') && code.endsWith(' ') && code.trim().isNotEmpty) {
      code = code.substring(1, code.length - 1);
    }
    parser
      ..writeText()
      ..addNode(md.Element.text('code', code))
      ..consume(close + length - start);
    return true;
  }

  Map<int, int> _closersIn(String source) {
    final closers = <int, int>{};
    final open = <int, int>{};
    for (final run in pattern.allMatches(source)) {
      final length = run.end - run.start;
      if (open[length] case final start?) closers[start] = run.start;
      open[length] = run.start;
    }
    return closers;
  }

  @override
  bool onMatch(md.InlineParser parser, Match match) =>
      throw UnsupportedError('tryMatch does the matching');
}
