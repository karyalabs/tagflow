import 'dart:math';

import 'package:tagflow/tagflow.dart';
import 'package:test/test.dart';

const _answer = '''
# Answer

Some **bold** text and a [link](https://example.com).

```dart
void main() {

  print('hi');
}
```

| Name | Value |
| :--- | ---: |
| one | 1 |

- first
- second
  - nested

> [!NOTE]
> A note

Final words.
''';

/// Answers with every construct a model writes, in the shapes it writes them.
/// Setext headings are left out: only the line below makes them headings.
const _answers = [
  _answer,
  r'''
# Riverpod in *two* steps #

It is **fast**, _tested_ and ***fun*** (see [the `docs`](https://x.io/a_(b)?c=1&d=2 "Docs")).
5 * 3 = 15, 5*3, snake_case, a < b, AT&T, R&amp;D, ~5 minutes, `a ``b`` c`.
Prices are $5, $5-$10 or **$1,200.50** per $PATH. Done! Cited [1][2] and [^note].

1. **Install** it:
   ```bash
   flutter pub add x

   echo "**done**"
   ```
2. Use ~~old~~ <kbd>new</kbd> keys.
   - nested **item**
   - [Link first](https://x.io) then text

- [ ] open **task**
- [x] [done](https://x.io) task

| `Name` | **Value** | Note |
|---|:---:|--:|
| `a \| b` | **1** | [x](https://x.io) |
| $5 | | end |
| - x |     |     |

> Quoted **across
> lines** here.
>
> - and a list

***

![A cat](https://x.io/cat.png)

<details open>
<summary>Why *this* works</summary>

Because `it` does.

</details>

    indented **code**

The $n$th `List<int>` or Vec<T> in $HOME/bin:$PATH, on the $x$-axis.

<p align="center">
  <img src="https://x.io/cat.png" alt="a > b">
</p>

1986 was **`good`**. Line one\
line two of *this
paragraph*.

[^note]: The **note**.
''',
  '''
这是**粗体**和`代码`。 👩‍💻 **ok** 🎉
### Without blank lines ![i](https://x.io/i.png)
[![a](https://x.io/a.png)](https://x.io/1) [![b](https://x.io/b.png)](https://x.io/2)
**Key points:**
- **Speed**: *very* fast
- `code` first
* Other list
* [ ]
* [x] task
~~~dart
final a = "**";
```

~~~
Text after. **Q:** Why?\r
\r
> [!TIP]\r
> Try **this**.\r
''',
];

/// Adds [markdown] to [stream] in chunks of 1 to 8 characters, pausing after
/// each.
Iterable<TagflowDocument> feed(
  MarkdownStream stream,
  String markdown, {
  required int seed,
}) sync* {
  final random = Random(seed);
  for (var start = 0; start < markdown.length;) {
    final end = min(markdown.length, start + 1 + random.nextInt(8));
    stream.add(markdown.substring(start, end));
    yield stream.document;
    start = end;
  }
}

/// The visible text of [block] itself, each character with its marks.
List<String> visible(Block block) => switch (block) {
  ParagraphBlock(:final spans) ||
  HeadingBlock(:final spans) ||
  DisclosureBlock(summary: final spans) => [
    for (final span in spans)
      for (final char in span.text.split(''))
        '$char${span.marks.map((mark) => mark.name).toList()..sort()}',
  ],
  CodeBlock(:final text) => text.split(''),
  _ => const [],
};

