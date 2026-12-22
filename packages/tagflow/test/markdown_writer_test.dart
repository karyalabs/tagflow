import 'package:tagflow/tagflow.dart';
import 'package:test/test.dart';

const _adapter = MarkdownAdapter();
const _writer = MarkdownWriter();

void main() {
  group('MarkdownWriter', () {
    const samples = {
      'text':
          '# Title *one*\n\nPlain, **bold *both* bold**, ~~gone~~ and '
          '`co`de` [a **link**](https://example.com/a(b)).\n\n'
          'Line one  \nline two with 5 * 3 < 4 & [x] _y_ |z|',
      'escapes': '\\# not a heading\n\n1\\. not a list\n\n\\- nor this',
      'lists': '- [ ] open\n- [x] done\n  - nested\n\n3. three\n4. four',
      'loose list': '- first\n\n  more\n- second',
      'quote and alert': '> quoted\n>\n> - item\n\n> [!WARNING]\n> careful',
      'code': '```dart\nfinal a = "```";\n```\n\n---\n\n![a cat](https://x.io/c.png)',
      'table': '| a | b |\n| :-: | --: |\n| 1 | **2** |',
      'html marks': 'H<sub>2</sub>O, x<sup>**2**</sup> and <u>under *it*</u>',
      'disclosures':
          '<details open>\n<summary>More *info*</summary>\n\n- a\n\n'
          '<details>\n<summary>Empty</summary>\n</details>\n\n</details>',
      'math': r'''
So **$a_1$**$b$, $`c`$2 and \(d\ \), $`\text{`e'}`$.

> $$
> x
> - y
> $$

```math
a

b
```

| a |
| --- |
| $\{x\|y\}$ `p\|q` $$z$$ |''',
      'literal dollars and brackets':
          r'\$x$ \$\$b$ $\$c$ \$\$d$$ \$`e`$ [f] &#91;g] `\]` '
          '[h &#91;i&#93;](https://x.io) \n\n![j \\\$k\$](https://x.io/k.png)',
      'footnotes': 'See[^1].\n\n[^1]: The note.',
      'lists in a row':
          '- a\n\n* b\n\n+ c\n\n1. one[^1]\n   - d\n   * e\n\n'
          '[^1]: The note.',
      'bold bare URLs': '**https://x.io/a** *www.x.io* **me@x.io**',
    };
    for (final MapEntry(key: name, value: markdown) in samples.entries) {
      test('should round trip $name', () {
        final document = _adapter.parse(markdown);
        final written = _writer.write(document);
        expect(
          _adapter.parse(written).blocks,
          document.blocks,
          reason: written,
        );
      });
    }

    test('should write math in dollars and escape only what needs it', () {
      final document = TagflowDocument(
        blocks: [
          ParagraphBlock(
            id: 'b0',
            spans: [
              Span(r'a$b$c costs $5, [d] and '),
              Span('x', marks: const {Mark.math, Mark.code}),
              Span(', '),
              Span('y', marks: const {Mark.math}),
              Span('2'),
            ],
          ),
          MathBlock(id: 'b1', tex: ' z '),
        ],
      );
      expect(
        _writer.write(document),
        'a\\\$b\$c costs \$5, \\[d] and \$x\$, \$`y`\$2\n\n'
        '\$\$\nz\n\$\$\n',
      );
    });

    test('should save a checked task', () {
      final document = _adapter.parse('- [ ] ship\n- [ ] sleep');
      final item = (document.blocks.single as ListBlock).items.first;
      final patch = DocumentPatch(
        baseRevision: 0,
        ops: [
          BlockOp.replace(
            item.id,
            ListItem(id: item.id, checked: true, children: item.children),
          ),
        ],
      );
      final next = document.apply(patch).value!;
      expect(_writer.write(next), '- [x] ship\n- [ ] sleep\n');
    });

    test('should write an empty document as empty text', () {
      expect(_writer.write(TagflowDocument(blocks: const [])), '');
    });
  });
}
