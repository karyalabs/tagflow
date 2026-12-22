import 'dart:convert';
import 'dart:math';

import 'package:collection/collection.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:kiso/kiso.dart';
import 'package:meta/meta.dart';
import 'package:tagflow/src/adapters/html_tag.dart';
import 'package:tagflow/src/adapters/math.dart';
import 'package:tagflow/src/json/checks.dart';
import 'package:tagflow/src/model/blocks.dart';
import 'package:tagflow/src/model/document.dart';
import 'package:tagflow/src/model/span.dart';
import 'package:tagflow/src/policy/content_policy.dart';

/// Reads HTML into a [TagflowDocument].
///
/// The adapter keeps the semantics of the markup and nothing else. Elements
/// it does not know are transparent, so their content is kept. Content in
/// [blockedTags] is removed, or replaced by a placeholder when the [policy]
/// keeps them; the placeholder of an `iframe`, `video` or `audio` carries
/// its policy-checked `url`.
///
/// Presentation is ignored, with a few exceptions that carry meaning in
/// the HTML that editors and CMSs write:
///
/// - inline `font-weight`, `font-style`, `text-decoration` and
///   `vertical-align` styles become marks, so a Google Docs or Word paste
///   keeps its bold and italics;
/// - a code block's `language-*` or `lang-*` class is its language;
/// - a table cell's `align` or `text-align` sets its column's alignment;
/// - `callout callout-<tone>` (as `HtmlWriter` writes it) and GitHub's
///   `markdown-alert markdown-alert-<tone>` classes make a [CalloutBlock];
/// - TeX in an element of class `math` (as `HtmlWriter` and pandoc write
///   it), in the `application/x-tex` annotation of a `math` element or of
///   KaTeX and MathJax output, or in a `math/tex` script is math: a span
///   with [Mark.math], or a [MathBlock] for display math;
/// - a `div` with `data-tagflow-embed` is an [EmbedBlock], checked against
///   the policy like a decoded one.
///
/// Paragraphs of only spaces, `&nbsp;` and `<br>` are dropped, and a
/// definition term (`dt`) becomes a bold paragraph. The model has no merged
/// table cells, so the slots that a `colspan` or `rowspan` covers become
/// empty cells and every cell stays in its column.
///
/// Every link and image goes through [policy], and the document honors its
/// depth and size limits. Block ids come from an element's `id` attribute
/// when it is present and unique, and otherwise from the block's position,
/// such as `b0` for the first top-level block and `b0.1` for the second
/// block inside it. The `id` of a wrapper such as a `section` or `div` goes
/// to the first block in it that has none of its own, so that links to it
/// keep working.
@immutable
final class HtmlAdapter {
  /// Creates an HTML adapter that applies [policy] and removes the content
  /// of [blockedTags].
  const HtmlAdapter({
    this.policy = const ContentPolicy(),
    this.blockedTags = HtmlAdapter.defaultBlockedTags,
  });

  /// The tags whose content is removed by default: scripts, styles, frames,
  /// plugins and form controls.
  ///
  /// A checkbox `input` at the start of a list item is still read as the
  /// item's task state.
  static const defaultBlockedTags = {
    'script',
    'style',
    'iframe',
    'object',
    'embed',
    'form',
    'input',
    'button',
    'textarea',
    'select',
  };

  /// The content policy applied to links, images, placeholders and limits.
  final ContentPolicy policy;

  /// The lower-case tag names whose content is removed.
  final Set<String> blockedTags;

  /// Parses [html], a fragment or a whole document, into a document at
  /// revision 0.
  ///
  /// Only the body is read, so a full document's `head` is ignored.
  TagflowDocument parse(String html) {
    final source = html.replaceAll(_longNames, '<wbr');
    final body = html_parser
        .parse(_withoutDeepTags(_withoutForeign(source)))
        .body;
    if (body == null) return TagflowDocument.empty();
    return TagflowDocument(blocks: _Reader(this).read(body));
  }
}

/// Elements that end the current paragraph but are otherwise transparent.
const _blockTransparent = {
  'address',
  'article',
  'aside',
  'center',
  'dd',
  'div',
  'dl',
  'dt',
  'fieldset',
  'figcaption',
  'figure',
  'footer',
  'header',
  'hgroup',
  'legend',
  'main',
  'nav',
  'search',
  'section',
};

/// Elements whose content is never shown, so they are skipped silently.
const _skipped = {'template', 'head', 'title', 'meta', 'link', 'base'};

/// Media whose fallback content is not read: they become a placeholder when
/// the policy keeps one.
const _media = {'video', 'audio', 'canvas', 'svg', 'math'};

/// Elements whose placeholder carries the URL of what they show.
const _framed = {'iframe', 'video', 'audio'};

final _tones = {for (final tone in CalloutTone.values) tone.name: tone};

const _markTags = {
  'strong': Mark.strong,
  'b': Mark.strong,
  'em': Mark.emphasis,
  'i': Mark.emphasis,
  'u': Mark.underline,
  'ins': Mark.underline,
  's': Mark.strikethrough,
  'del': Mark.strikethrough,
  'strike': Mark.strikethrough,
  'code': Mark.code,
  'kbd': Mark.code,
  'samp': Mark.code,
  'sup': Mark.superscript,
  'sub': Mark.subscript,
};

/// Guards the recursion over transparent elements, which the policy's block
/// depth does not limit. Content nested deeper than this is dropped.
const _maxElementDepth = 512;

