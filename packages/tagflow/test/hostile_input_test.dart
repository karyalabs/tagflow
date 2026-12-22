import 'package:tagflow/code.dart';
import 'package:tagflow/html.dart';
import 'package:tagflow/tagflow.dart';
import 'package:test/test.dart';

void main() {
  // Input that once took quadratic or exponential time, or overflowed the
  // stack, in sizes that took from seconds to hours.
  final inputs = <String, (void Function(String), List<String>)>{
    'MarkdownAdapter': (
      const MarkdownAdapter().parse,
      [
        'x <b ${'a' * 200000}> y',
        '<details ' * 50000,
        '<details><summary>' * 50000,
        'a${' ' * 200000}b',
        'a<br>' * 100000,
        [for (var i = 1; i < 1500; i++) 'e${'`' * i}'].join(),
        '${'|a' * 4000}|\n${'|-' * 4000}|\n${'|a|\n' * 60}',
        '<p>${'<img a="' * 50000}',
      ],
    ),
    'MarkdownStream': (
      (text) => MarkdownStream().add(text),
      [
        '| a | b |\n|---|---|\n| - |${'        |' * 400} yes',
        '```\n${' ' * 100000}x',
        '# a${' ' * 100000}x',
        '${'- ' * 20000}a',
      ],
    ),
    'HtmlAdapter': (
      const HtmlAdapter().parse,
      [
        'a<br>' * 100000,
        '<pre>${'<span>' * 50000}x',
        '<div>' * 100000,
        '<table>${'<tr><td colspan=100000 rowspan=100000>a' * 20000}',
        '<table><tr>${'<td>a' * 9000}${'<tr><td>b' * 9000}',
        '${'<span class="katex">' * 500}${'<i></i>' * 50000}',
      ],
    ),
    'BuiltInHighlighter': (
      (code) => const BuiltInHighlighter().highlight(code, language: 'md'),
      ['```md\n' * 20000, '```html\n<!--\n```\n' * 30000],
    ),
  };

  for (final MapEntry(key: name, value: (read, texts)) in inputs.entries) {
    test('$name should read hostile input in linear time', () {
      final clock = Stopwatch()..start();
      texts.forEach(read);
      expect(clock.elapsed, lessThan(const Duration(seconds: 15)));
    });
  }
}
