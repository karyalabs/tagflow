// HTML fixtures are split mid-markup, where a space would change them.
// ignore_for_file: missing_whitespace_between_adjacent_strings

import 'package:tagflow/html.dart';
import 'package:tagflow/tagflow.dart';
import 'package:test/test.dart';

List<Block> parse(String html, {ContentPolicy? policy}) =>
    HtmlAdapter(policy: policy ?? const ContentPolicy()).parse(html).blocks;

ParagraphBlock p(String id, List<Span> spans) =>
    ParagraphBlock(id: id, spans: spans);

final url = Uri.parse('https://a.dev');

String _mathml(String tex, [String attributes = '']) =>
    '<math $attributes><semantics><mrow><mi>$tex</mi></mrow><annotation '
    'encoding="application/x-tex">$tex</annotation></semantics></math>';

void main() {
  group('HtmlAdapter maps', () {
    final cases = <String, (String, List<Block>)>{
      'paragraphs and headings': (
        '<p>a</p><h2>b</h2>',
        [
          p('b0', [Span('a')]),
          HeadingBlock(id: 'b1', level: 2, spans: [Span('b')]),
        ],
      ),
      'inline marks, links and line breaks': (
        '<p><b>b</b><i>i</i><u>u</u><del>s</del><kbd>k</kbd><sup>1</sup>'
            '<sub>2</sub> <a href="https://a.dev"><em>x</em></a>y<br>z</p>',
        [
          p('b0', [
            Span('b', marks: const {Mark.strong}),
            Span('i', marks: const {Mark.emphasis}),
            Span('u', marks: const {Mark.underline}),
            Span('s', marks: const {Mark.strikethrough}),
            Span('k', marks: const {Mark.code}),
            Span('1', marks: const {Mark.superscript}),
            Span('2', marks: const {Mark.subscript}),
            Span(' '),
            Span('x', marks: const {Mark.emphasis}, link: url),
            Span('y\nz'),
          ]),
        ],
      ),
      'ordered lists with start and task items': (
        '<ol start="3"><li>a</li><li><input type="checkbox" checked> b</li> '
            '<li><p><input type="checkbox">c</p></li></ol>',
        [
          ListBlock(
            id: 'b0',
            ordered: true,
            start: 3,
            items: [
              ListItem(
                id: 'b0.0',
                children: [
                  p('b0.0.0', [Span('a')]),
                ],
              ),
              ListItem(
                id: 'b0.1',
                checked: true,
                children: [
                  p('b0.1.0', [Span('b')]),
                ],
              ),
              ListItem(
                id: 'b0.2',
                checked: false,
                children: [
                  p('b0.2.0', [Span('c')]),
                ],
              ),
            ],
          ),
        ],
      ),
      'blockquotes, code blocks and dividers': (
        '<blockquote>q</blockquote>'
            '<pre><code class="language-dart">a  b\n</code></pre><hr>',
        [
          QuoteBlock(
            id: 'b0',
            children: [
              p('b0.0', [Span('q')]),
            ],
          ),
          CodeBlock(id: 'b1', text: 'a  b', language: 'dart'),
          DividerBlock(id: 'b2'),
        ],
      ),
      'inline images hoisted out of the paragraph': (
        '<p>a <a href="https://a.dev"><b><img src="https://a.dev/i.png" '
            'alt="i" width="20" height="10"></b></a> b</p>',
        [
          p('b0', [Span('a')]),
          ImageBlock(
            id: 'b1',
            url: Uri.parse('https://a.dev/i.png'),
            alt: 'i',
            link: url,
            width: 20,
            height: 10,
          ),
          p('b2', [Span('b')]),
        ],
      ),
      'tables with leading th rows padded to the widest row': (
        '<table><tr><th>h1</th><th>h2</th></tr><tr><td>c</td></tr></table>',
        [
          TableBlock(
            id: 'b0',
            columns: const [ColumnAlignment.start, ColumnAlignment.start],
            headerRows: 1,
            rows: [
              [
                TableCell.text(id: 'b0.0.0.0', spans: [Span('h1')]),
                TableCell.text(id: 'b0.0.1.0', spans: [Span('h2')]),
              ],
              [
                TableCell.text(id: 'b0.1.0.0', spans: [Span('c')]),
                TableCell(children: const []),
              ],
            ],
          ),
        ],
      ),
      'details to an expanded disclosure': (
        '<details open><summary>More <b>info</b></summary><p>x</p></details>',
        [
          DisclosureBlock(
            id: 'b0',
            initiallyExpanded: true,
            summary: [
              Span('More '),
              Span('info', marks: const {Mark.strong}),
            ],
            children: [
              p('b0.0', [Span('x')]),
            ],
          ),
        ],
      ),
      'inline styles from editors, inside a Google Docs wrapper': (
        '<b style="font-weight:normal" id="docs-internal-guid-x"><p>'
            '<span style="font-weight:700">b</span><span style="font-style:'
            'italic;text-decoration:underline line-through">i</span>'
            '<span style="vertical-align:super">1</span>'
            '<strong style="font-weight: 400">n</strong></p></b>',
        [
          p('b0', [
            Span('b', marks: const {Mark.strong}),
            Span(
              'i',
              marks: const {Mark.emphasis, Mark.underline, Mark.strikethrough},
            ),
            Span('1', marks: const {Mark.superscript}),
            Span('n'),
          ]),
        ],
      ),
      'GitHub alerts and callout classes to callouts': (
        '<div class="markdown-alert markdown-alert-tip"><p '
            'class="markdown-alert-title"><svg></svg>Tip</p><p>t</p></div>'
            '<aside class="callout callout-caution"><p class="callout-title">'
            'Hot</p>c</aside>',
        [
          CalloutBlock(
            id: 'b0',
            tone: CalloutTone.tip,
            children: [
              p('b0.0', [Span('t')]),
            ],
          ),
          CalloutBlock(
            id: 'b1',
            tone: CalloutTone.caution,
            title: [Span('Hot')],
            children: [
              p('b1.0', [Span('c')]),
            ],
          ),
        ],
      ),
      'blank editor paragraphs dropped and definition terms in bold': (
        '<p>&nbsp;</p><p><br></p><dl><dt>Term</dt><dd>Meaning</dd></dl>',
        [
          p('b0', [
            Span('Term', marks: const {Mark.strong}),
          ]),
          p('b1', [Span('Meaning')]),
        ],
      ),
      'pre without code, broken with br': (
        '<pre>a<br>  b</pre>',
        [CodeBlock(id: 'b0', text: 'a\n  b')],
      ),
      'figures to an image and a caption paragraph': (
        '<figure><img src="https://a.dev/i.png" alt="i"><figcaption>A '
            '<i>cat</i></figcaption></figure>',
        [
          ImageBlock(id: 'b0', url: Uri.parse('https://a.dev/i.png'), alt: 'i'),
          p('b1', [
            Span('A '),
            Span('cat', marks: const {Mark.emphasis}),
          ]),
        ],
      ),
      'column alignment from align and text-align': (
        '<table><tr><td align="center">a</td><td style="text-align:right">'
            'b</td><td style="text-align: end">c</td></tr></table>',
        [
          TableBlock(
            id: 'b0',
            columns: const [
              ColumnAlignment.center,
              ColumnAlignment.end,
              ColumnAlignment.end,
            ],
            rows: [
              [
                TableCell.text(id: 'b0.0.0.0', spans: [Span('a')]),
                TableCell.text(id: 'b0.0.1.0', spans: [Span('b')]),
                TableCell.text(id: 'b0.0.2.0', spans: [Span('c')]),
              ],
            ],
          ),
        ],
      ),
      'embed elements to embeds': (
        '<div data-tagflow-embed="acme.chart@1" '
            'data-tagflow-attributes=\'{"n":1}\'><p>x</p></div>'
            '<div data-tagflow-embed="no type">y</div>',
        [
          EmbedBlock(
            id: 'b0',
            type: 'acme.chart@1',
            attributes: const {'n': 1},
            children: [
              p('b0.0', [Span('x')]),
            ],
          ),
          p('b1', [Span('y')]),
        ],
      ),
      'pandoc, KaTeX, MathML and MathJax 2 output to math': (
        r'<p>a <span class="math inline">\(x\)</span> <span class="katex">'
            '<span class="katex-mathml">${_mathml('y')}</span>'
            '<span class="katex-html" aria-hidden="true">y</span></span>, '
            '${_mathml('z')}<span class="MathJax">w</span>'
            '<script type="math/tex">w</script></p>'
            r'<span class="math display">\[p\]</span>'
            '<span class="katex-display"><span class="katex">${_mathml('q')}'
            'q</span></span>${_mathml('r', 'display="block"')}'
            '<script type="math/tex; mode=display">s</script>',
        [
          p('b0', [
            Span('a '),
            for (final (tex, after) in [
              ('x', ' '),
              ('y', ', '),
              ('z', ''),
            ]) ...[
              Span(tex, marks: const {Mark.math}),
              if (after.isNotEmpty) Span(after),
            ],
            Span('w', marks: const {Mark.math}),
          ]),
          for (final (index, tex) in ['p', 'q', 'r', 's'].indexed)
            MathBlock(id: 'b${index + 1}', tex: tex),
        ],
      ),
      'math without its TeX as before': (
        '<p><span class="math inline"><em>x</em></span> <math><mi>y</mi></math>'
            '</p>',
        [
          p('b0', [
            Span('x', marks: const {Mark.emphasis}),
          ]),
        ],
      ),
      'what follows an svg, also one that never ends': (
        '<p>a <svg><title/><path/></svg>b</p><svg><p>c</p>',
        [
          p('b0', [Span('a b')]),
          p('b1', [Span('c')]),
        ],
      ),
      'loose and transparent content into paragraphs': (
        'a <span>b</span><div>c</div><section><p>d</p></section>',
        [
          p('b0', [Span('a b')]),
          p('b1', [Span('c')]),
          p('b2', [Span('d')]),
        ],
      ),
    };
    for (final MapEntry(key: name, value: (html, blocks)) in cases.entries) {
      test(name, () => expect(parse(html), blocks));
    }
  });

  test('should keep cells in their columns next to merged ones', () {
    final cases = {
      '<tr><td colspan=2>a<td>b<tr><td rowspan=0>c<td>d<td>e<tr><td>f': [
        ['a', '', 'b'],
        ['c', 'd', 'e'],
        ['', 'f', ''],
      ],
      // A cell does not reach into the next group of rows.
      '<thead><tr><th rowspan=9>a<th>b<tbody><tr><td>c<td>d': [
        ['a', 'b'],
        ['c', 'd'],
      ],
      '<tr><td rowspan=2 colspan=2>a<td>b<tr><td>c': [
        ['a', '', 'b'],
        ['', '', 'c'],
      ],
    };
    for (final MapEntry(key: html, value: rows) in cases.entries) {
      final table = parse('<table>$html</table>').single as TableBlock;
      expect([
        for (final row in table.rows)
          [
            for (final cell in row)
              const PlainTextWriter().writeBlocks(cell.children),
          ],
      ], rows);
    }
    final wide = parse('<table>${'<tr><td colspan=100000>a' * 5000}</table>');
    expect((wide.single as TableBlock).columns, hasLength(1));
  });

  test('should read the header rows of a thead', () {
    final table =
        parse(
              '<table><tbody><tr><td>b</td></tr></tbody>'
              '<thead><tr><td>h</td></tr></thead></table>',
            ).single
            as TableBlock;
    expect(table.headerRows, 1);
    final cell = table.rows.first.single.children.single as ParagraphBlock;
    expect(plainText(cell.spans), 'h');
  });

  test('should collapse whitespace outside pre', () {
    expect(
      parse('<p>\n  Read <a href="https://a.dev"> docs </a>\n now  </p>'),
      [
        p('b0', [Span('Read '), Span('docs ', link: url), Span('now')]),
      ],
    );
    expect(parse(' \n <div>\n </div> '), isEmpty);
  });

  test('should remove blocked tags and their content', () {
    expect(parse('<p>a<script>alert(1)</script><button>b</button></p>'), [
      p('b0', [Span('a')]),
    ]);
  });

  test('should keep placeholders for blocked tags and media on request', () {
    final blocks = parse(
      '<iframe src="https://a.dev/v"></iframe><video>fallback'
      '<source src="javascript:x"></video><script src="https://a.dev/s.js">'
      '</script>',
      policy: const ContentPolicy(keepPlaceholders: true),
    );
    expect(
      [for (final block in blocks) (block as EmbedBlock).attributes],
      [
        {'source': 'iframe', 'url': 'https://a.dev/v'},
        {'source': 'video'},
        {'source': 'script'},
      ],
    );
  });

  test('should drop embeds the policy does not allow', () {
    const html = '<div data-tagflow-embed="acme.pay@1"><p>x</p></div>';
    const only = {'acme.chart@1'};
    expect(
      parse(html, policy: const ContentPolicy(allowedEmbedTypes: only)),
      isEmpty,
    );
    expect(
      parse(
        html,
        policy: const ContentPolicy(
          allowedEmbedTypes: only,
          keepPlaceholders: true,
        ),
      ),
      [
        EmbedBlock(
          id: 'b0',
          type: EmbedBlock.unsupported,
          attributes: const {'source': 'acme.pay@1'},
        ),
      ],
    );
  });

  test('should drop a javascript link but keep its text', () {
    expect(parse('<p><a href="javascript:alert(1)">x</a></p>'), [
      p('b0', [Span('x')]),
    ]);
  });

  test('should drop images the policy rejects', () {
    expect(parse('<img src="data:image/png;base64,AA">'), isEmpty);
  });

  test('should honor unique id attributes and fall back on collision', () {
    final blocks = parse(
      '<p id="intro">a</p><p id="intro">b</p><p id="b0">c</p>',
    );
    expect(blocks.map((b) => b.id), ['intro', 'b1', 'b2']);
  });

  test('should give the id of a wrapper to the first block in it', () {
    final blocks = parse(
      '<section id="a"><h2>x</h2><p>x</p></section>'
      '<div id="b"><div id="c"><img src="data:x"><p>x</p></div></div>'
      '<div id="d"><p id="own">x</p></div><div id="e"></div><p>x</p>',
    );
    expect(blocks.map((b) => b.id), ['a', 'b1', 'c', 'own', 'b4']);
  });

  test('should read sizes no image can have as unknown', () {
    for (final size in ['0', '9' * 310, '50%', 'x']) {
      final image = parse('<img src="https://a.dev" width="$size">').single;
      expect((image as ImageBlock).width, isNull);
    }
  });

  test('should drop embed attributes that cannot be encoded', () {
    for (final json in ['{"a":${'[' * 9999}${']' * 9999}}', '{"a":1e999}']) {
      final embed = parse(
        '<div data-tagflow-embed="a.b" data-tagflow-attributes=\'$json\'>',
      ).single;
      expect((embed as EmbedBlock).attributes, isEmpty);
    }
  });

  test('should check the url of a placeholder against the policy', () {
    const policy = ContentPolicy(keepPlaceholders: true);
    for (final (url, kept) in [
      ('https://a.dev', 'https://a.dev'),
      ('javascript:x', null),
    ]) {
      final expected = {'source': 'video', 'url': ?kept};
      final read = parse(
        '<div data-tagflow-embed="tagflow.unsupported" '
        'data-tagflow-attributes=\'{"source":"video","url":"$url"}\'></div>',
        policy: policy,
      );
      final applied = policy.apply(
        TagflowDocument(
          blocks: [
            EmbedBlock(
              id: 'b0',
              type: EmbedBlock.unsupported,
              attributes: {'source': 'video', 'url': url},
            ),
          ],
        ),
      );
      for (final blocks in [read, applied.blocks]) {
        expect((blocks.single as EmbedBlock).attributes, expected);
      }
    }
  });

  test('should drop blocks past the depth limit', () {
    final html = '${'<blockquote>' * 100}x${'</blockquote>' * 100}';
    final document = const HtmlAdapter(policy: ContentPolicy(maxDepth: 3))
        .parse(html);
    expect(document.allBlocks.length, 3);
    expect(document.allBlocks.whereType<ParagraphBlock>(), isEmpty);
  });

  test('should drop list items past the depth limit', () {
    const policy = ContentPolicy(maxDepth: 1, keepPlaceholders: true);
    final document = const HtmlAdapter().parse('<ul><li>a</li></ul>');
    for (final blocks in [
      const HtmlAdapter(policy: policy).parse('<ul><li>a</li></ul>').blocks,
      policy.apply(document).blocks,
    ]) {
      expect((blocks.single as ListBlock).items, isEmpty);
    }
  });

  test('should stop at the block limit', () {
    final blocks = parse(
      '<p>a</p><p>b</p><p>c</p>',
      policy: const ContentPolicy(maxBlocks: 2),
    );
    expect(blocks.map((b) => b.id), ['b0', 'b1']);
  });

  test('should survive deeply nested inline elements', () {
    final html = '${'<span>' * 5000}x${'</span>' * 5000}<p>y</p>';
    expect(parse(html).map((b) => b.id), contains('b0'));
  });
}
