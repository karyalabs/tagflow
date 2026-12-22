import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide TableCell;
import 'package:flutter_test/flutter_test.dart';
import 'package:tagflow/build.dart';
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';

Widget _app(
  Widget child, {
  TextStyle? style,
  TextDirection direction = TextDirection.ltr,
  MediaQueryData media = const MediaQueryData(),
}) => MediaQuery(
  data: media,
  child: WidgetsApp(
    color: const Color(0xFFFFFFFF),
    textStyle: style,
    builder: (_, _) => Directionality(
      textDirection: direction,
      // The focus starts here, as it does on a route.
      child: FocusScope(
        autofocus: true,
        child: Overlay.wrap(child: SingleChildScrollView(child: child)),
      ),
    ),
  ),
);

final _markdown = const MarkdownAdapter().parse;

/// The size of the first piece of text that reads [text].
double? _fontSize(WidgetTester tester, String text) {
  double? size;
  for (final rich in tester.widgetList<RichText>(find.byType(RichText))) {
    rich.text.visitChildren((span) {
      if (span is TextSpan && span.text == text) size ??= span.style?.fontSize;
      return size == null;
    });
  }
  return size;
}

void main() {
  testWidgets('should reach every link and control with the keyboard', (
    tester,
  ) async {
    final log = <String>[];
    await tester.pumpWidget(
      _app(
        TagflowView(
          document: _markdown('''
See [one](https://a.com/1) and [**t**wo](https://a.com/2).

- [ ] Task with [a link](https://a.com/3)

[![Badge](https://a.com/i.png)](https://a.com/4)

<details><summary>More</summary>

Hidden

</details>
'''),
          onLink: (url) => log.add(url.path),
          onTask: (item) => log.add('task'),
        ),
      ),
    );

    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    }
    await tester.pump();

    expect(log, ['/1', '/2', 'task', '/3', '/4']);
    expect(find.text('Hidden', findRichText: true), findsOneWidget);
  });

  testWidgets('should keep a link on what a span builder returns', (
    tester,
  ) async {
    final opened = <Uri>[];
    await tester.pumpWidget(
      _app(
        TagflowView(
          document: _markdown('Ask [ada](https://a.com/ada) first.'),
          onLink: opened.add,
          registry: const TagflowRegistry().overrideSpans(
            (context, span, style) => span.link == null
                ? null
                : const WidgetSpan(child: SizedBox.square(dimension: 20)),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(SizedBox).last);

    expect(opened, [Uri.parse('https://a.com/ada')]);
  });

  group('rebuilds', () {
    var built = 0;
    final counting = const TagflowRegistry().decorate((_, _, child) {
      built++;
      return child;
    });

    testWidgets('should not happen for a new callback, which still gets '
        'called', (tester) async {
      final document = _markdown('[link](https://a.com)\n\nText');
      final calls = <int>[];
      Widget view(int generation) => _app(
        TagflowView(
          document: document,
          registry: counting,
          onLink: (_) => calls.add(generation),
        ),
      );
      await tester.pumpWidget(view(1));
      built = 0;
      await tester.pumpWidget(view(2));
      await tester.tapOnText(find.textRange.ofSubstring('link'));

      expect(built, 0);
      expect(calls, [2]);
    });

    testWidgets('should leave the finished items of a growing list alone', (
      tester,
    ) async {
      final items = [for (var i = 0; i < 50; i++) '- item $i'].join('\n');
      Widget view(String text) =>
          _app(TagflowView(document: _markdown(text), registry: counting));
      await tester.pumpWidget(view(items));
      built = 0;
      await tester.pumpWidget(view('$items and more'));

      expect(built, 3, reason: 'the list, its last item and that paragraph');
    });
  });

  testWidgets('should copy blocks on their own lines', (tester) async {
    SelectedContent? selected;
    await tester.pumpWidget(
      _app(
        SelectionListener(
          selectionNotifier: SelectionListenerNotifier(),
          child: SelectableRegion(
            selectionControls: emptyTextSelectionControls,
            onSelectionChanged: (content) => selected = content,
            child: TagflowView(
              document: _markdown('''
# Title

First **bold** text.

- one
- [x] two

| a | b |
|---|---|
| c | d |
'''),
            ),
          ),
        ),
      ),
    );

    // Nested groups join their parents one frame at a time.
    await tester.pumpAndSettle();
    tester
        .state<SelectableRegionState>(find.byType(SelectableRegion))
        .selectAll();
    await tester.pump();

    expect(
      selected?.plainText,
      'Title\nFirst bold text.\n• one\n[x] two\na\tb\nc\td',
    );
  });

  testWidgets('should select a TagflowSelectable as a whole', (tester) async {
    SelectedContent? selected;
    await tester.pumpWidget(
      _app(
        SelectableRegion(
          selectionControls: emptyTextSelectionControls,
          onSelectionChanged: (content) => selected = content,
          child: const Text.rich(
            TextSpan(
              text: 'Party ',
              children: [
                WidgetSpan(
                  child: TagflowSelectable(
                    text: ':tada:',
                    child: SizedBox.square(dimension: 20),
                  ),
                ),
                TextSpan(text: ' time'),
              ],
            ),
          ),
        ),
      ),
    );
    final text = tester.getRect(find.byType(RichText).first);
    final gesture = await tester.startGesture(
      text.centerLeft + const Offset(1, 0),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveTo(
      tester.getCenter(find.byType(TagflowSelectable)) + const Offset(5, 0),
    );
    await tester.pump();
    expect(selected?.plainText, 'Party :tada:');

    await gesture.moveTo(
      tester.getCenter(find.byType(TagflowSelectable)) - const Offset(5, 0),
    );
    await gesture.up();
    await tester.pump();
    expect(selected?.plainText, 'Party ');
  });

  testWidgets('should start over with another stream and survive errors', (
    tester,
  ) async {
    final first = MarkdownStream()..add('First');
    await tester.pumpWidget(_app(TagflowStreamView.markdown(first)));
    expect(find.text('First', findRichText: true), findsOneWidget);

    final updates = StreamController<DocumentUpdate>.broadcast();
    addTearDown(updates.close);
    await tester.pumpWidget(
      _app(
        TagflowStreamView(
          updates: updates.stream,
          initial: _markdown('Second'),
        ),
      ),
    );
    expect(find.text('First', findRichText: true), findsNothing);

    updates.addError(StateError('offline'));
    await tester.pump();
    expect(find.text('Second', findRichText: true), findsOneWidget);
  });

  group('text', () {
    testWidgets('should follow the page rather than the platform', (
      tester,
    ) async {
      late TagflowTheme theme;
      await tester.pumpWidget(
        _app(
          DefaultTextStyle(
            style: const TextStyle(color: Color(0xFFEEEEEE)),
            child: Builder(
              builder: (context) {
                theme = TagflowTheme.of(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      expect(theme.paragraphStyle.color, const Color(0xFFEEEEEE));
      expect(theme.codeBlockBackground, TagflowPalette.dark.wash);
    });

    testWidgets('should size code with the text around it', (tester) async {
      await tester.pumpWidget(
        _app(
          TagflowView(
            document: _markdown('# A `b`\n\nC `d`'),
            theme: TagflowTheme.from(),
          ),
        ),
      );

      expect(_fontSize(tester, 'b'), closeTo(28 * 0.9, 0.01));
      expect(_fontSize(tester, 'd'), closeTo(16 * 0.9, 0.01));
    });

    testWidgets('should be bold when the platform asks for it', (tester) async {
      await tester.pumpWidget(
        _app(
          TagflowView(document: doc([paragraph('Text')])),
          media: const MediaQueryData(boldText: true),
        ),
      );
      final weights = <FontWeight?>{};
      tester.widget<RichText>(find.byType(RichText)).text.visitChildren((span) {
        weights.add(span.style?.fontWeight ?? FontWeight.bold);
        return true;
      });

      expect(weights, {FontWeight.bold});
    });
  });

  testWidgets('should read code from the left in right-to-left text', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        TagflowView(document: doc([codeBlock('foo(1);')])),
        direction: TextDirection.rtl,
      ),
    );
    final code = find.text('foo(1);', findRichText: true);

    expect(Directionality.of(tester.element(code)), TextDirection.ltr);
  });

  testWidgets('should give an image in a table the size it asks for', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        TagflowView(
          document: TagflowDocument(
            blocks: [
              TableBlock(
                id: 't',
                columns: const [ColumnAlignment.start],
                rows: [
                  [
                    TableCell(
                      children: [
                        ImageBlock(
                          id: 'i',
                          url: Uri.parse('https://a.com/i.png'),
                          width: 200,
                          height: 100,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
              TableBlock(id: 'e', columns: const [], rows: const [[]]),
            ],
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(AspectRatio)), const Size(200, 100));
  });
}
