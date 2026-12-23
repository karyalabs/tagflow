import 'package:markdown/markdown.dart' as md;
import 'package:meta/meta.dart';

/// A start or end tag in raw HTML, such as `<a href="...">` or `</details>`.
///
/// Read by a hand-written scan rather than a regular expression: raw HTML is
/// untrusted, and the scan passes over each character once.
@internal
final class HtmlTag {
  HtmlTag._(this._html, this.start, this._nameEnd, this.end)
    : name = nameAt(_html, start)!;

  final String _html;
  final int _nameEnd;

  /// The offset of the `<`.
  final int start;

  /// The offset after the `>`.
  final int end;

  /// The name of the element, in lower case.
  final String name;

  /// The tag as it is written.
  String get source => _html.substring(start, end);

  /// Whether this is an end tag.
  bool get isClosing => _html.startsWith('/', start + 1);

  /// The attributes by lower-case name, with character references decoded.
  /// The first of two with the same name counts.
  late final Map<String, String> attributes = () {
    final attributes = <String, String>{};
    _readAttributes(_html, _nameEnd, attributes);
    return attributes;
  }();

  /// The tag at [start] of [html], or null when none starts there or it
  /// never ends.
  ///
  /// As the HTML specification has it, a `>` in a quoted attribute value
  /// does not end the tag.
  static HtmlTag? readAt(String html, int start) {
    if (!_startsTag(html, start)) return null;
    final nameEnd = _endOfName(html, _startOfName(html, start));
    final end = _readAttributes(html, nameEnd);
    return end == null ? null : HtmlTag._(html, start, nameEnd, end);
  }

  /// The lower-case name of the tag that starts at [start] of [html], or
  /// null when none starts there. The tag may still be unfinished.
  static String? nameAt(String html, int start) {
    if (!_startsTag(html, start)) return null;
    final from = _startOfName(html, start);
    return html.substring(from, _endOfName(html, from)).toLowerCase();
  }

  /// The tags of [html] after [start] in order, except those inside comments
  /// and inside elements that hold only text, such as `script`.
  static Iterable<HtmlTag> allIn(String html, [int start = 0]) sync* {
    var at = start;
    while ((at = html.indexOf('<', at)) >= 0) {
      if (html.startsWith('<!', at) || html.startsWith('<?', at)) {
        final close = html.startsWith('<!--', at) ? '-->' : '>';
        // `<!-->` is a whole comment.
        final end = html.indexOf(close, at + 2);
        if (end < 0) return;
        at = end + close.length;
      } else if (!_startsTag(html, at)) {
        at++;
      } else {
        final tag = readAt(html, at);
        // A browser drops a tag that never ends, with all it swallowed.
        if (tag == null) return;
        yield tag;
        at = tag.end;
        if (!tag.isClosing && _textElements.contains(tag.name)) {
          final close = _closingTag(html, tag.name, at);
          if (close < 0) return;
          at = close;
        }
      }
    }
  }
}

/// Whether [name], in lower case, is an element of the HTML standard, or an
/// obsolete one that still formats text.
///
/// Text is full of other things in angle brackets, such as `List<int>` and
/// `<your-name>`.
@internal
bool isHtmlElement(String name) => _elements.contains(name);

/// Whether the tag at [start] of Markdown [text] is text rather than HTML:
/// one of no HTML element, or one that is written like the name of a type.
///
/// HTML does not care about case, but people who write tags do: `<br>` and
/// `<BR>` are HTML, and `<Button>` and `List<A>` are code. A name with a
/// capital and a small letter is a type, except for a tag that formats text,
/// as in `<Kbd>Ctrl</Kbd>`. After a letter or digit such a tag, and one of a
/// single capital, is a type argument unless its end tag follows, as in
/// `H<Sub>2</Sub>O`, or it is a `<Br>` or has attributes.
@internal
bool isTextTag(String text, int start) {
  final lower = HtmlTag.nameAt(text, start);
  if (lower == null) return false;
  if (!isHtmlElement(lower)) return true;
  final from = _startOfName(text, start);
  final end = from + lower.length;
  final name = text.substring(from, end);
  final isLetter = name.length == 1;
  if (name == lower || !isLetter && name == name.toUpperCase()) return false;
  if (!isLetter && !_formatting.contains(lower)) return true;
  if (text.startsWith('/', start + 1)) return false;
  return start > 0 &&
      _wordEnd.hasMatch(text[start - 1]) &&
      lower != 'br' &&
      text.startsWith('>', end) &&
      !text.startsWith(RegExp('[^<>]*</$name>'), end + 1);
}

final _wordEnd = RegExp(r'[\p{L}\p{N}_]', unicode: true);

/// Whether [line] starts with a tag that is text, see [isTextTag].
@internal
bool startsTextTag(String line) =>
    isTextTag(line, line.length - line.trimLeft().length);

/// Reads a `width` or `height` attribute in pixels. Percentages are not
/// modeled, so they read as unknown, as do sizes no image can have.
@internal
double? readPixels(String? raw) {
  if (raw == null || raw.trim().endsWith('%')) return null;
  final match = _dimension.firstMatch(raw);
  final size = match == null ? 0.0 : double.parse(match[1]!);
  return size > 0 && size.isFinite ? size : null;
}