/// How many elements may be open at once when the HTML is parsed, enough for
/// markup that forgets to close thousands of them.
///
/// The parser goes through all open elements at every block element, so
/// 100 KB of nested `div`s would keep it busy for minutes.
const _maxOpenElements = 2048;

/// Names of tags, and doctypes, that no document has. The parser takes them
/// in one character at a time and copies what it has for each, so 300 KB of
/// name would keep it busy for many seconds.
final _longNames = RegExp(
  r'</?[a-z][^\s/>]{255,}|<!doctype[^>]{1023,}',
  caseSensitive: false,
);

/// [html] with nothing in its `svg` and `math` elements but the TeX of a
/// formula, which is all that is read of them.
///
/// Other rules hold inside those: a `<title>` can have elements, and a `<td>`
/// nests. Without them [_withoutDeepTags] needs to know only those of HTML.
/// An `<svg>` that never ends is dropped, and what follows it is read.
String _withoutForeign(String html) {
  final ends = _foreignEnds(html);
  if (ends.isEmpty) return html;
  final kept = StringBuffer();
  var at = 0;
  while (true) {
    final tag = HtmlTag.allIn(
      html,
      at,
    ).firstWhereOrNull((tag) => _foreign.contains(tag.name));
    if (tag == null) break;
    kept.write(html.substring(at, tag.start));
    final end = ends[tag.start];
    if (end != null) {
      final inside = html.substring(tag.end, max(tag.end, end));
      kept
        ..write(tag.source)
        ..write(_annotationIn(inside))
        ..write('</${tag.name}>');
    }
    at = max(tag.end, end ?? 0);
  }
  kept.write(html.substring(at));
  return '$kept';
}

const _foreign = {'svg', 'math'};

final _foreignTag = RegExp(r'</?(svg|math)(?=[\s/>])', caseSensitive: false);

/// The offsets after the `svg` and `math` elements in [html], by where they
/// start, or null for one that never ends.
Map<int, int?> _foreignEnds(String html) {
  final ends = <int, int?>{};
  final open = {for (final name in _foreign) name: <int>[]};
  for (final match in _foreignTag.allMatches(html)) {
    final tag = HtmlTag.readAt(html, match.start);
    if (tag == null) break;
    final starts = open[tag.name]!;
    if (tag.isClosing) {
      ends[tag.start] = null;
      if (starts.isNotEmpty) ends[starts.removeLast()] = tag.end;
    } else if (tag.source.endsWith('/>')) {
      ends[tag.start] = tag.end;
    } else {
      ends[tag.start] = null;
      starts.add(tag.start);
    }
  }
  return ends;
}

/// The first `annotation` element with TeX in [html], or nothing.
String _annotationIn(String html) {
  for (final match in _annotationTag.allMatches(html)) {
    final tag = HtmlTag.readAt(html, match.start);
    if (tag == null) break;
    if (tag.attributes['encoding'] != 'application/x-tex') {
      continue;
    }
    final end = html.indexOf('</', tag.end);
    final tex = html.substring(tag.end, end < 0 ? null : end);
    return '${tag.source}${tex.replaceAll('<', '&lt;')}</annotation>';
  }
  return '';
}

final _annotationTag = RegExp(r'<annotation(?=[\s/>])', caseSensitive: false);

/// [html] without the tags of elements that nest too deeply.
///
/// Elements that end without an end tag are not counted, see
/// [_endedByOthers] and [_endedBySiblings].
String _withoutDeepTags(String html) {
  StringBuffer? kept;
  var written = 0;
  final open = <String>[];
  for (final tag in HtmlTag.allIn(html)) {
    final name = tag.name;
    if (_endedByOthers.contains(name)) continue;
    if (tag.isClosing) {
      if (!_close(name, open)) continue;
    } else {
      final siblings = _endedBySiblings.firstWhereOrNull(
        (names) => names.contains(name),
      );
      if (siblings?.contains(open.lastOrNull) ?? false) open.removeLast();
      open.add(name);
    }
    final isOpen = open.length - (tag.isClosing ? 0 : 1) < _maxOpenElements;
    if (isOpen) continue;
    (kept ??= StringBuffer()).write(html.substring(written, tag.start));
    written = tag.end;
  }
  return kept == null ? html : '$kept${html.substring(written)}';
}

/// Takes the elements that an end tag of [name] ends off [open], or returns
/// false when it ends none.
///
/// Those opened inside it end with it, but no end tag reaches out of a table
/// or an object, and that of an inline element not out of a block: in
/// `<span><div></span>` the `div` stays open. A formatting element ends
/// alone, and goes on after the end of an inline element around it, as the `b`
/// does in `<i><b></i>` and `<span><b></span>`. A `form` ends alone too.
bool _close(String name, List<String> open) {
  final isFormatting = _formatting.contains(name);
  final isForm = name == 'form';
  final isBlock = isForm || _blocks.contains(name);
  // The parser sees none of those past the limit.
  final last = max(0, open.length - _maxOpenElements);
  for (var i = open.length - 1; i >= last; i--) {
    final element = open[i];
    if (element == name) {
      final goesOn = [
        if (isFormatting || isForm)
          ...open.skip(i + 1)
        else if (!isBlock || name == 'button')
          ...open.skip(i + 1).where(_formatting.contains),
      ];
      open
        ..length = i
        ..addAll(goesOn);
      return true;
    }
    final isBarrier =
        _scoping.contains(element) ||
        name == 'li' && (element == 'ul' || element == 'ol') ||
        !isFormatting && !isBlock && _blocks.contains(element);
    if (isBarrier) return false;
  }
  return false;
}