void main() {
  test('should only ever add to what a reader sees', () {
    final leaks = RegExp(
      r'\*\*|~~|`|\]\(|!\[|\[ |\|---|^\||^#|&a|<[a-z/]|\\',
      multiLine: true,
    );
    for (final (index, answer) in _answers.indexed) {
      final complete = const MarkdownAdapter().parse(answer);
      for (var seed = 0; seed < 6; seed++) {
        var chunk = 0;
        for (final document in feed(MarkdownStream(), answer, seed: seed)) {
          final reason = 'answer $index, seed $seed, chunk ${chunk++}';
          for (final block in document.allBlocks) {
            final last = complete.find(block.id);
            expect(last.runtimeType, block.runtimeType, reason: reason);
            final text = visible(block);
            expect(text, visible(last!).take(text.length), reason: reason);
            if (block is ParagraphBlock) {
              final plain = [
                for (final span in block.spans)
                  if (!span.has(Mark.code)) span.text,
              ].join(' ');
              expect(leaks.hasMatch(plain), isFalse, reason: plain);
            }
          }
        }
      }
    }
  });

  test('should publish patches that leave finished blocks alone', () {
    for (final answer in _answers) {
      for (var seed = 0; seed < 6; seed++) {
        final stream = MarkdownStream();
        var before = stream.document;
        stream.updates.listen((update) {
          final result = before.apply(update.patch);
          expect(result.value ?? before, update.document);
          // A line of text can hold the start of one more block at most.
          for (var i = 0; i < before.blocks.length - 2; i++) {
            expect(update.document.blocks[i], same(before.blocks[i]));
          }
          before = update.document;
        });
        feed(stream, answer, seed: seed).last;
        stream.close();
        expect(
          stream.document.blocks,
          const MarkdownAdapter().parse(answer).blocks,
        );
      }
    }
  });

  group('should show unfinished Markdown', () {
    for (final (name, open, shown) in [
      ('bold', 'a **bo', 'a **bo**'),
      ('nested marks', '**a *b `c', '**a *b `c`***'),
      ('half a closing delimiter', '**bold*', '**bold**'),
      ('a space before the closing delimiter', '**bold ', '**bold**'),
      ('an opening delimiter', 'a **', 'a'),
      ('a product', '2 * 3 and 5*3 x', '2 * 3 and 5*3 x'),
      ('code with backticks', '``a `b', '``a `b``'),
      ('a link target', '**[text](https://exa', '**text**'),
      ('a link title', '[text](https://x.io "ti', 'text'),
      ('a possible link', 'a [text', 'a'),
      ('a long aside', 'a [${'b ' * 80}', 'a [${'b ' * 80}'),
      ('an image', 'a\n\n![alt](https://x', 'a'),
      ('a linked image', 'a\n\n[![alt](https://x.io/i.png)', 'a'),
      ('a tag', 'a <kb', 'a'),
      ('a character reference', 'a &am', 'a'),
      ('an escape', r'a\', 'a'),
      ('a > in an attribute', 'a <a title="b > c" hr', 'a'),
      ('a type parameter', 'a Vec<T> b', 'a Vec<T> b'),
      ('inline math', r'so $x^2 + ', 'so'),
      ('an ending after math', r'so $n$t', 'so'),
      ('display math', 'so\n\$\$\nx^2\n', 'so'),
      ('a math fence', 'so\n\n```math\nx^2', 'so'),
      ('TeX math', r'so \(x', 'so'),
      ('what may be an escaped link', r'so \[x^2\]', 'so'),
      ('a price', r'costs $5 or', r'costs \$5 or'),
      ('a footnote reference', 'a[^b] c', 'a<sup>1</sup> c'),
      ('a reference link', 'a [b][c] d', 'a b d'),
      ('a definition', 'a\n\n[c]: https://x.i', 'a'),
      ('a heading marker', 'a\n#', 'a'),
      ('a closing heading marker', '# a ##', '# a'),
      ('a task', '- a\n- [', '- a'),
      ('a bullet', '- a\n-', '- a'),
      ('a number', '1. a\n2', '1. a'),
      ('a setext underline', 'a\n--', 'a'),
      ('an alert', 'a\n\n> [!NO', 'a'),
      ('a code fence', 'a\n```da', 'a'),
      ('a closing fence', '```\na\n``', '```\na\n```'),
      ('blank lines in code', '```\na\n\n', '```\na\n```'),
      ('a table header', 'a\n\n| b | c |\n| --', 'a'),
      ('a table cell', '| a |\n|-|\n| **b', '| a |\n|-|\n| **b** |'),
      (
        'a summary',
        '<details>\n<summary>Wh',
        '<details>\n<summary>Wh</summary>\n</details>',
      ),
    ]) {
      test('with $name', () {
        final stream = MarkdownStream()..add(open);
        expect(
          stream.document.blocks,
          const MarkdownAdapter().parse(shown).blocks,
        );
      });
    }
  });

  test('should keep finished items of an open list as they are', () {
    final stream = MarkdownStream()..add('1. **one**\n2. two\n3. th');
    List<ListItem> items() => (stream.document.blocks[0] as ListBlock).items;
    final before = items();
    stream.add('ree\n   - nested\n4. four\n');
    expect(items().take(2), [same(before[0]), same(before[1])]);
    expect(items().map((item) => item.id), ['b0.0', 'b0.1', 'b0.2', 'b0.3']);
    expect(items()[2].children.last, isA<ListBlock>());
  });

  test('should not show half a character or line break', () {
    final stream = MarkdownStream()..add('a\r');
    expect(stream.text, 'a\r');
    stream.add('\n\u{1F389}'.substring(0, 2));
    expect(plainText((stream.document.blocks[0] as ParagraphBlock).spans), 'a');
    stream.add('\u{1F389}'.substring(1));
    expect(
      stream.document.blocks,
      const MarkdownAdapter().parse('a\r\n\u{1F389}').blocks,
    );
  });

  test('should stay within the block limit of the policy', () {
    final stream = MarkdownStream(
      adapter: const MarkdownAdapter(policy: ContentPolicy(maxBlocks: 4)),
    );
    for (final item in ['- a\n', '- b\n', '- c\n', '\n```\nd\n']) {
      stream.add(item);
      expect(stream.document.allBlocks.length, lessThanOrEqualTo(4));
    }
  });

  test('should round trip every patch through JSON', () async {
    final stream = MarkdownStream();
    final updates = <DocumentUpdate>[];
    final done = stream.updates.forEach(updates.add);
    for (var i = 0; i < _answer.length; i += 5) {
      stream.add(_answer.substring(i, min(i + 5, _answer.length)));
    }
    stream.close();
    await done;

    var remote = TagflowDocument.empty();
    for (final update in updates) {
      final json = TagflowJson.encodePatch(update.patch);
      final result = remote.apply(TagflowJson.decodePatch(json));
      expect(result.isAccepted, isTrue, reason: '$result');
      remote = result.value!;
    }
    expect(remote, stream.document);
    expect(updates.last.isClosed, isTrue);
    expect(() => stream.add('x'), throwsStateError);
  });

  test('should close with the text so far when the source fails', () async {
    final stream = MarkdownStream();
    final source = Stream<String>.multi((sink) {
      sink
        ..add('# Partial')
        ..addError(StateError('connection lost'))
        ..close();
    });
    await expectLater(stream.addStream(source), throwsStateError);
    expect(stream.isClosed, isTrue);
    expect(stream.document.blocks.single, isA<HeadingBlock>());
  });
}
