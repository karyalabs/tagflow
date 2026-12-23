import 'package:tagflow/html.dart';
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
      'nested marks':
          '*Some **bold**, and more* ***Key**: value* **a *b*c**\n\n'
          '*这是**粗体**文字* **a***b* a<b>"q"</b>c <i>(z)</i>w 是<b>“粗”</b>体',
      'addresses':
          'john_doe@x.io, (https://x.io/a_b) and '
          '[see https://x.io](https://y.io)',
      'text that looks like markup':
          r'<b>\*\*</b>\~\~ \![a](https://x.io) &amp;amp; `` ` `` \*a* \\*'
          '\n\n# C \\#\n\n- \\[ ] a\n- \\- b\n- - +\n- ***\n\n'
          '> [\\!NOTE]\n\n| a |\n| --- |\n| \\-- |',
      'addresses before line breaks':
          'https://x.io\\\nb <https://x.io/a_b>\\\nwww.x.io\\\nc@x.io\\\nd\n\n'
          r'https://x.io/$a$ and $5',
      'spaces that Markdown keeps':
          '\u3000\u3000a **b&nbsp;**c&nbsp;\n\n# &nbsp;d `&nbsp;\n\n'
          '| &nbsp; e |\n| --- |\n\n```\n\u00A0\n```',
      'tasks that start with a block':
          '- [ ]\n  ```\n  a\n  ```\n- [x]\n  # b\n- [ ]\n  - c\n- [x]\n  ***',
      'line breaks': 'one<br>\n\n<br>two\\\nthree<br> four\n\n# a<br>b',
      'empty tasks': '- [ ]\n- [x] done\n- \\[x]',
      'blocks in items': '- a\n\n  3. b\n- - c\n\n  d\n- a\n\n  -\n- <details></details>\n  - e',
      'spaces in code in items': '- a\n\n  ```\n  b\n   \n  c\n  ```',
      'code languages': '~~~a`b\nx\n~~~\n\n~~~ ~c++\n~~~~~\nx',
      'split paragraphs':
          r'a ![i](https://x.io/i.png) b $$x$$'
          '\n\n![j](https://x.io/j.png)\n![k](https://x.io/k.png)\n\nc\n\n'
          '## ![l](https://x.io/l.png) d [![m](https://x.io/m.png)](/m)',
      'images with a size':
          '<img src="https://x.io/?a=1&amp;b" alt="&quot;|<\\\$`" width="9.5">\n\n'
          '<img src="https://x.io/b.png" width="9"> ![c](https://x.io/c.png)\n\n'
          '- <img src="https://x.io/d.png" height="9">\n\n  - e\n\n'
          '| <img src="https://x.io/f.png" alt="g\\|h" width="9"> |\n|-|',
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
              Span(r'$b$ costs $5, [d] and '),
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
        '\\\$b\$ costs \$5, [d] and \$x\$, \$`y`\$2\n\n'
        '\$\$\nz\n\$\$\n',
      );
    });

    const written = {
      'ordinary text':
          'snake_case, AT&T, 5 * 3 < 4, a > b, ~/bin, [x], C:\\dir, #1, 1.5!\n\n'
          '**Key:** *some **bold** text*, https://x.io/a_b?c=1&d=2 and me@x.io.',
      'image rows':
          '![a](https://x.io/a.png)\n![b](https://x.io/b.png)\n\n'
          'See ![c](https://x.io/c.png) here\n\n'
          '[![d](https://x.io/d.png)](https://x.io)\n'
          '[<img src="https://x.io/e.png" alt="e" width="20">](https://x.io)\n\n'
          '<img src="https://x.io/f.png" alt="f" width="20" height="9.5">',
      'table line breaks': '| a<br>b |\n| --- |',
      // GitHub reads only text after the box, and wants the space.
      'tasks that start with a block': '- [ ] \n  ```\n  a\n  ```\n- [x] b',
    };
    for (final MapEntry(key: name, value: markdown) in written.entries) {
      test('should write $name the way a person does', () {
        expect(_writer.write(_adapter.parse(markdown)), '$markdown\n');
      });
    }

    // HTML that Markdown has no exact form for.
    const closest = {
      'a decoded colon': (
        '<a href="javascript&amp;colon;alert(1)">x</a>',
        '[x](javascript&amp;colon;alert(1))',
      ),
      'a tag after an address': (
        '<p>https://x.io&lt;img src="//y.io"> www.x.io&lt;b>',
        r'https\://x.io\<img src="//y.io"> www\.x.io\<b>',
      ),
      'a mark with spaces': ('a<b> b </b>c', 'a **b** c'),
      'a mark without delimiters': ('a<b>"q"</b>c', 'a<strong>"q"</strong>c'),
      'a summary': (
        '<details><summary><b>*a*</b> &lt;/summary></summary></details>',
        '<details>\n<summary><strong>&#42;a&#42;</strong> '
            '&#60;/summary></summary>\n</details>',
      ),
      'a list from a negative number': (
        '<ol start="-3"><li>a</li></ol>',
        '0. a',
      ),
      'a list past nine digits': (
        '<ol start="9999999999"><li>a</li><li>b</li></ol>',
        '999999998. a\n999999999. b',
      ),
      'blocks in a table cell': (
        '''
<table>
<tr><th><h2>T</h2><p>p</p></th>
<th><ol><li>a<ul><li>b|c</li></ul></li></ol></th></tr>
<tr><td><pre>x\n\ny</pre></td>
<td><blockquote>q</blockquote><table><tr><td>1</td><td>2</td></tr></table></td>
</tr></table>''',
        r'| **T**<br>p | 1. a<br>- b\|c |'
            '\n| --- | --- |\n'
            r'| `x`<br>`y` | q<br>1 \| 2 |',
      ),
    };
    for (final MapEntry(key: name, value: (html, markdown))
        in closest.entries) {
      test('should write $name as close as Markdown gets', () {
        expect(_writer.write(const HtmlAdapter().parse(html)), '$markdown\n');
      });
    }

    test('should keep a code language on its line', () {
      expect(
        _writer.writeBlocks([
          CodeBlock(id: 'b0', text: 'x', language: 'a\n```\n# b'),
        ]),
        '~~~a ``` # b\nx\n~~~\n',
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