/// The elements that a parser opens again in the text after an end tag that
/// ended them along with the element around them.
const _formatting = {
  'a', 'b', 'big', 'code', 'em', 'font', 'i', 'nobr', 's', 'small', //
  'strike', 'strong', 'tt', 'u',
};

const _scoping = {'applet', 'marquee', 'object', 'table'};

/// The elements whose end tag closes any others in them. The parser does not
/// know `dialog`, `main`, `search` and `template` as such.
const _blocks = {
  ..._scoping, 'address', 'article', 'aside', 'blockquote', 'button', //
  'center', 'dd', 'details', 'dir', 'div', 'dl', 'dt', 'fieldset',
  'figcaption', 'figure', 'footer', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6',
  'header', 'hgroup', 'li', 'listing', 'menu', 'nav', 'ol', 'pre',
  'section', 'select', 'summary', 'ul',
};

/// The elements that a later tag ends, or that end where they start.
///
/// Every other one, also one no browser knows, stays open until its end tag
/// and so nests as deeply as its start tag is repeated.
const _endedByOthers = {
  'body', 'caption', 'col', 'colgroup', 'head', 'html', 'p', 'tbody', 'td', //
  'tfoot', 'th', 'thead', 'tr',
  // Void elements.
  'area', 'base', 'basefont', 'bgsound', 'br', 'command', 'embed', 'frame',
  'hr', 'image', 'img', 'input', 'isindex', 'keygen', 'link', 'meta',
  'param', 'source', 'track', 'wbr',
};

/// The elements that one of the same kind ends when it follows directly, but
/// that otherwise nest: a `<li>` in a `<dd>` in a `<li>`.
const _endedBySiblings = [
  {'li'},
  {'option'},
  {'dd', 'dt'},
  {'h1', 'h2', 'h3', 'h4', 'h5', 'h6'},
];

/// The shape of a generated id, reserved so authored ids never collide with
/// one. `HtmlWriter` leaves ids of this shape out of its output.
@internal
final generatedBlockId = RegExp(r'^b\d+(\.\d+)*$');

/// HTML whitespace (U+0009, U+000A, U+000C, U+000D and U+0020).
final _whitespace = RegExp('[ \t\n\r\f]+');

// More digits than any limit on spans, and few enough to parse.
final _digits = RegExp(r'^\s*\+?(\d{1,9})');

/// The most columns one cell fills, from the HTML specification.
const _maxColumnSpan = 1000;

/// The most slots a table may have, as in Markdown tables.
///
/// A few bytes of `colspan` or one long row make thousands of slots, so this
/// is what keeps the table in proportion to its source.
const _maxSlots = 0x40000;

final class _Style {
  const _Style(this.marks, this.link);

  static const none = _Style({}, null);

  final Set<Mark> marks;
  final Uri? link;

  _Style mark(Mark mark) => _Style({...marks, mark}, link);

  /// This style changed by the inline `style` attribute of [element], the
  /// way editors such as Google Docs and Word write formatting.
  ///
  /// Only the properties that map to a [Mark] are read: `font-weight`,
  /// `font-style`, `text-decoration` and `vertical-align`. A property can
  /// also remove a mark, as `font-weight: normal` does on the `b` element
  /// that wraps a Google Docs paste.
  _Style css(dom.Element element) {
    final style = element.attributes['style'];
    if (style == null || !style.contains(':')) return this;
    final next = {...marks};
    void set(Mark mark, {required bool on}) =>
        on ? next.add(mark) : next.remove(mark);
    for (final declaration in style.split(';')) {
      final colon = declaration.indexOf(':');
      if (colon < 0) continue;
      final name = declaration.substring(0, colon).trim().toLowerCase();
      final value = declaration
          .substring(colon + 1)
          .replaceFirst('!important', '')
          .trim()
          .toLowerCase();
      switch (name) {
        case 'font-weight':
          final weight = int.tryParse(value);
          if (value == 'bold' || value == 'bolder' || (weight ?? 0) >= 600) {
            set(Mark.strong, on: true);
          } else if (value == 'normal' ||
              value == 'lighter' ||
              weight != null) {
            set(Mark.strong, on: false);
          }
        case 'font-style':
          if (value == 'italic' || value.startsWith('oblique')) {
            set(Mark.emphasis, on: true);
          } else if (value == 'normal') {
            set(Mark.emphasis, on: false);
          }
        case 'text-decoration' || 'text-decoration-line':
          if (value.contains('none')) {
            set(Mark.underline, on: false);
            set(Mark.strikethrough, on: false);
          }
          if (value.contains('underline')) set(Mark.underline, on: true);
          if (value.contains('line-through')) {
            set(Mark.strikethrough, on: true);
          }
        case 'vertical-align' when value == 'super' || value == 'sub':
          set(Mark.superscript, on: value == 'super');
          set(Mark.subscript, on: value == 'sub');
        case 'vertical-align' when value == 'baseline':
          set(Mark.superscript, on: false);
          set(Mark.subscript, on: false);
      }
    }
    return _Style(next, link);
  }
}

/// Where a list of blocks is being built, with the prefix for their ids.
final class _Scope {
  _Scope(this.path, this.depth);

  final String path;
  final int depth;
  final blocks = <Block>[];

  String get nextPath =>
      path.isEmpty ? 'b${blocks.length}' : '$path.${blocks.length}';

  _Scope inner(String path) => _Scope(path, depth + 1);
}

final class _Run {
  _Run(this.style);

  final _text = StringBuffer();
  final _Style style;

  /// Whether the text ends in a space. It is kept out of [_text], so that
  /// it can still be dropped without copying the text.
  bool _endsInSpace = false;

