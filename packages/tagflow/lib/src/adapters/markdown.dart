import 'package:collection/collection.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:meta/meta.dart';
import 'package:tagflow/src/adapters/inline_memory.dart';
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

final _detailsToken = RegExp(r'<(/?)details\b([^>]*)>', caseSensitive: false);
final _summary = RegExp(
  r'\s*<summary\b[^>]*>([\s\S]*?)</summary\s*>',
  caseSensitive: false,
);
final _openAttribute = RegExp(r'(^|\s)open(\s|=|$)', caseSensitive: false);
final _htmlTag = RegExp(r'^<(/?)([a-zA-Z][a-zA-Z0-9-]*)([^>]*?)/?>$');
final _htmlAttribute = RegExp(
  r"""([a-zA-Z_:][-a-zA-Z0-9_:.]*)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+))""",
);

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
/// lists, task lists, block quotes, GitHub alerts (as [CalloutBlock]s),
/// fenced and indented code, thematic breaks, images, tables and
/// footnotes. An image inside a paragraph becomes its own [ImageBlock] and
/// splits the paragraph around it.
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
/// As in pandoc, `$...$` is math only with no space inside the dollars and
/// no digit after them, so `$5 and $10` stays text, as does `\$`. A `\[...\]`
/// in a line of text that holds a single word or is followed by `(`, such
/// as `\[1\]`, stays an escaped bracket.
///
/// Raw HTML is read where Markdown authors and models commonly use it:
///
/// - `<details>` and `<summary>` become a [DisclosureBlock], with the
///   Markdown between the opening and closing tags as its content;
/// - inline `<b>`, `<i>`, `<u>`, `<s>`, `<sup>`, `<sub>`, `<kbd>` and their
///   synonyms become marks, `<br>` a line break, `<a href>` a link and
///   `<img src>` an image, all under the policy.
///
/// Other raw HTML is dropped, keeping the text between inline tags, or kept
/// as a [ContentPolicy.placeholder] with source `html` for a block.
///
/// Every link and image URL goes through [policy]: a rejected link keeps its
/// text, a rejected image becomes a placeholder or disappears. The policy's
/// `maxDepth` and `maxBlocks` limits apply too.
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
/// there before.
@internal
List<List<Block>> parseMarkdownBlocks(
  MarkdownAdapter adapter,
  String markdown, {
  int firstIndex = 0,
  int firstItem = 0,
  int usedBlocks = 0,
  InlineMemory? memory,
}) {
  final builder = _Builder(adapter, usedBlocks)
    ..openList = 'b$firstIndex'
    ..firstItem = firstItem;
  final document = builder.document();
  final nodes = (memory?.wrap(document) ?? document).parse(markdown);
  return [
    for (final (index, group) in builder.fold(_blockNodes(nodes)).indexed)
      List.unmodifiable([
        // An HTML block that holds several elements numbers them.
        for (final (part, node) in group.indexed)
          ...builder.block(
            node,
            group.length == 1
                ? 'b${firstIndex + index}'
                : 'b${firstIndex + index}.$part',
            1,
          ),
      ]),
  ];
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
    if (math)
      for (final delimiter in MathDelimiter.values) InlineMathSyntax(delimiter),
    _RawInlineHtmlSyntax(),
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
/// in a browser. [parse] reads the Markdown in a piece of an HTML block.
List<List<md.Node>> _foldDetails(
  List<md.Node> nodes,
  List<md.Node> Function(String markdown) parse,
) {
  if (!nodes.any(_hasDetails)) {
    return [
      for (final node in nodes) [node],
    ];
  }
  final groups = <List<md.Node>>[];
  final open = <md.Element>[];
  for (final node in nodes) {
    final group = <md.Node>[];
    groups.add(group);

    // Adds to the innermost open details, or to this level.
    void add(md.Node node) => (open.lastOrNull?.children ?? group).add(node);

    // Adds the Markdown in a piece of a raw HTML block.
    void addMarkdown(String markdown) {
      if (markdown.trim().isEmpty) return;
      _blockNodes(parse(markdown)).forEach(add);
    }

    if (!_hasDetails(node)) {
      add(node);
      continue;
    }
    final html = (node as md.Element).attributes['html']!;
    var rest = 0;
    for (final token in _detailsToken.allMatches(html)) {
      // A tag inside a summary is part of it.
      if (token.start < rest) continue;
      addMarkdown(html.substring(rest, token.start));
      rest = token.end;
      if (token[1]!.isNotEmpty) {
        // A stray closing tag closes nothing.
        if (open.isNotEmpty) open.removeLast();
        continue;
      }
      final details = md.Element(_detailsTag, [])
        ..attributes['open'] = '${_openAttribute.hasMatch(token[2]!)}';
      if (_summary.matchAsPrefix(html, rest) case final summary?) {
        details.attributes['summary'] = summary[1]!;
        rest = summary.end;
      }
      // Added while open, so an unclosed element still shows.
      add(details);
      open.add(details);
    }
    addMarkdown(html.substring(rest));
  }
  return groups;
}

bool _hasDetails(md.Node node) =>
    node is md.Element &&
    node.tag == _rawBlockTag &&
    _detailsToken.hasMatch(node.attributes['html'] ?? '');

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
  _Builder(this.adapter, this.used);

  final MarkdownAdapter adapter;
  int used;

  /// The id of the list whose items are numbered from [firstItem].
  String? openList;
  int firstItem = 0;

  ContentPolicy get policy => adapter.policy;

  md.Document document() => _document(math: adapter.math);

  List<List<md.Node>> fold(List<md.Node> nodes) =>
      _foldDetails(nodes, (markdown) => document().parse(markdown));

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
      ...block(node, '$id.$index', depth + 1),
  ];

  List<Block> block(md.Node node, String id, int depth) {
    if (node is! md.Element) return const [];
    final tag = node.tag;
    if (tag == 'p') return _paragraph(node.children ?? const [], id, depth);
    if (tag == 'section') {
      // Footnote definitions: the section holds their ordered list.
      final list = node.children?.whereType<md.Element>().firstOrNull;
      return list == null ? const [] : block(list, id, depth);
    }
    if (tag == _rawBlockTag) {
      if (!_admit(depth)) return _rejected(id, depth);
      final placeholder = policy.placeholder(id: id, source: 'html');
      return placeholder == null ? const [] : [placeholder];
    }
    if (!_admit(depth)) return _rejected(id, depth);
    final children = node.children ?? const <md.Node>[];
    return switch (tag) {
      'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6' => [
        HeadingBlock(
          id: id,
          level: int.parse(tag.substring(1)),
          spans: _spans(children),
        ),
      ],
      'ul' || 'ol' => [
        ListBlock(
          id: id,
          ordered: tag == 'ol',
          start: int.tryParse(node.attributes['start'] ?? '') ?? 1,
          items: [
            for (final (index, item)
                in children.whereType<md.Element>().indexed)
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
    bool? checked;
    final first = children.firstOrNull;
    if (_isCheckbox(first)) {
      checked = _checked(first! as md.Element);
      children = children.skip(1).toList();
    } else if (first is md.Element && first.tag == 'p') {
      // Loose task lists wrap the checkbox in the first paragraph.
      final inner = first.children ?? const <md.Node>[];
      if (_isCheckbox(inner.firstOrNull)) {
        checked = _checked(inner.first as md.Element);
        children = [
          md.Element('p', inner.skip(1).toList()),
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
          [
            for (var c = 0; c < columns.length; c++)
              _cell(
                row.children?.whereType<md.Element>().elementAtOrNull(c),
                '$id.$r.$c',
                depth + 1,
              ),
          ],
      ],
    );
  }

  TableCell _cell(md.Element? node, String id, int depth) =>
      TableCell(children: _paragraph(node?.children ?? const [], id, depth));

  /// A paragraph of [nodes], split around any images and display math in
  /// it. The first piece takes [id]; later pieces extend it (`$id.1`,
  /// `$id.2`, ...).
  List<Block> _paragraph(List<md.Node> nodes, String id, int depth) {
    final pieces = <Object>[];
    final spans = <Span>[];
    void flush() {
      if (spans.any((span) => span.text.trim().isNotEmpty)) {
        pieces.add(_trim(spans));
      }
      spans.clear();
    }

    _inline(nodes, const {}, null, spans, (block) {
      flush();
      pieces.add(block);
    });
    flush();

    final blocks = <Block>[];
    for (final (index, piece) in pieces.indexed) {
      final pieceId = index == 0 ? id : '$id.$index';
      if (!_admit(depth)) {
        blocks.addAll(_rejected(pieceId, depth));
      } else if (piece is md.Element) {
        final block = piece.tag == mathTag
            ? MathBlock(id: pieceId, tex: piece.attributes[mathTex]!)
            : _image(piece, pieceId);
        if (block != null) blocks.add(block);
      } else {
        blocks.add(ParagraphBlock(id: pieceId, spans: piece as List<Span>));
      }
    }
    return blocks;
  }

  Block? _image(md.Element node, String id) {
    final url = policy.image(node.attributes['src'] ?? '');
    if (url == null) return policy.placeholder(id: id, source: 'image');
    return ImageBlock(id: id, url: url, alt: node.attributes['alt'] ?? '');
  }

  List<Span> _spans(List<md.Node> nodes) {
    final spans = <Span>[];
    _inline(nodes, const {}, null, spans, null);
    return _trim(spans);
  }

  /// Appends the spans of [nodes] to [out], merging neighbours with the same
  /// marks and link, except math. Images and display math go to [onBlock];
  /// when it is null they become their alt text and a span.
  void _inline(
    List<md.Node> nodes,
    Set<Mark> marks,
    Uri? link,
    List<Span> out,
    void Function(md.Element block)? onBlock,
  ) {
    // Marks and a link opened by raw HTML tags among [nodes], which apply
    // to the siblings up to the closing tag.
    final htmlMarks = <(String, Mark)>[];
    final htmlLinks = <Uri?>[];
    var current = marks;
    var target = link;
    // Open raw `script` and `style` tags, whose content is never shown.
    var hidden = 0;
    void restyle() {
      current = {...marks, for (final (_, mark) in htmlMarks) mark};
      target = htmlLinks.isEmpty ? link : htmlLinks.last;
    }

    void add(String text) {
      if (text.isEmpty || hidden > 0) return;
      final last = out.lastOrNull;
      if (last != null &&
          !last.has(Mark.math) &&
          last.link == target &&
          last.marks.length == current.length &&
          last.marks.containsAll(current)) {
        out[out.length - 1] = Span(
          last.text + text,
          marks: current,
          link: target,
        );
      } else {
        out.add(Span(text, marks: current, link: target));
      }
    }

    void image(md.Element node) {
      if (onBlock != null) {
        onBlock(node);
      } else {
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
      void nest(Set<Mark> extra, [Uri? to]) =>
          _inline(children, {...current, ...extra}, to ?? target, out, onBlock);
      final classes = node.attributes['class'] ?? '';
      switch (node.tag) {
        case 'br':
          add('\n');
        case 'img':
          image(node);
        case mathTag:
          final tex = node.attributes[mathTex]!;
          if (hidden > 0) break;
          if (onBlock != null && node.attributes.containsKey(mathDisplay)) {
            onBlock(node);
          } else {
            // As in a code span, a line break in the source is a space.
            out.add(
              Span(
                tex.replaceAll('\n', ' '),
                marks: {...current, Mark.math},
                link: target,
              ),
            );
          }
        case 'input':
          // Task checkboxes are read from the list item.
          break;
        case _rawInlineTag:
          final tag = _htmlTag.firstMatch(node.attributes['html'] ?? '');
          if (tag == null) break;
          final closing = tag[1]!.isNotEmpty;
          final name = tag[2]!.toLowerCase();
          final attributes = _attributes(tag[3]!);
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
              image(md.Element.empty('img')..attributes.addAll(attributes));
            case 'a' when closing:
              if (htmlLinks.isNotEmpty) htmlLinks.removeLast();
            case 'a':
              // A rejected link keeps its text.
              final href = attributes['href'];
              htmlLinks.add(href == null ? null : policy.link(href));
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
          _inline(children, {...current, Mark.code}, target, out, null);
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
            null,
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

/// The attributes of a raw HTML tag, with the common character references
/// decoded.
Map<String, String> _attributes(String source) => {
  for (final match in _htmlAttribute.allMatches(source))
    match[1]!.toLowerCase(): (match[2] ?? match[3] ?? match[4]!)
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&amp;', '&'),
};

/// Removes the leading and trailing whitespace of a run of [spans], keeping
/// hard line breaks inside it. Math is kept as it is.
List<Span> _trim(List<Span> spans) {
  final result = [...spans];
  while (result.isNotEmpty) {
    final first = result.first;
    if (first.has(Mark.math)) break;
    final text = first.text.replaceFirst(RegExp(r'^[ \t]+'), '');
    if (text.isNotEmpty) {
      result[0] = Span(text, marks: first.marks, link: first.link);
      break;
    }
    result.removeAt(0);
  }
  while (result.isNotEmpty) {
    final last = result.last;
    if (last.has(Mark.math)) break;
    final text = last.text.replaceFirst(RegExp(r'[ \t]+$'), '');
    if (text.isNotEmpty) {
      result[result.length - 1] = Span(
        text,
        marks: last.marks,
        link: last.link,
      );
      break;
    }
    result.removeLast();
  }
  return result;
}

bool _isCheckbox(md.Node? node) =>
    node is md.Element &&
    node.tag == 'input' &&
    node.attributes['type'] == 'checkbox';

bool _checked(md.Element checkbox) =>
    checkbox.attributes.containsKey('checked');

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

final class _RawInlineHtmlSyntax extends md.InlineHtmlSyntax {
  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(
      md.Element.empty(_rawInlineTag)..attributes['html'] = match[0]!,
    );
    return true;
  }
}

final class _RawHtmlBlockSyntax extends md.HtmlBlockSyntax {
  const _RawHtmlBlockSyntax();

  @override
  md.Node parse(md.BlockParser parser) {
    final html = (super.parse(parser) as md.Text).text;
    return md.Element.empty(_rawBlockTag)..attributes['html'] = html;
  }
}
