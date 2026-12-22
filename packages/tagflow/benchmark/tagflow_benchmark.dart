// A command line tool, so printing is its output.
// ignore_for_file: avoid_print
import 'dart:convert';

import 'package:tagflow/html.dart';
import 'package:tagflow/tagflow.dart';

/// Measures the parts of tagflow whose cost must stay linear.
///
/// ```bash
/// cd packages/tagflow
/// dart run benchmark/tagflow_benchmark.dart         # everything
/// dart run benchmark/tagflow_benchmark.dart 50      # 50 KB streams
/// dart run benchmark/tagflow_benchmark.dart 200 stream  # matching names
/// ```
///
/// Streams arrive in chunks of [_chunk] characters, about one model token.
/// Compare two stream sizes: a cost per chunk that grows with the size is
/// quadratic in total.
void main(List<String> arguments) {
  final kilobytes = arguments.isEmpty ? 200 : int.parse(arguments[0]);
  final filter = arguments.length > 1 ? arguments[1] : '';

  void run(String name, String Function() measure) {
    if (!name.contains(filter)) return;
    print('${name.padRight(34)} ${measure()}');
  }

  // Warm up the parser, so the first line is comparable to the others.
  _stream(_repeat(_answer, 20000));

  for (final (name, text) in [
    ('answer', _repeat(_answer, kilobytes * 1000)),
    ('code block', '```dart\n${_repeat(_code, kilobytes * 1000)}'),
    ('list', _repeat(_listItem, kilobytes * 1000)),
  ]) {
    run('stream $kilobytes KB $name', () => _stream(text));
  }

  final markdown = _repeat(_answer, 1000 * 1000);
  final parsed = const MarkdownAdapter().parse(markdown);
  final html = const HtmlWriter().write(parsed);
  run(
    'parse 1 MB Markdown',
    () => _time(() => const MarkdownAdapter().parse(markdown)),
  );
  run(
    'parse 1 MB HTML',
    () => _time(() => const HtmlAdapter().parse(html.substring(0, 1000000))),
  );

  ParagraphBlock block(int i, [String text = 'Some text']) =>
      ParagraphBlock(id: 'p$i', spans: [Span(text)]);
  final blocks = [for (var i = 0; i < 10000; i++) block(i)];
  final document = TagflowDocument(blocks: blocks);
  for (final (name, next) in [
    ('one edit', [...blocks]..[5000] = block(5000, 'Edited')),
    (
      '1,000 edits',
      [
        for (final (i, b) in blocks.indexed)
          if (i % 10 == 0) block(i, 'x') else b,
      ],
    ),
    ('first block to the end', [...blocks.skip(1), blocks.first]),
    ('all new', [for (var i = 0; i < 10000; i++) block(i + 10000)]),
  ]) {
    final patch = DocumentPatch(baseRevision: 0, ops: diffBlocks(blocks, next));
    run(
      'diff 10,000 blocks, $name',
      () => '${_time(() => diffBlocks(blocks, next))}, ${patch.ops.length} ops',
    );
    run(
      'apply 10,000 blocks, $name',
      () => _time(() => document.apply(patch).value!),
    );
  }

  final json = jsonEncode(TagflowJson.encodeDocument(document));
  run(
    'encode 10,000 blocks to JSON',
    () => _time(() => jsonEncode(TagflowJson.encodeDocument(document))),
  );
  run(
    'decode 10,000 blocks from JSON',
    () => _time(() => TagflowJson.decodeDocument(jsonDecode(json))),
  );
}

const _chunk = 5;

/// Streams [text] in small chunks and closes the stream.
String _stream(String text) {
  final stream = MarkdownStream();
  final watch = Stopwatch()..start();
  var slowest = 0;
  for (var start = 0; start < text.length; start += _chunk) {
    final before = watch.elapsedMicroseconds;
    final end = start + _chunk;
    stream.add(text.substring(start, end < text.length ? end : text.length));
    final spent = watch.elapsedMicroseconds - before;
    if (spent > slowest) slowest = spent;
  }
  final chunks = (text.length / _chunk).ceil();
  final average = watch.elapsedMicroseconds / chunks;
  final total = watch.elapsedMilliseconds;
  stream.close();
  final close = watch.elapsedMilliseconds - total;
  return '${average.toStringAsFixed(1)} us per chunk '
      '(slowest ${(slowest / 1000).toStringAsFixed(1)} ms), '
      '$total ms in all, close $close ms';
}

/// The median time of [work] over a few runs.
String _time(Object? Function() work) {
  final times = <int>[];
  for (var i = 0; i < 5; i++) {
    final watch = Stopwatch()..start();
    work();
    times.add(watch.elapsedMicroseconds);
  }
  times.sort();
  return '${(times[2] / 1000).toStringAsFixed(1)} ms';
}

String _repeat(String text, int length) =>
    (text * (length ~/ text.length + 1)).substring(0, length);

const _listItem =
    '- **Item** with some text and a [link](https://example.com/a)\n';

const _code =
    "final answer = compute(41) + 1; // Explain `why`\n\nprint('hi');\n";

const _answer = '''
## A section

Some **bold** text, some `code` and a [link](https://example.com/page), in a
paragraph of the usual length for an answer.

1. First **step**
2. Second step
   - With a detail

```dart
void main() {
  print('hi');
}
```

| Name | Value |
| :--- | ---: |
| one | 1 |
| two | 2 |

> [!NOTE]
> A note to finish.

''';