  void write(String text) {
    if (_endsInSpace) _text.write(' ');
    _endsInSpace = text.endsWith(' ');
    _text.write(_endsInSpace ? text.substring(0, text.length - 1) : text);
  }

  /// Drops the space at the end. Returns whether that leaves no text.
  bool trimEnd() {
    _endsInSpace = false;
    return _text.isEmpty;
  }

  Span toSpan() => Span(
    '$_text${_endsInSpace ? ' ' : ''}',
    marks: style.marks,
    link: style.link,
  );

  bool get isMath => style.marks.contains(Mark.math);

  bool sameStyle(_Style other) =>
      other.link == style.link &&
      const SetEquality<Mark>().equals(other.marks, style.marks);
}

/// Collects inline text into flat, merged spans, collapsing whitespace the
/// way CSS `white-space: normal` does.
final class _Spans {
  final _runs = <_Run>[];

  /// Whether a leading space is dropped: at the start of a line or after a
  /// space that is already kept.
  bool _skipSpace = true;

  void text(String raw, _Style style) {
    var text = raw.replaceAll(_whitespace, ' ');
    if (_skipSpace && text.startsWith(' ')) text = text.substring(1);
    if (text.isEmpty) return;
    _skipSpace = text.endsWith(' ');
    _append(text, style);
  }

  void lineBreak(_Style style) {
    _trimTrailing();
    _append('\n', style);
    _skipSpace = true;
  }

  /// Adds [tex] in a run of its own.
  void math(String tex, _Style style) {
    if (tex.isEmpty) return;
    _skipSpace = false;
    _runs.add(_Run(style.mark(Mark.math))..write(tex.replaceAll('\n', ' ')));
  }

  void _append(String text, _Style style) {
    if (_runs.lastOrNull case final last?
        when !last.isMath && last.sameStyle(style)) {
      last.write(text);
    } else {
      _runs.add(_Run(style)..write(text));
    }
  }

  void _trimTrailing() {
    while (_runs.isNotEmpty && !_runs.last.isMath && _runs.last.trimEnd()) {
      _runs.removeLast();
    }
  }

  List<Span> take() {
    _trimTrailing();
    final spans = [for (final run in _runs) run.toSpan()];
    _runs.clear();
    _skipSpace = true;
    return spans;
  }
}

/// A run of inline content that becomes text blocks through [sink] each
/// time a block element interrupts it.
final class _Text {
  _Text(this.sink);

  final void Function(List<Span> spans) sink;
  final spans = _Spans();

  void flush() {
    final taken = spans.take();
    // Editors pad content with `<p>&nbsp;</p>` and `<p><br></p>`. A run of
    // only spaces and line breaks is dropped rather than kept as an empty
    // paragraph, a deviation from HTML, which keeps the blank line.
    if (taken.any((span) => span.text.trim().isNotEmpty)) sink(taken);
  }
}

final class _Reader {
  _Reader(this.adapter) : _budget = adapter.policy.maxBlocks;

  final HtmlAdapter adapter;
  final _authoredIds = <String>{};
  int _budget;

  /// The id of the wrapper being read, until a block in it takes it.
  String? _wrapperId;

  ContentPolicy get policy => adapter.policy;

  List<Block> read(dom.Element body) {
    final root = _Scope('', 1);
    _flow(body.nodes, root, 0);
    return root.blocks;
  }

  /// Reads [nodes] as flow content into [scope], wrapping loose inline
  /// content in paragraphs.
  void _flow(List<dom.Node> nodes, _Scope scope, int level) {
    final text = _paragraphs(scope, null);
    for (final node in nodes) {
      _node(node, scope, text, _Style.none, level);
    }
    text.flush();
  }

  /// A text run that becomes paragraphs in [scope]. The first one takes the
  /// id of [owner].
  _Text _paragraphs(_Scope scope, dom.Element? owner) {
    var element = owner;
    return _Text((spans) {
      _add(scope, element, (id, _) => ParagraphBlock(id: id, spans: spans));
      element = null;
    });
  }

  /// Adds the block [build] makes to [scope], within the policy limits.
  ///
  /// [build] gets the block's id and the scope for its children, and may
  /// return null to drop the block.
  void _add(
    _Scope scope,
    dom.Element? element,
    Block? Function(String id, _Scope inner) build,
  ) {
    final path = scope.nextPath;
    if (scope.depth > policy.maxDepth) {
      if (_budget > 0) {
        if (policy.placeholder(id: path, source: 'depth') case final stub?) {
          _budget--;
          scope.blocks.add(stub);
        }
      }
      return;
    }
    if (_budget <= 0) return;
    _budget--;
    final wrapperId = _wrapperId;
    final id = _id(element, path);
    final block = build(id, scope.inner(path));
    if (block == null) {
      _budget++;
      _authoredIds.remove(id);
      _wrapperId = wrapperId;
    } else {
      scope.blocks.add(block);
    }
  }

  /// The id of the next block, read from [element] and placed at [path].
  String _id(dom.Element? element, String path) {
    final id = _authoredId(element) ?? _wrapperId ?? path;
    // The first block in a wrapper is the only one that stands for it.
    _wrapperId = null;
    if (id != path) _authoredIds.add(id);
    return id;
  }

  /// The `id` attribute of [element], when a block can have it.
  String? _authoredId(dom.Element? element) {
    final id = element?.attributes['id']?.trim() ?? '';
    // Generated ids are reserved, so a later block can always use its own.
    return id.isEmpty ||
            generatedBlockId.hasMatch(id) ||
            _authoredIds.contains(id)
        ? null
        : id;
  }

