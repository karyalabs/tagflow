// HTML fixtures are split mid-markup, where a space would change them.
// ignore_for_file: missing_whitespace_between_adjacent_strings

import 'package:tagflow/html.dart';
import 'package:tagflow/tagflow.dart';
import 'package:test/test.dart';

const _reader = HtmlAdapter(policy: ContentPolicy(keepPlaceholders: true));
const _writer = HtmlWriter(policy: ContentPolicy(keepPlaceholders: true));

/// Block [json] without ids, to compare documents whose adapters
/// number blocks differently.
Object? _withoutIds(Object? json) => switch (json) {
  final Map<String, Object?> map => {
    for (final MapEntry(:key, :value) in map.entries)
      if (key != 'id') key: _withoutIds(value),
  },
  final List<Object?> list => [for (final item in list) _withoutIds(item)],
  _ => json,
};

void main() {
  group('HtmlWriter round trips', () {
    const html = {
      'text':
          '<h2 id="intro">Hi &amp; <em>bye</em></h2><p>a <b>b <i>c</i></b> '
          '<u>u</u><s>s</s><sup>1</sup><sub>2</sub> <code>&lt;x&gt;</code> '
          '<a href="https://a.dev/?q=&quot;x&quot;">link</a><br>next</p>',
      'lists and tasks':
          '<ol start="3"><li>one<ul><li>nested</li></ul></li><li><p>a</p>'
          '<p>b</p></li></ol><ul><li><input type="checkbox" checked> done'
          '</li><li><input type="checkbox"> open</li></ul>',
      'quotes, callouts and disclosures':
          '<blockquote><p>q</p></blockquote>'
          '<div class="markdown-alert markdown-alert-warning">'
          '<p class="markdown-alert-title">Warning</p><p>careful</p></div>'
          '<aside class="callout callout-tip"><p class="callout-title">Psst'
          '</p><p>x</p></aside>'
          '<details open><summary>More</summary><p>hidden</p></details>',
      'code, images and dividers':
          '<pre><code class="language-dart">\nif (a &lt; b) {}\n\n</code>'
          '</pre><pre>plain<br>lines</pre><hr>'
          '<img src="https://a.dev/c.png" alt="A &quot;cat&quot;" width="20"'
          ' height="10.5"><a href="https://a.dev"><img src="https://a.dev/i"'
          ' id="ci"></a>',
      'math':
          r'<p>a <b><span class="math math-inline">\(x &lt; y\)</span></b>'
          r'<span class="math math-inline">\(z\)</span></p>'
          '<div class="math math-display" id="eq">\\[a\n&amp; b\\]</div>',
      'tables':
          '<table><thead><tr><th>a</th><th align="center">b</th>'
          '<th style="text-align: right">c</th></tr></thead><tbody><tr>'
          '<td>1</td><td><p>x</p><p>y</p></td><td></td></tr></tbody></table>',
      'embeds and placeholders':
          '<div data-tagflow-embed="acme.chart@1" '
          'data-tagflow-attributes=\'{"n":[1,2]}\'><p>fallback</p></div>'
          '<video src="https://a.dev/v.mp4"></video>',
    };
    for (final MapEntry(key: name, value: source) in html.entries) {
      test('should round trip $name from HTML', () {
        final document = _reader.parse(source);
        final written = _writer.write(document);
        expect(_reader.parse(written).blocks, document.blocks, reason: written);
      });
    }

    const markdown = {
      'text':
          '# Title\n\nPlain **bold *both*** ~~gone~~ `code` [a](https://a.dev)'
          '  \nline <u>u</u> H<sub>2</sub>O',
      'lists': '- [ ] open\n- [x] done\n  - nested\n\n3. three\n4. four',
      'alerts and details':
          '> [!CAUTION]\n> hot\n\n<details>\n<summary>Why</summary>\n\n'
          '> quoted\n\n</details>',
      'code, tables and images':
          '```js\nlet a = "<b>";\n```\n\n| a | b |\n| :-: | --: |\n| 1 | 2 |'
          '\n\n![cat](https://a.dev/c.png)',
    };
    for (final MapEntry(key: name, value: source) in markdown.entries) {
      test('should round trip $name from Markdown', () {
        final document = const MarkdownAdapter().parse(source);
        final written = _writer.write(document);
        expect(
          _withoutIds(TagflowJson.encodeBlocks(_reader.parse(written).blocks)),
          _withoutIds(TagflowJson.encodeBlocks(document.blocks)),
          reason: written,
        );
      });
    }
  });

  test('should write semantic, escaped HTML', () {
    final document = TagflowDocument(
      blocks: [
        ParagraphBlock(
          id: 'b0',
          spans: [
            Span('<script>&', marks: const {Mark.strong}),
            Span(' go', link: Uri.parse('https://a.dev/?a=1&b="2"')),
          ],
        ),
        ListBlock(
          id: 'todo',
          items: [
            ListItem(
              id: 'b1.0',
              checked: true,
              children: [
                ParagraphBlock(id: 'b1.0.0', spans: [Span('ship')]),
              ],
            ),
          ],
        ),
        CalloutBlock(
          id: 'b2',
          tone: CalloutTone.note,
          children: [
            ParagraphBlock(id: 'b2.0', spans: [Span('n')]),
          ],
        ),
        EmbedBlock(id: 'b3', type: 'acme.map', attributes: const {'q': "'"}),
      ],
    );
    expect(
      const HtmlWriter(openLinksInNewTab: true).write(document),
      '<p><strong>&lt;script&gt;&amp;</strong><a '
      'href="https://a.dev/?a=1&amp;b=%222%22" target="_blank" '
      'rel="noopener noreferrer"> go</a></p>\n'
      '<ul id="todo" class="contains-task-list">\n'
      '<li class="task-list-item"><input type="checkbox" disabled checked> '
      'ship</li>\n</ul>\n'
      '<aside class="callout callout-note">\n<p>n</p>\n</aside>\n'
      '<div data-tagflow-embed="acme.map" '
      'data-tagflow-attributes="{&quot;q&quot;:&quot;&#39;&quot;}"></div>\n',
    );
  });

  test('should write math the way MathJax and KaTeX find it', () {
    final document = TagflowDocument(
      blocks: [
        ParagraphBlock(
          id: 'b0',
          spans: [
            Span('a<b', marks: const {Mark.math, Mark.code, Mark.strong}),
          ],
        ),
        MathBlock(id: 'b1', tex: 'x'),
      ],
    );
    expect(
      const HtmlWriter().write(document),
      r'<p><strong><span class="math math-inline">\(a&lt;b\)</span></strong>'
      '</p>\n'
      r'<div class="math math-display">\[x\]</div>'
      '\n',
    );
  });

  test('should write rel values in a fixed order', () {
    final document = TagflowDocument(
      blocks: [
        ParagraphBlock(
          id: 'b0',
          spans: [Span('x', link: Uri.parse('https://a.dev'))],
        ),
      ],
    );
    expect(
      const HtmlWriter(linkRel: {LinkRel.ugc, LinkRel.nofollow})
          .write(document),
      '<p><a href="https://a.dev" rel="nofollow ugc">x</a></p>\n',
    );
  });

  test('should apply the policy to documents built in code', () {
    final document = TagflowDocument(
      blocks: [
        ParagraphBlock(
          id: 'b0',
          spans: [Span('x', link: Uri.parse('javascript:alert(1)'))],
        ),
        ImageBlock(id: 'b1', url: Uri.parse('data:image/png;base64,AA')),
        ImageBlock(
          id: 'b2',
          url: Uri.parse('https://a.dev/i'),
          link: Uri.parse('javascript:alert(1)'),
        ),
      ],
    );
    expect(
      const HtmlWriter().write(document),
      '<p>x</p>\n<img src="https://a.dev/i" alt="">\n',
    );
  });

  test('should write an empty document as empty text', () {
    expect(const HtmlWriter().write(TagflowDocument.empty()), '');
  });
}