final _dimension = RegExp(r'^\s*(\d+(?:\.\d+)?)');

/// [size] as [readPixels] reads it.
@internal
String writePixels(double size) =>
    size == size.roundToDouble() ? '${size.round()}' : '$size';

const _elements = {
  'a', 'abbr', 'address', 'area', 'article', 'aside', 'audio', 'b', //
  'base', 'bdi', 'bdo', 'blockquote', 'body', 'br', 'button', 'canvas',
  'caption', 'cite', 'code', 'col', 'colgroup', 'data', 'datalist', 'dd',
  'del', 'details', 'dfn', 'dialog', 'div', 'dl', 'dt', 'em', 'embed',
  'fieldset', 'figcaption', 'figure', 'footer', 'form', 'h1', 'h2', 'h3',
  'h4', 'h5', 'h6', 'head', 'header', 'hgroup', 'hr', 'html', 'i', 'iframe',
  'img', 'input', 'ins', 'kbd', 'label', 'legend', 'li', 'link', 'main',
  'map', 'mark', 'math', 'menu', 'meta', 'meter', 'nav', 'noscript',
  'object', 'ol', 'optgroup', 'option', 'output', 'p', 'picture', 'pre',
  'progress', 'q', 'rp', 'rt', 'ruby', 's', 'samp', 'script', 'search',
  'section', 'select', 'slot', 'small', 'source', 'span', 'strong', 'style',
  'sub', 'summary', 'sup', 'svg', 'table', 'tbody', 'td', 'template',
  'textarea', 'tfoot', 'th', 'thead', 'time', 'title', 'tr', 'track', 'u',
  'ul', 'var', 'video', 'wbr',
  // Obsolete, but still written to format text.
  'acronym', 'big', 'center', 'font', 'marquee', 'nobr', 'strike', 'tt',
};

/// The elements that Markdown adapters read, whose names are no type anyone
/// would write about in angle brackets.
const _formatting = {
  'br', 'code', 'del', 'details', 'em', 'img', 'ins', 'kbd', 'strike', //
  'strong', 'sub', 'summary', 'sup',
};

/// Elements whose content is text, in which `<` starts no tag.
const _textElements = {
  'iframe',
  'noembed',
  'noframes',
  'script',
  'style',
  'textarea',
  'title',
  'xmp',
};

bool _startsTag(String html, int start) {
  if (!html.startsWith('<', start)) return false;
  final at = _startOfName(html, start);
  if (at >= html.length) return false;
  final letter = html.codeUnitAt(at) | 0x20;
  return letter >= 0x61 && letter <= 0x7A;
}

int _startOfName(String html, int start) =>
    html.startsWith('/', start + 1) ? start + 2 : start + 1;

int _endOfName(String html, int from) {
  var i = from;
  while (i < html.length &&
      !_isSpace(html[i]) &&
      html[i] != '/' &&
      html[i] != '>' &&
      html[i] != '<') {
    i++;
  }
  return i;
}

bool _isSpace(String char) =>
    char == ' ' || char == '\n' || char == '\t' || char == '\r' || char == '\f';

int _skipSpace(String html, int from) {
  var i = from;
  while (i < html.length && _isSpace(html[i])) {
    i++;
  }
  return i;
}

/// Reads the attributes of a tag from [from], after its name, into [into].
/// Returns the offset after the `>`, or null when the tag never ends.
int? _readAttributes(String html, int from, [Map<String, String>? into]) {
  var i = from;
  while (i < html.length) {
    if (html[i] == '>') return i + 1;
    if (html[i] == '/' || _isSpace(html[i])) {
      i++;
      continue;
    }
    final nameStart = i++;
    while (i < html.length &&
        !_isSpace(html[i]) &&
        html[i] != '/' &&
        html[i] != '>' &&
        html[i] != '=') {
      i++;
    }
    final name = html.substring(nameStart, i);
    i = _skipSpace(html, i);
    var value = '';
    if (html.startsWith('=', i)) {
      i = _skipSpace(html, i + 1);
      if (i == html.length) return null;
      final quote = html[i];
      if (quote == '"' || quote == "'") {
        final close = html.indexOf(quote, i + 1);
        if (close < 0) return null;
        value = html.substring(i + 1, close);
        i = close + 1;
      } else {
        final start = i;
        while (i < html.length && !_isSpace(html[i]) && html[i] != '>') {
          i++;
        }
        value = html.substring(start, i);
      }
    }
    into?.putIfAbsent(name.toLowerCase(), () => _decode(value));
  }
  return null;
}

/// The offset of the tag that closes the text element [name], or -1.
int _closingTag(String html, String name, int from) {
  var at = html.indexOf('</', from);
  while (at >= 0 && HtmlTag.nameAt(html, at) != name) {
    at = html.indexOf('</', at + 2);
  }
  return at;
}

/// [value] with its character references decoded, as Markdown reads them.
String _decode(String value) => value.contains('&')
    ? _references.parseInline(value).map((node) => node.textContent).join()
    : value;

final _references = md.Document(
  extensionSet: md.ExtensionSet.none,
  inlineSyntaxes: [md.DecodeHtmlSyntax()],
  withDefaultInlineSyntaxes: false,
  encodeHtml: false,
);