  /// Runs [read], which reads the content of [wrapper], an element that is
  /// no block of its own, so that the first block in it can take its id.
  void _inWrapper(dom.Element wrapper, void Function() read) {
    final outer = _wrapperId;
    _wrapperId = _authoredId(wrapper) ?? outer;
    read();
    // Without a block inside, the next one is still the first of `outer`.
    if (_wrapperId != null) _wrapperId = outer;
  }

  /// Keeps a placeholder for [element] when the policy keeps them.
  ///
  /// The placeholder of a frame or media element also carries the `url` of
  /// its `src` (or its first `source` child's) when the policy allows that
  /// as a link, so a renderer can offer to open the video or page.
  void _placeholder(_Scope scope, _Text text, dom.Element element) {
    if (!policy.keepPlaceholders) return;
    text.flush();
    final source = element.localName ?? '';
    final src =
        element.attributes['src'] ??
        element.children
            .firstWhereOrNull((child) => child.localName == 'source')
            ?.attributes['src'];
    final url = src == null || !_framed.contains(source)
        ? null
        : policy.link(src);
    _add(scope, null, (id, _) {
      final stub = policy.placeholder(id: id, source: source);
      if (stub == null || url == null) return stub;
      return EmbedBlock(
        id: id,
        type: stub.type,
        attributes: {...stub.attributes, 'url': '$url'},
      );
    });
  }

  void _node(
    dom.Node node,
    _Scope scope,
    _Text text,
    _Style inherited,
    int level,
  ) {
    if (node is dom.Text) {
      text.spans.text(node.data, inherited);
      return;
    }
    if (node is! dom.Element || level > _maxElementDepth) return;
    final tag = node.localName ?? '';
    final next = level + 1;

    void children(_Style style) {
      for (final child in node.nodes) {
        _node(child, scope, text, style, next);
      }
    }

    if (_skipped.contains(tag)) return;
    if (_mathOf(node) case final math? when _reads(tag)) {
      final style = inherited.css(node);
      if (!math.isDisplay) {
        text.spans.math(math.tex, style);
      } else if (math.tex.isNotEmpty) {
        // As a block, display math ends the paragraph around it.
        text.flush();
        _add(scope, node, (id, _) => MathBlock(id: id, tex: math.tex));
      }
      return;
    }
    if (adapter.blockedTags.contains(tag) || _media.contains(tag)) {
      _placeholder(scope, text, node);
      return;
    }
    if (_markTags[tag] case final mark?) {
      children(inherited.mark(mark).css(node));
      return;
    }
    final style = inherited.css(node);
    switch (tag) {
      case 'br':
        text.spans.lineBreak(style);
      case 'a':
        final href = node.attributes['href'];
        // A rejected or missing href keeps the text without a link.
        children(_Style(style.marks, href == null ? null : policy.link(href)));
      case 'img':
        // Images are blocks in the model, so an inline image ends the
        // paragraph around it.
        text.flush();
        _image(node, scope, style.link);
      case 'p':
        text.flush();
        _inline(node, scope, style, next, _paragraphs(scope, node));
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        text.flush();
        final level = int.parse(tag.substring(1));
        var owner = node as dom.Element?;
        final heading = _Text((spans) {
          _add(
            scope,
            owner,
            (id, _) => HeadingBlock(id: id, level: level, spans: spans),
          );
          owner = null;
        });
        _inline(node, scope, style, next, heading);
      case 'ul' || 'ol':
        text.flush();
        _list(node, scope, next);
      case 'blockquote':
        text.flush();
        _add(scope, node, (id, inner) {
          _flow(node.nodes, inner, next);
          return QuoteBlock(id: id, children: inner.blocks);
        });
      case 'pre':
        text.flush();
        _add(
          scope,
          node,
          (id, _) =>
              CodeBlock(id: id, text: _code(node), language: _lang(node)),
        );
      case 'hr':
        text.flush();
        _add(scope, node, (id, _) => DividerBlock(id: id));
      case 'table':
        text.flush();
        _table(node, scope, next);
      case 'details':
        text.flush();
        _details(node, scope, next);
      case 'div' || 'aside' when _tone(node) != null:
        text.flush();
        _callout(node, _tone(node)!, scope, next);
      case 'div' when node.attributes.containsKey('data-tagflow-embed'):
        text.flush();
        _embed(node, scope, text, style, next);
      case 'dt':
        // The model has no definition list: a term becomes a bold
        // paragraph and its description the paragraphs that follow.
        text.flush();
        _inWrapper(node, () {
          children(style.mark(Mark.strong));
          text.flush();
        });
      case _ when _blockTransparent.contains(tag):
        text.flush();
        _inWrapper(node, () {
          children(style);
          text.flush();
        });
      default:
        children(style);
    }
  }

  /// Reads the children of [element] into [text], then flushes it.
  void _inline(
    dom.Element element,
    _Scope scope,
    _Style style,
    int level,
    _Text text,
  ) {
    for (final child in element.nodes) {
      _node(child, scope, text, style, level);
    }
    text.flush();
  }

  void _image(dom.Element element, _Scope scope, Uri? link) {
    final src = element.attributes['src'];
    final url = src == null ? null : policy.image(src);
    _add(scope, element, (id, _) {
      if (url == null) return policy.placeholder(id: id, source: 'image');
      return ImageBlock(
        id: id,
        url: url,
        alt: element.attributes['alt'] ?? '',
        link: link,
        width: readPixels(element.attributes['width']),
        height: readPixels(element.attributes['height']),
      );
    });
  }

