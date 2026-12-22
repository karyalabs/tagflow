import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart' hide TableCell;
import 'package:flutter_test/flutter_test.dart';
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';

// A phone-sized page that lays its child out at the full screen.
Widget _phone(Widget child, {bool disableAnimations = false}) => WidgetsApp(
  color: const Color(0xFFFFFFFF),
  builder: (context, _) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: disableAnimations),
    child: Center(child: SizedBox(width: 320, height: 600, child: child)),
  ),
);

ParagraphBlock _p(String id, String text) =>
    ParagraphBlock(id: id, spans: [Span(text)]);

void main() {
  group('TagflowSliver', () {
    final document = TagflowDocument(
      blocks: [for (var i = 0; i < 1000; i++) _p('p$i', 'Block $i')],
    );

    testWidgets('should build only the blocks near the viewport', (
      tester,
    ) async {
      await tester.pumpWidget(
        _phone(
          CustomScrollView(
            slivers: [
              TagflowSliver(
                document: document,
                registry: const TagflowRegistry().override<ParagraphBlock>(
                  (context, block) =>
                      SizedBox(height: 40, child: context.text(block.spans)),
                ),
              ),
            ],
          ),
        ),
      );

      expect(find.text('Block 0', findRichText: true), findsOneWidget);
      expect(find.text('Block 999', findRichText: true), findsNothing);
      expect(find.byType(RichText).evaluate().length, lessThan(50));

      await tester.scrollUntilVisible(
        find.text('Block 120', findRichText: true),
        2000,
      );
      expect(find.text('Block 0', findRichText: true), findsNothing);
    });
  });

  group('images', () {
    final image = ImageBlock(
      id: 'i',
      url: Uri.parse('https://example.com/cat.png'),
      alt: 'A cat',
      width: 640,
      height: 320,
    );

    testWidgets('should scale down to the width and keep the aspect ratio', (
      tester,
    ) async {
      await tester.pumpWidget(
        _phone(TagflowView(document: TagflowDocument(blocks: [image]))),
      );
      await tester.pump();

      expect(tester.getSize(find.byType(AspectRatio)), const Size(320, 160));
      expect(find.text('A cat'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('should report taps and expose a screen reader tap action', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final tapped = <ImageBlock>[];
      final resolved = <Uri>[];
      await tester.pumpWidget(
        _phone(
          TagflowScope(
            imageResolver: (image) {
              resolved.add(image.url);
              return NetworkImage('${image.url}');
            },
            child: TagflowView(
              document: TagflowDocument(blocks: [image]),
              onImage: tapped.add,
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byType(AspectRatio));
      expect(tapped, [image]);
      expect(resolved, [image.url]);
      expect(
        tester.getSemantics(find.bySemanticsLabel('A cat')),
        matchesSemantics(
          label: 'A cat',
          isImage: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      handle.dispose();
    });
  });

  testWidgets('should scroll a wide table instead of squeezing it', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    TableCell cell(String id, String text) =>
        TableCell(children: [_p('$id.p', text)]);
    await tester.pumpWidget(
      _phone(
        TagflowView(
          document: TagflowDocument(
            blocks: [
              TableBlock(
                id: 't',
                headerRows: 1,
                columns: List.filled(4, ColumnAlignment.start),
                rows: [
                  for (var r = 0; r < 2; r++)
                    [
                      for (var c = 0; c < 4; c++)
                        cell('$r.$c', 'Row $r column $c with some text'),
                    ],
                ],
              ),
            ],
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(Table)).width, greaterThan(320));
    final scrollable = tester.widget<Scrollable>(find.byType(Scrollable));
    expect(scrollable.axisDirection, AxisDirection.right);
    final header = tester.getSemantics(
      find.text('Row 0 column 0 with some text', findRichText: true),
    );
    expect(header.role, SemanticsRole.columnHeader);
    expect(header.parent?.role, SemanticsRole.row);
    handle.dispose();
  });

  group('TagflowStreamView', () {
    for (final reduced in [false, true]) {
      testWidgets('should ${reduced ? 'not ' : ''}fade in new blocks '
          'when reduced motion is ${reduced ? 'on' : 'off'}', (tester) async {
        final stream = MarkdownStream();
        await tester.pumpWidget(
          _phone(
            TagflowStreamView(updates: stream.updates),
            disableAnimations: reduced,
          ),
        );

        stream.add('First.\n\n');
        await tester.pump();
        double opacityOf(String text) {
          final fade = find.ancestor(
            of: find.text(text, findRichText: true),
            matching: find.byType(FadeTransition),
          );
          return fade.evaluate().isEmpty
              ? 1
              : tester.widget<FadeTransition>(fade.first).opacity.value;
        }

        expect(opacityOf('First.'), reduced ? 1 : lessThan(1));
        await tester.pumpAndSettle();
        expect(opacityOf('First.'), 1);

        stream
          ..add('Second.')
          ..close();
        await tester.pump();
        expect(opacityOf('First.'), 1);
        expect(opacityOf('Second.'), reduced ? 1 : lessThan(1));
        await tester.pumpAndSettle();
      });
    }
  });
}
