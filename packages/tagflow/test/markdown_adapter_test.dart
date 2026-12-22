import 'package:tagflow/tagflow.dart';
import 'package:test/test.dart';

List<Block> parse(
  String markdown, [
  ContentPolicy policy = const ContentPolicy(),
]) => MarkdownAdapter(policy: policy).parse(markdown).blocks;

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
              TableCell.text(id: 'b0.0.0', spans: [Span('a')]),
              TableCell.text(id: 'b0.0.1', spans: [Span('b')]),
              TableCell.text(id: 'b0.0.2', spans: [Span('c')]),
            ],
            [
              TableCell.text(id: 'b0.1.0', spans: [Span('1')]),
              TableCell.text(
                id: 'b0.1.1',
                spans: [
                  Span('2', marks: const {Mark.strong}),
                ],
              ),
              TableCell.text(id: 'b0.1.2', spans: [Span('3')]),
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
        ImageBlock(id: 'b0.1', url: Uri.parse('https://x.dev/i.png'), alt: 'i'),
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

  test('should keep the text of a rejected javascript: link', () {
    expect(parse('[click](javascript:alert(1)) me'), [
      ParagraphBlock(id: 'b0', spans: [Span('click me')]),
    ]);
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