  void _list(dom.Element element, _Scope scope, int level) {
    _add(scope, element, (id, inner) {
      for (final child in element.children) {
        // Stray elements in a list, such as a nested `ul` written without
        // its `li`, are read as items of their own.
        _item(child, inner, level + 1);
      }
      if (inner.blocks.isEmpty) return null;
      return ListBlock(
        id: id,
        ordered: element.localName == 'ol',
        // `reversed` and the `value` of an item are not modeled.
        start: int.tryParse(element.attributes['start']?.trim() ?? '') ?? 1,
        // A placeholder for an item that is too deep can't be in a list.
        items: [...inner.blocks.whereType<ListItem>()],
      );
    });
  }

  void _item(dom.Element element, _Scope scope, int level) {
    final box = _taskBox(element);
    _add(scope, element, (id, inner) {
      final nodes = element.localName == 'li'
          ? element.nodes
          : <dom.Node>[element];
      _flow(nodes, inner, level);
      return ListItem(
        id: id,
        children: inner.blocks,
        checked: box?.attributes.containsKey('checked'),
      );
    });
  }

  /// The checkbox that starts [item], looking through a leading paragraph
  /// or label, or null when this is not a task item.
  ///
  /// The box is removed from the tree, so it is not read again.
  dom.Element? _taskBox(dom.Element item) {
    if (item.localName != 'li') return null;
    var parent = item;
    while (true) {
      final first = parent.nodes.firstWhereOrNull(
        (node) => node is! dom.Text || node.data.trim().isNotEmpty,
      );
      if (first is! dom.Element) return null;
      final tag = first.localName;
      if (tag == 'input') {
        if (first.attributes['type']?.toLowerCase() != 'checkbox') return null;
        first.remove();
        return first;
      }
      if (tag != 'p' && tag != 'label' && tag != 'span') return null;
      parent = first;
    }
  }

  void _table(dom.Element table, _Scope scope, int level) {
    // HTML has no caption in the model: it becomes a paragraph before the
    // table.
    for (final caption in table.children) {
      if (caption.localName == 'caption') _flow(caption.nodes, scope, level);
    }
    // The groups of rows, which no cell reaches out of.
    final head = <List<dom.Element>>[];
    final body = <List<dom.Element>>[];
    final foot = <List<dom.Element>>[];
    for (final child in table.children) {
      final group = switch (child.localName) {
        'thead' => head,
        // The parser puts rows without a group into a `tbody`.
        'tbody' => body,
        'tfoot' => foot,
        _ => null,
      };
      group?.add([
        for (final row in child.children)
          if (row.localName == 'tr') row,
      ]);
    }
    final groups = [...head, ...body, ...foot];
    final rows = groups.flattened.toList();
    if (rows.isEmpty) return;

    _add(scope, table, (id, inner) {
      var grid = _spannedGrid(groups) ?? rows.map(_cells).toList();
      final width = grid.map((row) => row.length).max;
      if (width == 0) return null;
      // One long row makes every other row as long, so a table ends where it
      // has too many slots, as GitHub's Markdown tables do.
      grid = grid.take(max(1, _maxSlots ~/ width)).toList();
      var headerRows = head.flattened.length;
      if (head.isEmpty) {
        // Without a `thead`, leading rows of only `th` cells are headers.
        headerRows = rows.takeWhile((row) {
          final cells = _cells(row);
          return cells.isNotEmpty &&
              cells.every((cell) => cell.localName == 'th');
        }).length;
      }
      final first = grid.first;
      final empty = TableCell(children: const []);
      // A cell that fills several slots is read in the first one.
      final seen = <dom.Element>{};
      return TableBlock(
        id: id,
        columns: [
          for (var c = 0; c < width; c++) _alignment(first.elementAtOrNull(c)),
        ],
        headerRows: min(headerRows, grid.length),
        rows: [
          for (final (r, row) in grid.indexed)
            [
              for (final (c, cell) in row.indexed)
                if (cell != null && seen.add(cell))
                  TableCell(
                    children: _cell(
                      cell,
                      _Scope('${inner.path}.$r.$c', inner.depth),
                      level,
                    ),
                  )
                else
                  empty,
              for (var i = row.length; i < width; i++) empty,
            ],
        ],
      );
    });
  }

  List<dom.Element> _cells(dom.Element row) => [
    for (final cell in row.children)
      if (cell.localName == 'td' || cell.localName == 'th') cell,
  ];

  /// The cell that fills each slot of the rows in [groups], or null for a
  /// slot that none does.
  ///
  /// Follows the HTML table model, except that a cell takes the slots it
  /// shares with one reaching down from above. Returns null, so that the
  /// spans are ignored, when they make a table of more than [_maxSlots].
  List<List<dom.Element?>>? _spannedGrid(List<List<dom.Element>> groups) {
    final grid = <List<dom.Element?>>[];
    var slots = 0;
    var width = 0;
    for (final group in groups) {
      // The cells that reach further down, by column, with how far.
      final above = <int, (dom.Element, int)>{};
      for (final (index, row) in group.indexed) {
        final filled = <dom.Element?>[];
        void takeAbove() {
          final column = filled.length;
          final reaching = above.remove(column);
          if (reaching case (final cell, final rows) when rows > 1) {
            above[column] = (cell, rows - 1);
          }
          filled.add(reaching?.$1);
        }

        for (final cell in _cells(row)) {
          while (above.containsKey(filled.length)) {
            takeAbove();
          }
          final columns = max(1, min(_span(cell, 'colspan'), _maxColumnSpan));
          final left = group.length - index;
          final rows = switch (_span(cell, 'rowspan')) {
            0 => left,
            final span => min(span, left),
          };
          if (slots + filled.length + columns > _maxSlots) return null;
          for (var i = 0; i < columns; i++) {
            above.remove(filled.length);
            if (rows > 1) above[filled.length] = (cell, rows - 1);
            filled.add(cell);
          }
        }
        final reach = above.keys.maxOrNull ?? -1;
        while (filled.length <= reach) {
          takeAbove();
        }
        grid.add(filled);
        slots += filled.length;
        width = max(width, filled.length);
        if (slots > _maxSlots || width * grid.length > _maxSlots) return null;
      }
    }
    return grid;
  }

