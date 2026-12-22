import 'package:tagflow/tagflow.dart';
import 'package:test/test.dart';

String _text(String markdown, {bool includeLinkUrls = false}) =>
    PlainTextWriter(includeLinkUrls: includeLinkUrls)
        .write(const MarkdownAdapter().parse(markdown));

void main() {
  group('PlainTextWriter writes', () {
    const cases = {
      'headings and paragraphs without marks': (
        '# Title\n\nSome **bold** and `code`  \nnext line',
        'Title\n\nSome bold and code\nnext line',
      ),
      'bullets, numbers, tasks and nesting': (
        '- [x] done\n- [ ] open\n  1. first\n  2. second\n\n5. five',
        '- [x] done\n- [ ] open\n  1. first\n  2. second\n\n5. five',
      ),
      'quotes and callouts with their tone': (
        '> said\n>\n> twice\n\n> [!TIP]\n> try it',
        '> said\n>\n> twice\n\n> Tip\n> try it',
      ),
      'code as it is and dividers': (
        '```dart\nif (a) {\n  b();\n}\n```\n\n---',
        'if (a) {\n  b();\n}\n\n---',
      ),
      'math as its TeX': (
        'So \$x^2\$ is\n\n\$\$\nx \\cdot x\n\$\$',
        'So x^2 is\n\nx \\cdot x',
      ),
      'tables as tab-separated rows': (
        '| a | b |\n| - | - |\n| 1 | **2** |',
        'a\tb\n1\t2',
      ),
      'images as alt text, skipping decorative ones': (
        '![a cat](https://a.dev/c.png)\n\n![](https://a.dev/d.png)',
        'a cat',
      ),
      'disclosures with all their content': (
        '<details>\n<summary>Why</summary>\n\nBecause.\n\n</details>',
        'Why\n\nBecause.',
      ),
      'nothing for an empty document': ('', ''),
    };
    for (final MapEntry(key: name, value: (markdown, text)) in cases.entries) {
      test(name, () => expect(_text(markdown), text));
    }
  });

  test('should follow links with their URL unless the text says it', () {
    const markdown =
        'Read [the **docs**](https://a.dev/docs), <https://b.dev>, '
        'www.c.dev and <d@e.dev>.\n\n'
        '[![CI](https://a.dev/i.png)](https://a.dev/ci) '
        '[![](https://a.dev/i.png)](https://a.dev)';
    expect(
      _text(markdown),
      'Read the docs, https://b.dev, www.c.dev and d@e.dev.\n\nCI',
    );
    expect(
      _text(markdown, includeLinkUrls: true),
      'Read the docs (https://a.dev/docs), https://b.dev, www.c.dev and '
      'd@e.dev.\n\nCI (https://a.dev/ci)\n\nhttps://a.dev',
    );
  });
}
