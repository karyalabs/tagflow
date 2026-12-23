import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide TableCell;
import 'package:flutter_test/flutter_test.dart';
import 'package:kata/kata.dart';
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart' show TagflowHighlight;
import 'package:tagflow_kata/tagflow_kata.dart';

TagflowDocument _document() {
  final parsed = const MarkdownAdapter().parse(r'''
# Notes

See [the docs](https://example.com) or [mail](mailto:a@b.c).

- [ ] Ship it
- [x] Write it

```dart
main() {}
```

$$
x^2
$$
''');
  return TagflowDocument(
    blocks: [
      ...parsed.blocks,
      DisclosureBlock(
        id: 'more',
        summary: [Span('More')],
        children: [
          ParagraphBlock(id: 'hidden', spans: [Span('Hidden')]),
        ],
      ),
    ],
  );
}

void main() {
  group('DocumentReader', () {
    late DocumentReader reader;
    setUp(() => reader = DocumentReader(_document()));
    tearDown(() => reader.dispose());

    test('should read one unit per block with its targets', () {
      expect(
        [
          for (final unit in reader.units)
            [for (final target in unit.targets) target.label],
        ],
        [
          ['Heading level 1, Notes'],
          ['See the docs or mail.', 'Link, the docs', 'Link, mail'],
          ['Item 1 of 2, Ship it', 'Checkbox, not checked'],
          ['Item 2 of 2, Write it', 'Checkbox, checked'],
          ['Code, dart, 1 line', 'Copy code'],
          ['Math, x^2', 'Copy math'],
          ['More', 'Expand'],
        ],
      );
      expect(reader.activeTarget?.label, 'Heading level 1, Notes');
    });

    test('should move with kata intents and activate links', () {
      reader.cursor
        ..apply(const MoveGroup(by: 1))
        ..apply(const MoveActive(by: 2));
      expect(
        reader.activate(),
        isA<OpenLink>().having(
          (action) => action.url,
          'url',
          Uri.parse('mailto:a@b.c'),
        ),
      );
    });

    test('should return a patch that checks a task', () {
      final item = reader.units[2].id;
      reader.cursor.apply(HighlightChoice(groupId: item, itemId: 'task'));
      final action = reader.activate()! as ChangeDocument;
      final next = reader.document.apply(action.patch).value!;
      reader.update(next);
      expect(reader.activeTarget?.label, 'Checkbox, checked');
    });

    test('should reveal disclosure content when toggled', () {
      reader.cursor.apply(
        const HighlightChoice(groupId: 'more', itemId: 'toggle'),
      );
      expect(reader.activate(), isA<ToggleDisclosure>());
      expect(reader.units.last.label, 'Hidden');
      expect(reader.activeTarget?.label, 'Collapse');
    });

    test('should open the open disclosures of an update', () {
      reader.update(
        TagflowDocument(
          blocks: [
            ...reader.document.blocks,
            DisclosureBlock(
              id: 'new',
              summary: [Span('New')],
              initiallyExpanded: true,
              children: [
                ParagraphBlock(id: 'shown', spans: [Span('Shown')]),
              ],
            ),
          ],
        ),
      );
      expect(reader.expanded, {'new'});
      expect(reader.units.last.label, 'Shown');
    });

    test('should read an empty document without a cursor', () {
      final empty = DocumentReader(TagflowDocument(blocks: const []));
      addTearDown(empty.dispose);
      expect(empty.activeTarget, isNull);
      expect(empty.activate(), isNull);
    });
  });

  testWidgets('should scroll only as far as the active block needs', (
    tester,
  ) async {
    final reader = DocumentReader(
      const MarkdownAdapter().parse(
        [for (var i = 0; i < 40; i++) 'Paragraph $i'].join('\n\n'),
      ),
    );
    addTearDown(reader.dispose);
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFFFFFFFF),
        builder: (context, _) => SingleChildScrollView(
          child: TagflowReaderView(reader: reader, autofocus: true),
        ),
      ),
    );
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(position.pixels, 0);

    for (var i = 0; i < 30; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    final last = tester.getRect(find.text('Paragraph 31'));
    expect(position.pixels, greaterThan(0));
    expect(last.bottom, inInclusiveRange(540, 600));
  });

  testWidgets('should drive the reader from the keyboard', (tester) async {
    final reader = DocumentReader(_document());
    addTearDown(reader.dispose);
    final actions = <TagflowAction>[];
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFFFFFFFF),
        builder: (context, _) => SingleChildScrollView(
          child: TagflowReaderView(
            reader: reader,
            onAction: actions.add,
            autofocus: true,
          ),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Hidden'), findsOneWidget);
    expect(actions.single, isA<ToggleDisclosure>());

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(reader.expanded, isEmpty);

    await tester.tap(find.text('Ship it'));
    expect(
      actions.last,
      isA<ChangeDocument>().having(
        (action) =>
            reader.document.apply(action.patch).value!.find(reader.units[2].id),
        'item',
        isA<ListItem>().having((item) => item.checked, 'checked', isTrue),
      ),
    );
    expect(reader.activeTarget?.label, 'Checkbox, not checked');
  });

  testWidgets('should mark the target and leave focused children their keys', (
    tester,
  ) async {
    final reader = DocumentReader(
      const MarkdownAdapter().parse(
        '- [one](https://a.com/1) and [two](https://a.com/2)\n\n'
        '```\ncode\n```',
      ),
    );
    addTearDown(reader.dispose);
    final actions = <TagflowAction>[];
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFFFFFFFF),
        builder: (context, _) => TagflowReaderView(
          reader: reader,
          onAction: actions.add,
          autofocus: true,
        ),
      ),
    );
    await tester.pump();
    for (var i = 0; i < 2; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    }
    await tester.pump();
    final mark = tester.widget<TagflowHighlight>(find.byType(TagflowHighlight));
    expect(reader.document.find(mark.blockId!), isA<ParagraphBlock>());
    expect(mark.link, 1);

    // The two links, then the copy button.
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(actions.single, isA<CopyText>());
    await tester.pump(const Duration(seconds: 3));
  });
}