  List<Block> _cell(dom.Element cell, _Scope scope, int level) {
    _flow(cell.nodes, scope, level);
    return scope.blocks;
  }

  void _details(dom.Element element, _Scope scope, int level) {
    final summary = element.children.firstWhereOrNull(
      (child) => child.localName == 'summary',
    );
    _add(scope, element, (id, inner) {
      final spans = <Span>[];
      if (summary != null) {
        // Blocks inside the summary, which HTML allows only as headings,
        // are flattened into its text.
        final text = _Text(spans.addAll);
        for (final child in summary.nodes) {
          _summary(child, text, _Style.none, level);
        }
        text.flush();
      }
      _flow(
        element.nodes.where((node) => node != summary).toList(),
        inner,
        level,
      );
      return DisclosureBlock(
        id: id,
        // Browsers show "Details" when there is no summary.
        summary: spans.isEmpty ? [Span('Details')] : spans,
        initiallyExpanded: element.attributes.containsKey('open'),
        children: inner.blocks,
      );
    });
  }

  /// The tone of a callout element: `callout callout-<tone>` as
  /// `HtmlWriter` writes it, or `markdown-alert markdown-alert-<tone>` as
  /// GitHub renders an alert. Null for any other element.
  CalloutTone? _tone(dom.Element element) {
    final classes = element.classes;
    for (final prefix in const ['callout', 'markdown-alert']) {
      if (!classes.contains(prefix)) continue;
      for (final name in classes) {
        if (name.startsWith('$prefix-')) {
          if (_tones[name.substring(prefix.length + 1)] case final tone?) {
            return tone;
          }
        }
      }
    }
    return null;
  }

  void _callout(
    dom.Element element,
    CalloutTone tone,
    _Scope scope,
    int level,
  ) {
    final heading = element.children.firstOrNull;
    final hasTitle =
        heading != null &&
        (heading.classes.contains('callout-title') ||
            heading.classes.contains('markdown-alert-title'));
    _add(scope, element, (id, inner) {
      var title = <Span>[];
      if (hasTitle) {
        final text = _Text(title.addAll);
        for (final child in heading.nodes) {
          _summary(child, text, _Style.none, level);
        }
        text.flush();
        // GitHub writes the tone's name as the title of every alert.
        if (plainText(title).trim().toLowerCase() == tone.name) title = [];
      }
      _flow(
        element.nodes.where((node) => !hasTitle || node != heading).toList(),
        inner,
        level,
      );
      return CalloutBlock(
        id: id,
        tone: tone,
        title: title,
        children: inner.blocks,
      );
    });
  }

  /// Reads a `div` that `HtmlWriter` wrote for an [EmbedBlock]. The embed
  /// goes through the policy like a decoded one; a `div` with a malformed
  /// type is read as an ordinary `div`.
  void _embed(
    dom.Element element,
    _Scope scope,
    _Text text,
    _Style style,
    int level,
  ) {
    final type = element.attributes['data-tagflow-embed']!;
    if (!type.contains('.') || type.trim() != type) {
      for (final child in element.nodes) {
        _node(child, scope, text, style, level);
      }
      text.flush();
      return;
    }
    _add(scope, element, (id, inner) {
      if (!policy.allowsEmbed(type)) {
        return policy.placeholder(id: id, source: type);
      }
      _flow(element.nodes, inner, level);
      return EmbedBlock(
        id: id,
        type: type,
        attributes: checkedAttributes(
          policy,
          type,
          _jsonObject(element.attributes['data-tagflow-attributes']),
        ),
        children: inner.blocks,
      );
    });
  }

  /// Whether math in a [tag] element is read. The TeX in a script is data,
  /// so blocking scripts does not block it.
  bool _reads(String tag) =>
      tag == 'script' || !adapter.blockedTags.contains(tag);

  void _summary(dom.Node node, _Text text, _Style style, int level) {
    if (node is dom.Text) {
      text.spans.text(node.data, style);
      return;
    }
    if (node is! dom.Element || level > _maxElementDepth) return;
    final tag = node.localName ?? '';
    if (_mathOf(node) case final math? when _reads(tag)) {
      text.spans.math(math.tex, style.css(node));
      return;
    }
    if (_skipped.contains(tag) ||
        _media.contains(tag) ||
        adapter.blockedTags.contains(tag)) {
      return;
    }
    if (tag == 'br') {
      text.spans.lineBreak(style);
      return;
    }
    final next = switch (tag) {
      'a' => _Style(style.marks, switch (node.attributes['href']) {
        final href? => policy.link(href),
        null => null,
      }),
      _ => switch (_markTags[tag]) {
        final mark? => style.mark(mark),
        null => style,
      },
    }.css(node);
    for (final child in node.nodes) {
      _summary(child, text, next, level + 1);
    }
  }
}

/// Math found in an element.
typedef _Math = ({String tex, bool isDisplay});

