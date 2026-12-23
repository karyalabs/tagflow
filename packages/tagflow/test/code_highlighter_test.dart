import 'package:tagflow/code.dart';
import 'package:test/test.dart';

const _highlighter = BuiltInHighlighter();

/// The kind of the first token whose text is [text].
TokenKind? _kindOf(List<CodeToken> tokens, String text) {
  for (final token in tokens) {
    if (token.text.trim() == text) return token.kind;
  }
  return null;
}

void main() {
  group('BuiltInHighlighter', () {
    final cases = <(String, String, Map<String, TokenKind>)>[
      (
        'dart',
        '@override\nFuture<void> main() async {\n'
            "  final x = 'hi'; // greet\n  print(0xFF);\n}",
        {
          '@override': TokenKind.meta,
          'Future': TokenKind.type,
          'void': TokenKind.type,
          'main': TokenKind.function,
          'async': TokenKind.keyword,
          "'hi'": TokenKind.string,
          '// greet': TokenKind.comment,
          '0xFF': TokenKind.number,
        },
      ),
      (
        'Python',
        'def f(a):\n    return f"{a}" if a else None  # note',
        {
          'def': TokenKind.keyword,
          'f': TokenKind.function,
          'f"{a}"': TokenKind.string,
          'None': TokenKind.constant,
          '# note': TokenKind.comment,
        },
      ),
      (
        'json',
        '{"key": [1.5, true, "value"]}',
        {
          '"key"': TokenKind.attribute,
          '1.5': TokenKind.number,
          'true': TokenKind.constant,
          '"value"': TokenKind.string,
        },
      ),
      (
        'yml',
        'url: http://example.com # site',
        {'url': TokenKind.attribute, '# site': TokenKind.comment},
      ),
      (
        'sh',
        r'echo "$HOME" ${name} # done',
        {
          'echo': TokenKind.function,
          r'"$HOME"': TokenKind.string,
          r'${name}': TokenKind.variable,
          '# done': TokenKind.comment,
        },
      ),
      (
        'rust',
        "fn f<'a>(s: &'a str) { println!(\"{}\", 'c'); }",
        {
          "'a": TokenKind.variable,
          'str': TokenKind.type,
          'println': TokenKind.function,
          "'c'": TokenKind.string,
        },
      ),
      (
        'language-html',
        '<a href="/x">t &amp; u</a><script>let n = 1;</script>',
        {
          'a': TokenKind.tag,
          'href': TokenKind.attribute,
          '"/x"': TokenKind.string,
          '&amp;': TokenKind.constant,
          'let': TokenKind.keyword,
        },
      ),
      (
        'css',
        '.card:hover { color: #fff; margin: 4px; }',
        {
          '.card': TokenKind.type,
          ':hover': TokenKind.keyword,
          'color': TokenKind.attribute,
          '#fff': TokenKind.number,
          '4px': TokenKind.number,
        },
      ),
      (
        'SQL',
        "SELECT count(*) FROM t WHERE a = 'x' -- why",
        {
          'SELECT': TokenKind.keyword,
          'count': TokenKind.function,
          "'x'": TokenKind.string,
          '-- why': TokenKind.comment,
        },
      ),
      (
        'md',
        '# Title\nSee `` `code` ``, 2 * 3 and snake_case.\n'
            '- [ ] some **bold *text*** and [docs](https://a.dev/b_(c))\n'
            '> [![badge][img]](/rel)\n'
            '```dart\nfinal x = 1;\n```',
        {
          '# Title': TokenKind.heading,
          '`` `code` ``': TokenKind.constant,
          ', 2 * 3 and snake_case.': TokenKind.plain,
          '-': TokenKind.operator,
          '[ ]': TokenKind.constant,
          '**': TokenKind.operator,
          'bold': TokenKind.heading,
          '***': TokenKind.operator,
          'docs': TokenKind.string,
          'https://a.dev/b_(c)': TokenKind.attribute,
          '>': TokenKind.operator,
          'badge': TokenKind.string,
          'img': TokenKind.attribute,
          '/rel': TokenKind.attribute,
          'final': TokenKind.keyword,
        },
      ),
      (
        'diff',
        '@@ -1 +1 @@\n-old\n+new',
        {
          '@@ -1 +1 @@': TokenKind.meta,
          '-old': TokenKind.deleted,
          '+new': TokenKind.inserted,
        },
      ),
    ];

    for (final (language, code, expected) in cases) {
      test('should highlight $language', () {
        final tokens = _highlighter.highlight(code, language: language);
        expect(tokens.map((t) => t.text).join(), code);
        for (final MapEntry(key: text, value: kind) in expected.entries) {
          expect(_kindOf(tokens, text), kind, reason: text);
        }
      });
    }

    test('should return unknown languages as one plain token', () {
      for (final language in [null, '', 'klingon']) {
        expect(_highlighter.highlight('x = 1', language: language), [
          const CodeToken('x = 1', TokenKind.plain),
        ]);
      }
      expect(_highlighter.highlight('', language: 'dart'), isEmpty);
    });

    test('should resolve aliases case-insensitively', () {
      for (final alias in ['TS', 'tsx', 'Shell', 'C++', 'dart title="a"']) {
        expect(_highlighter.supports(alias), isTrue, reason: alias);
      }
      expect(_highlighter.supports('cobol'), isFalse);
    });

    test('should join back to unclosed and pathological input quickly', () {
      // Unclosed strings, comments, tags, fences and interpolations,
      // repeated, are where a naive scanner goes quadratic.
      final nasty = List.filled(
        4000,
        '"\\ /* <a b="\' ](x `\${ \$( r#" \'a ```\n\t@ 0x1e+ #',
      ).join();
      final stopwatch = Stopwatch()..start();
      _highlighter.highlight('[a](b **c _`[![' * 20000, language: 'md');
      for (final language in BuiltInHighlighter.languages) {
        final tokens = _highlighter.highlight(nasty, language: language);
        expect(tokens.map((t) => t.text).join(), nasty, reason: language);
      }
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 5)));
    });
  });
}
