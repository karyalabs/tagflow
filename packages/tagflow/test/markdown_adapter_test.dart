import 'package:tagflow/html.dart';
import 'package:tagflow/tagflow.dart';
import 'package:test/test.dart';

List<Block> parse(
  String markdown, [
  ContentPolicy policy = const ContentPolicy(),
]) => MarkdownAdapter(policy: policy).parse(markdown).blocks;

Span tex(String source) => Span(source, marks: const {Mark.math});

void main() {
  final cases = <String, (String, List<Block>)>{
    'heading': (
      '## Title',
      [
        HeadingBlock(id: 'b0', level: 2, spans: [Span('Title')]),
      ],
    ),
    'inline marks, links and hard breaks': (
      'a **b _c_** ~~d~~ `e` [f](https://x.dev)  \ng',
      [
        ParagraphBlock(
          id: 'b0',
          spans: [
            Span('a '),
            Span('b ', marks: const {Mark.strong}),
            Span('c', marks: const {Mark.strong, Mark.emphasis}),
            Span(' '),
            Span('d', marks: const {Mark.strikethrough}),
            Span(' '),
            Span('e', marks: const {Mark.code}),
            Span(' '),
            Span('f', link: Uri.parse('https://x.dev')),
            Span('\ng'),
          ],
        ),
      ],
    ),
    'ordered task list with a nested list': (
      '3. [x] done\n   - child\n4. [ ] todo',
      [
        ListBlock(
          id: 'b0',
          ordered: true,
          start: 3,
          items: [
            ListItem(
              id: 'b0.0',
              checked: true,
              children: [
                ParagraphBlock(id: 'b0.0.0', spans: [Span('done')]),
                ListBlock(
                  id: 'b0.0.1',
                  items: [
                    ListItem(
                      id: 'b0.0.1.0',
                      children: [
                        ParagraphBlock(
                          id: 'b0.0.1.0.0',
                          spans: [Span('child')],
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
            ListItem(
              id: 'b0.1',
              checked: false,
              children: [
                ParagraphBlock(id: 'b0.1.0', spans: [Span('todo')]),
              ],
            ),
          ],
        ),
      ],
    ),
    'block quote': (
      '> quoted',
      [
        QuoteBlock(
          id: 'b0',
          children: [
            ParagraphBlock(id: 'b0.0', spans: [Span('quoted')]),
          ],
        ),
      ],
    ),
    'GitHub alert': (
      '> [!WARNING]\n> careful',
      [
        CalloutBlock(
          id: 'b0',
          tone: CalloutTone.warning,
          children: [
            ParagraphBlock(id: 'b0.0', spans: [Span('careful')]),
          ],
        ),
      ],
    ),
    'fenced and indented code': (
      '```dart\nvar a = 1 < 2;\n```\n\n    plain',
      [
        CodeBlock(id: 'b0', text: 'var a = 1 < 2;', language: 'dart'),
        CodeBlock(id: 'b1', text: 'plain'),
      ],
    ),
    'thematic break': ('---', [DividerBlock(id: 'b0')]),
    'image hoisted out of a paragraph': (
      'before ![cat](https://x.dev/cat.png) after',
      [
        ParagraphBlock(id: 'b0', spans: [Span('before')]),
        ImageBlock(
          id: 'b0.1',
          url: Uri.parse('https://x.dev/cat.png'),
          alt: 'cat',
        ),
        ParagraphBlock(id: 'b0.2', spans: [Span('after')]),
      ],
    ),
    'image description with quotes and angle brackets': (
      '![a > "b" &amp;gt;](https://x.dev/a.png)',
      [
        ImageBlock(
          id: 'b0',
          url: Uri.parse('https://x.dev/a.png'),
          alt: 'a > "b" &gt;',
        ),
      ],
    ),
    'table with alignments': (
      '| a | b | c |\n|:--|:-:|--:|\n| 1 | **2** | 3 |',
      [
        TableBlock(
          id: 'b0',
          columns: const [
            ColumnAlignment.start,
            ColumnAlignment.center,
            ColumnAlignment.end,
          ],
          headerRows: 1,
          rows: [
            [
              TableCell.text(id: 'b0.0.0.0', spans: [Span('a')]),
              TableCell.text(id: 'b0.0.1.0', spans: [Span('b')]),
              TableCell.text(id: 'b0.0.2.0', spans: [Span('c')]),
            ],
            [
              TableCell.text(id: 'b0.1.0.0', spans: [Span('1')]),
              TableCell.text(
                id: 'b0.1.1.0',
                spans: [
                  Span('2', marks: const {Mark.strong}),
                ],
              ),
              TableCell.text(id: 'b0.1.2.0', spans: [Span('3')]),
            ],
          ],
        ),
      ],
    ),
    'raw HTML blocks dropped and inline tags read': (
      '<div>x</div>\n\nhi <b>there</b><br><span>H<sub>2</sub>O</span> '
          '<u>u <SUP>1</SUP></u><kbd>k</kbd><script>x</script>',
      [
        ParagraphBlock(
          id: 'b1',
          spans: [
            Span('hi '),
            Span('there', marks: const {Mark.strong}),
            Span('\nH'),
            Span('2', marks: const {Mark.subscript}),
            Span('O '),
            Span('u ', marks: const {Mark.underline}),
            Span('1', marks: const {Mark.underline, Mark.superscript}),
            Span('k', marks: const {Mark.code}),
          ],
        ),
      ],
    ),
    'inline HTML links and images under the policy': (
      '<a href="https://x.dev?a=1&amp;b=2">x</a> <a href="javascript:y">y</a>'
          ' <img src="https://x.dev/i.png" alt="i" width="20">',
      [
        ParagraphBlock(
          id: 'b0',
          spans: [
            Span('x', link: Uri.parse('https://x.dev?a=1&b=2')),
            Span(' y'),
          ],
        ),
        ImageBlock(
          id: 'b0.1',
          url: Uri.parse('https://x.dev/i.png'),
          alt: 'i',
          width: 20,
        ),
      ],
    ),
    'badges with their links and sizes under the policy': (
      '[![a](https://x.dev/i.png)](https://x.dev/1) [![b][i]][l]\n'
          '[<img src="https://x.dev/i.png" width="50%" height=9>](/rel) '
          '<a href="javascript:x"><img src="https://x.dev/i.png"></a>\n\n'
          '[i]: https://x.dev/i.png\n[l]: https://x.dev/2',
      [
        ImageBlock(
          id: 'b0',
          url: Uri.parse('https://x.dev/i.png'),
          alt: 'a',
          link: Uri.parse('https://x.dev/1'),
        ),
        ImageBlock(
          id: 'b0.1',
          url: Uri.parse('https://x.dev/i.png'),
          alt: 'b',
          link: Uri.parse('https://x.dev/2'),
        ),
        ImageBlock(
          id: 'b0.2',
          url: Uri.parse('https://x.dev/i.png'),
          link: Uri.parse('/rel'),
          height: 9,
        ),
        ImageBlock(id: 'b0.3', url: Uri.parse('https://x.dev/i.png')),
      ],
    ),
    'images in headings, with the alt text of rejected ones': (
      '# T ![a](https://x.dev/i.png)\n\n# ![b](rel.png)\n\n#',
      [
        HeadingBlock(id: 'b0', level: 1, spans: [Span('T')]),
        ImageBlock(id: 'b0.1', url: Uri.parse('https://x.dev/i.png'), alt: 'a'),
        HeadingBlock(id: 'b1', level: 1, spans: [Span('b')]),
        HeadingBlock(id: 'b2', level: 1, spans: const []),
      ],
    ),
    'tasks with nothing after the box': (
      '- [ ]\n- [X]\n\n  a\n- \\[ ]\n\n[ ]',
      [
        ListBlock(
          id: 'b0',
          items: [
            ListItem(id: 'b0.0', checked: false, children: const []),
            ListItem(
              id: 'b0.1',
              checked: true,
              children: [
                ParagraphBlock(id: 'b0.1.0', spans: [Span('a')]),
              ],
            ),
            ListItem(
              id: 'b0.2',
              children: [
                ParagraphBlock(id: 'b0.2.0', spans: [Span('[ ]')]),
              ],
            ),
          ],
        ),
        ParagraphBlock(id: 'b1', spans: [Span('[ ]')]),
      ],
    ),
    'autolinks under the policy and backslash hard breaks': (
      '<https://a.dev> <javascript:alert(1)> www.b.dev a@c.dev\\\nnext',
      [
        ParagraphBlock(
          id: 'b0',
          spans: [
            Span('https://a.dev', link: Uri.parse('https://a.dev')),
            Span(' javascript:alert(1) '),
            Span('www.b.dev', link: Uri.parse('http://www.b.dev')),
            Span(' '),
            Span('a@c.dev', link: Uri.parse('mailto:a@c.dev')),
            Span('\nnext'),
          ],
        ),
      ],
    ),
    'details with Markdown content, nested and expanded': (
      '<details>\n<summary>More **info**</summary>\n\nHidden *text*\n\n'
          '<details open><summary>Inner</summary>\n\n- x\n\n</details>\n'
          '</details>\n\nafter',
      [
        DisclosureBlock(
          id: 'b0',
          summary: [
            Span('More '),
            Span('info', marks: const {Mark.strong}),
          ],
          children: [
            ParagraphBlock(
              id: 'b0.0',
              spans: [
                Span('Hidden '),
                Span('text', marks: const {Mark.emphasis}),
              ],
            ),
            DisclosureBlock(
              id: 'b0.1',
              initiallyExpanded: true,
              summary: [Span('Inner')],
              children: [
                ListBlock(
                  id: 'b0.1.0',
                  items: [
                    ListItem(
                      id: 'b0.1.0.0',
                      children: [
                        ParagraphBlock(id: 'b0.1.0.0.0', spans: [Span('x')]),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        ParagraphBlock(id: 'b5', spans: [Span('after')]),
      ],
    ),
    'details in one HTML block, and one never closed': (
      '<details><summary>One</summary>body</details>\n<details>\n\nrest',
      [
        DisclosureBlock(
          id: 'b0.0',
          summary: [Span('One')],
          children: [
            ParagraphBlock(id: 'b0.0.0', spans: [Span('body')]),
          ],
        ),
        DisclosureBlock(
          id: 'b0.1',
          summary: [Span('Details')],
          children: [
            ParagraphBlock(id: 'b0.1.0', spans: [Span('rest')]),
          ],
        ),
      ],
    ),
    'footnotes as superscript numbers and a closing list': (
      'Text[^a].\n\n[^a]: The *note*.',
      [
        ParagraphBlock(
          id: 'b0',
          spans: [
            Span('Text'),
            Span('1', marks: const {Mark.superscript}),
            Span('.'),
          ],
        ),
        ListBlock(
          id: 'b1',
          ordered: true,
          items: [
            ListItem(
              id: 'b1.0',
              children: [
                ParagraphBlock(
                  id: 'b1.0.0',
                  spans: [
                    Span('The '),
                    Span('note', marks: const {Mark.emphasis}),
                    Span('.'),
                  ],
                ),
              ],
            ),
          ],
        ),
      ],
    ),
    'images in raw HTML blocks, outside comments': (
      '<img src="https://x.dev/i.png" alt="a > b">\n\n'
          '<p align="center">\n<!-- <img src="https://x.dev/old.png"> -->\n'
          '<a href="https://x.dev"><img src="https://x.dev/i.png"></a>\n'
          '<img src="https://x.dev/i.png"><img src="data:image/png;x">\n</p>',
      [
        ImageBlock(
          id: 'b0',
          url: Uri.parse('https://x.dev/i.png'),
          alt: 'a > b',
        ),
        ImageBlock(
          id: 'b1',
          url: Uri.parse('https://x.dev/i.png'),
          link: Uri.parse('https://x.dev'),
        ),
        ImageBlock(id: 'b1.1', url: Uri.parse('https://x.dev/i.png')),
      ],
    ),
    'attributes with a quoted > and character references': (
      '<a title="a > b" href="https://x.dev?a&#61;1&copy=2">x</a> '
          '<a href="javascript&colon;y">y</a><a href="java&#x73;cript:z">z</a>',
      [
        ParagraphBlock(
          id: 'b0',
          spans: [
            Span('x', link: Uri.parse('https://x.dev?a=1&copy=2')),
            Span(' yz'),
          ],
        ),
      ],
    ),
    'tags of no HTML element as text': (
      '<think>\nVec<T> and *List<int>*\n</think>',
      [
        ParagraphBlock(
          id: 'b0',
          spans: [
            Span('<think> Vec<T> and '),
            Span('List<int>', marks: const {Mark.emphasis}),
            Span(' </think>'),
          ],
        ),
      ],
    ),
    'capitalized names as types unless they format text': (
      'List<A> to Set<Object> in a <Form>\n\n<Button> x\n\n'
          'a<BR>b <B>c</B> <Kbd>k</Kbd> H<Sub>2</Sub>O',
      [
        ParagraphBlock(
          id: 'b0',
          spans: [Span('List<A> to Set<Object> in a <Form>')],
        ),
        ParagraphBlock(id: 'b1', spans: [Span('<Button> x')]),
        ParagraphBlock(
          id: 'b2',
          spans: [
            Span('a\nb '),
            Span('c', marks: const {Mark.strong}),
            Span(' '),
            Span('k', marks: const {Mark.code}),
            Span(' H'),
            Span('2', marks: const {Mark.subscript}),
            Span('O'),
          ],
        ),
      ],
    ),
    'code spans with runs of backticks and spaces': (
      '`` a`b `` ` `` ` ``` `c`',
      [
        ParagraphBlock(
          id: 'b0',
          spans: [
            Span('a`b', marks: const {Mark.code}),
            Span(' '),
            Span('``', marks: const {Mark.code}),
            Span(' ``` '),
            Span('c', marks: const {Mark.code}),
          ],
        ),
      ],
    ),
    'empty input': ('', <Block>[]),
  };

  for (final MapEntry(key: name, value: (markdown, expected))
      in cases.entries) {
    test('should parse $name', () => expect(parse(markdown), expected));
  }

  test('should read a details tag inside a summary as part of it', () {
    final blocks = parse('<details><summary>a<details>b</summary>');
    expect(plainText((blocks.single as DisclosureBlock).summary), 'ab');
  });

  group('math', () {
    ParagraphBlock p(List<Span> spans) =>
        ParagraphBlock(id: 'b0', spans: spans);
    final cases = <String, List<Block>>{
      r'$a_1*b_2*$, \(\{c\_d\}\) and $`e$f`$': [
        p([
          tex('a_1*b_2*'),
          Span(', '),
          tex(r'\{c\_d\}'),
          Span(' and '),
          tex(r'e$f'),
        ]),
      ],
      r'**$x$**$a$$b$ $n$th [$\$5$](https://x.dev)': [
        p([
          Span('x', marks: const {Mark.strong, Mark.math}),
          tex('a'),
          tex('b'),
          Span(' '),
          tex('n'),
          Span('th '),
          Span(
            r'\$5',
            marks: const {Mark.math},
            link: Uri.parse('https://x.dev'),
          ),
        ]),
      ],
      r'\$x$ is $5 or $10, US$5-$10, $ x $, $PATH or `$HOME`, $$ to $$$.': [
        p([
          Span(r'$x$ is $5 or $10, US$5-$10, $ x $, $PATH or '),
          Span(r'$HOME', marks: const {Mark.code}),
          Span(r', $$ to $$$.'),
        ]),
      ],
      r'$HOME/bin:$PATH, $AAPL/$TSLA, $a/${b}, $n$the': [
        p([Span(r'$HOME/bin:$PATH, $AAPL/$TSLA, $a/${b}, $n$the')]),
      ],
      r'$x$-axis, $n$th, $k$s, $x$是': [
        p([
          tex('x'),
          Span('-axis, '),
          tex('n'),
          Span('th, '),
          tex('k'),
          Span('s, '),
          tex('x'),
          Span('是'),
        ]),
      ],
      r'see \[1\], \[a b\](x), \(y': [
        p([Span('see [1], [a b](x), (y')]),
      ],
      '\$a\nb\$ \$c\\ \$ z': [
        p([tex('a b'), Span(' '), tex(r'c\ '), Span(' z')]),
      ],
      r'so $$x$$ and \[y+1\].': [
        p([Span('so')]),
        MathBlock(id: 'b0.1', tex: 'x'),
        ParagraphBlock(id: 'b0.2', spans: [Span('and')]),
        MathBlock(id: 'b0.3', tex: 'y+1'),
        ParagraphBlock(id: 'b0.4', spans: [Span('.')]),
      ],
      'where\n\$\$\na \\\\\n=\n- b\n\$\$\nand\n\\[ c \\]': [
        p([Span('where')]),
        MathBlock(id: 'b1', tex: 'a \\\\\n=\n- b'),
        ParagraphBlock(id: 'b2', spans: [Span('and')]),
        MathBlock(id: 'b3', tex: 'c'),
      ],
      '\$\$\nunclosed\n\n```math\nx\n\ny\n```': [
        p([Span(r'$$ unclosed')]),
        MathBlock(id: 'b1', tex: 'x\n\ny'),
      ],
      r'# $a$ and $$b$$': [
        HeadingBlock(
          id: 'b0',
          level: 1,
          spans: [tex('a'), Span(' and '), tex('b')],
        ),
      ],
    };
    for (final MapEntry(key: markdown, value: expected) in cases.entries) {
      test(
        'should read ${markdown.replaceAll('\n', r'\n')}',
        () => expect(parse(markdown), expected),
      );
    }

    test('should tell math from escaped brackets and amounts', () {
      // The TeX in each text.
      const read = {
        r'\[Experimental\]\[BREAKING CHANGE\] \[default: 5\]': <String>[],
        r'\[note 1\] and \(b\), \(see below\), file\(s\)': <String>[],
        r'\(n/a\) \(24/7\) \(A-Z\) \(2x\) \(my_var\) \(C++\)': <String>[],
        '- \\[Optional\\]\n- \\[Image: a\nb\\]': <String>[],
        r'$10 (10$), 5$-10$ a day, 5$/10$, $(pwd)/$(id)': <String>[],
        r"\(x\), \(n\)th and \(y'\)": ['x', 'n', "y'"],
        r'\(F = ma\) \(n-1\) \(f(x)\) \(x_i\) \(\pi\)': [
          'F = ma', 'n-1', 'f(x)', 'x_i', r'\pi', //
        ],
        r'\(x=1\) of \(100\) but \(see \(2n\)': ['x=1', '100', '2n'],
        r'\[ PV = nRT \]': ['PV = nRT'],
        r'1024$\times 768$ in $[0, 1)$': [r'\times 768', '[0, 1)'],
      };
      for (final MapEntry(key: markdown, value: expected) in read.entries) {
        final document = const MarkdownAdapter().parse(markdown);
        expect(
          [
            for (final block in document.allBlocks)
              ...switch (block) {
                MathBlock(:final tex) => [tex],
                ParagraphBlock(:final spans) => [
                  for (final span in spans)
                    if (span.has(Mark.math)) span.text,
                ],
                _ => const <String>[],
              },
          ],
          expected,
          reason: markdown,
        );
      }
    });

    test('should stay text when turned off', () {
      const adapter = MarkdownAdapter(math: false);
      expect(adapter.parse('\$a\$ \\(b\\)\n\n```math\nx\n```').blocks, [
        p([Span(r'$a$ (b)')]),
        CodeBlock(id: 'b1', text: 'x', language: 'math'),
      ]);
    });

    test('should read thousands of unclosed openers in linear time', () {
      final clock = Stopwatch()..start();
      for (final opener in [
        r'$', r'$a ', r'$$a ', r'\(', r'\(a \) ', r'\[a ', r'\[a\](', r'$`', //
        '\$\$a\n', '\\[a\n',
      ]) {
        expect(parse(opener * 20000), isNotEmpty);
      }
      // Quadratic parsing takes minutes here.
      expect(clock.elapsed, lessThan(const Duration(seconds: 20)));
    });
  });

  test('should keep the text of a rejected javascript: link', () {
    expect(parse('[click](javascript:alert(1)) me'), [
      ParagraphBlock(id: 'b0', spans: [Span('click me')]),
    ]);
  });

  test('should reject a relative link that names a host once it is stored', () {
    for (final (url, stored) in [
      ('/.//evil.dev/login', null),
      ('https:.//evil.dev', 'https:.//evil.dev'),
      ('./a/../b.md#c', 'b.md#c'),
    ]) {
      final link = const ContentPolicy().link(url);
      expect(link, stored == null ? null : Uri.parse(stored), reason: url);
    }
  });

  test('should keep relative images only when the policy allows them', () {
    const markdown =
        '![a](img/a.png) ![b](//evil.dev/b.png) <img src="../c.png">';
    const policy = ContentPolicy(allowRelativeImages: true);
    expect(parse(markdown), isEmpty);
    final document = const MarkdownAdapter(policy: policy).parse(markdown);
    final urls = [Uri.parse('img/a.png'), Uri.parse('../c.png')];
    for (final kept in [
      document,
      policy.apply(document),
      const HtmlAdapter(policy: policy)
          .parse(const HtmlWriter(policy: policy).write(document)),
      const MarkdownAdapter(policy: policy)
          .parse(const MarkdownWriter().write(document)),
    ]) {
      final images = kept.blocks.whereType<ImageBlock>();
      expect([for (final image in images) image.url], urls);
    }
    expect(const ContentPolicy().apply(document).blocks, isEmpty);
  });

  test('should drop a data: image or keep a placeholder', () {
    const markdown = '![x](data:image/png;base64,AA)';
    expect(parse(markdown), isEmpty);
    expect(parse(markdown, const ContentPolicy(keepPlaceholders: true)), [
      EmbedBlock(
        id: 'b0',
        type: EmbedBlock.unsupported,
        attributes: const {'source': 'image'},
      ),
    ]);
  });

  test('should apply the depth and block limits', () {
    final deep = parse('> > > deep', const ContentPolicy(maxDepth: 2));
    expect((deep.single as QuoteBlock).children.single, isA<QuoteBlock>());
    expect((deep.single.children.single as QuoteBlock).children, isEmpty);
    expect(
      parse('a\n\nb\n\nc', const ContentPolicy(maxBlocks: 2)),
      hasLength(2),
    );
    // Placeholders for blocks that are too deep count as well.
    const small = ContentPolicy(
      maxDepth: 1,
      maxBlocks: 3,
      keepPlaceholders: true,
    );
    expect(parse('> a\n>\n> b\n>\n> c', small).single.children, hasLength(2));
  });
}