/// Classes that MathJax 2 puts on what it renders. The TeX is in a script
/// next to it, so the rendered glyphs are read as nothing.
const _renderedMath = {
  'MathJax',
  'MathJax_Display',
  'MathJax_Preview',
  'MathJax_SVG',
  'MathJax_SVG_Display',
};

/// The math that [element] stands for, or null when it is something else or
/// its TeX source is not there.
_Math? _mathOf(dom.Element element) {
  switch (element.localName) {
    case 'math':
      final tex = _annotation(element);
      if (tex == null) return null;
      return (tex: tex, isDisplay: element.attributes['display'] == 'block');
    case 'mjx-container':
      final tex = _annotation(element);
      if (tex == null) return null;
      return (tex: tex, isDisplay: element.attributes['display'] == 'true');
    case 'script':
      final type = element.attributes['type']?.toLowerCase() ?? '';
      if (!type.startsWith('math/tex')) return null;
      return (
        tex: trimTex(element.text),
        isDisplay: type.contains('mode=display'),
      );
  }
  if (!element.attributes.containsKey('class')) return null;
  final classes = element.classes;
  if (classes.contains('math')) {
    final isDisplay =
        classes.contains('math-display') || classes.contains('display');
    if (!isDisplay &&
        !classes.contains('math-inline') &&
        !classes.contains('inline')) {
      return null;
    }
    if (_annotation(element) case final tex?) {
      return (tex: tex, isDisplay: isDisplay);
    }
    // Elements inside mean math already set in HTML, not TeX.
    if (element.children.isNotEmpty) return null;
    final text = element.text.trim();
    for (final delimiter in MathDelimiter.values) {
      if (delimiter.unwrap(text) case final tex?) {
        return (tex: tex, isDisplay: isDisplay);
      }
    }
    return (tex: trimTex(element.text), isDisplay: isDisplay);
  }
  final isDisplay = classes.contains('katex-display');
  if (isDisplay || classes.contains('katex')) {
    final tex = _annotation(element);
    return tex == null ? null : (tex: tex, isDisplay: isDisplay);
  }
  return classes.any(_renderedMath.contains)
      ? (tex: _annotation(element) ?? '', isDisplay: false)
      : null;
}

/// The TeX source annotated inside [element], or null when there is none.
String? _annotation(dom.Element element) {
  final open = [element];
  final searched = <dom.Element>[];
  while (open.isNotEmpty) {
    final next = open.removeLast();
    if (_withoutTex[next] ?? false) continue;
    if (next.localName == 'annotation' &&
        next.attributes['encoding'] == 'application/x-tex') {
      return trimTex(next.text);
    }
    searched.add(next);
    open.addAll(next.children);
  }
  for (final element in searched) {
    _withoutTex[element] = true;
  }
  return null;
}

/// The elements with no annotation in them, so that math elements nested in
/// each other are searched once.
final _withoutTex = Expando<bool>();

/// The text of a `pre` element. The parser already drops a newline right
/// after the start tag, as the HTML spec says; one trailing newline is also
/// dropped, since a code block has no trailing blank line.
String _code(dom.Element pre) {
  final buffer = StringBuffer();
  // The nodes to read, the next one last.
  final open = <dom.Node>[pre];
  while (open.isNotEmpty) {
    final node = open.removeLast();
    if (node is dom.Text) {
      buffer.write(node.data);
    } else if (node is dom.Element && node.localName == 'br') {
      // Some editors break lines in `pre` with `br` instead of newlines.
      buffer.write('\n');
    } else {
      open.addAll(node.nodes.reversed);
    }
  }
  final text = buffer.toString();
  return text.endsWith('\n') ? text.substring(0, text.length - 1) : text;
}

/// The language from a `language-x` or `lang-x` class on a `pre` or its
/// `code` child.
String? _lang(dom.Element pre) {
  final code = pre.children.firstWhereOrNull((e) => e.localName == 'code');
  for (final element in [pre, ?code]) {
    for (final name in element.classes) {
      for (final prefix in const ['language-', 'lang-']) {
        if (name.startsWith(prefix) && name.length > prefix.length) {
          return name.substring(prefix.length);
        }
      }
    }
  }
  return null;
}

/// The `colspan` or `rowspan` attribute [name] of a table [cell].
int _span(dom.Element cell, String name) {
  final digits = _digits.firstMatch(cell.attributes[name] ?? '')?[1];
  return digits == null ? 1 : int.parse(digits);
}

/// The alignment of a table column from its first cell's `align` attribute
/// or `text-align` style.
ColumnAlignment _alignment(dom.Element? cell) {
  if (cell == null) return ColumnAlignment.start;
  final style = RegExp(r'text-align\s*:\s*([a-z-]+)')
      .firstMatch(cell.attributes['style']?.toLowerCase() ?? '')
      ?.group(1);
  return switch (style ?? cell.attributes['align']?.trim().toLowerCase()) {
    'center' || '-webkit-center' => ColumnAlignment.center,
    // `right` is the end only in left-to-right text, the common case.
    'end' || 'right' => ColumnAlignment.end,
    _ => ColumnAlignment.start,
  };
}

/// The JSON object in [raw], or an empty map when it is missing, not a JSON
/// object, or one the JSON codec would reject.
Map<String, Object?> _jsonObject(String? raw) {
  if (raw == null) return const {};
  try {
    final value = jsonDecode(raw);
    checkJson(value);
    return value is Map<String, Object?> ? value : const {};
  } on FormatException {
    return const {};
  } on DecodeException {
    return const {};
  }
}
