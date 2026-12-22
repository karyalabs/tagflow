import 'package:tagflow/build.dart';
import 'package:tagflow/tagflow.dart';
import 'package:test/test.dart';

List<String> _ids(TagflowDocument document) =>
    document.allBlocks.map((b) => b.id).toList();

void main() {
  test('should assign the same positional ids as the JSON codec', () {
    final built = doc([
      heading(1, 'Title'),
      bullets([
        'one',
        item(
          'two',
          children: [
            numbered(['nested']),
          ],
        ),
      ]),
      table([
        ['A', 'B'],
        ['1', bold('2')],
      ], headerRows: 1),
    ]);
    final decoded = TagflowJson.decodeBlocks(
      TagflowJson.encodeBlocks(built.blocks).map((json) {
        // Drop every id so the codec assigns its own.
        Object? strip(Object? value) => switch (value) {
          final Map<String, Object?> map => {
            for (final MapEntry(:key, :value) in map.entries)
              if (key != 'id') key: strip(value),
          },
          final List<Object?> list => list.map(strip).toList(),
          _ => value,
        };
        return strip(json);
      }).toList(),
      assignIds: true,
    );

    expect(decoded, built.blocks);
    expect(_ids(built), contains('b1.1.1.0.0'));
  });

  test('should keep explicit ids and never repeat one', () {
    final built = doc([
      paragraph('first'),
      paragraph('named', id: 'b0'),
      quote([paragraph('inside', id: 'b2.0'), paragraph('next')]),
    ]);

    expect(_ids(built), ['b0_2', 'b0', 'b2', 'b2.0', 'b2.1']);
  });

  test('should build an empty document', () {
    expect(doc([]), TagflowDocument.empty());
  });

  test('should turn inline content into spans with marks and links', () {
    final url = Uri.parse('https://example.com');
    expect(
      spans([
        'Read ',
        link(bold(['the ', italic('docs')]), '$url'),
        bold(math('x^2')),
        '',
      ]),
      [
        Span('Read '),
        Span('the ', marks: const {Mark.strong}, link: url),
        Span('docs', marks: const {Mark.strong, Mark.emphasis}, link: url),
        Span('x^2', marks: const {Mark.strong, Mark.math}),
      ],
    );
  });

  test('should reject content that is not text or spans', () {
    expect(() => spans(42), throwsArgumentError);
    expect(() => quote(['text', divider()]), throwsArgumentError);
    expect(() => heading(7, 'too deep'), throwsRangeError);
  });

  test('should wrap list entries that are not items in items', () {
    final list =
        doc([
              bullets([
                'plain',
                task('done', done: true),
                codeBlock('x()', language: 'dart'),
              ]),
            ]).blocks.single
            as ListBlock;

    expect(list.items.map((i) => i.checked), [null, true, null]);
    expect(list.items.last.children.single, isA<CodeBlock>());
  });

  test('should take an existing block with its ids', () {
    final existing = ListItem(
      id: 'kept',
      children: [
        ParagraphBlock(id: 'kept.p', spans: [Span('x')]),
      ],
    );
    final built = doc([
      numbered([BlockDraft.of(existing), 'new'], start: 3),
    ]);

    expect(_ids(built), ['b0', 'kept', 'kept.p', 'b0.1', 'b0.1.0']);
  });

  test('should build every kind of block', () {
    final built = doc([
      callout(CalloutTone.tip, 'Body', title: 'Tip'),
      disclosure('More', [paragraph('hidden')], expanded: true),
      image('https://example.com/a.png', alt: 'A', link: '/a'),
      mathBlock('x^2'),
      divider(),
      embed('acme.chart@1', attributes: {'n': 1}),
    ]);

    expect(built.blocks.map((b) => b.runtimeType), [
      CalloutBlock,
      DisclosureBlock,
      ImageBlock,
      MathBlock,
      DividerBlock,
      EmbedBlock,
    ]);
    expect((built.blocks[2] as ImageBlock).link, Uri.parse('/a'));
  });
}
