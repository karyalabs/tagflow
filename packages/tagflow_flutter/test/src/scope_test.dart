import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tagflow/build.dart';
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';

Widget _app(Widget child) => WidgetsApp(
  color: const Color(0xFFFFFFFF),
  builder: (context, _) => SingleChildScrollView(child: child),
);

class _French extends TagflowStrings {
  const _French();

  @override
  String callout(CalloutTone tone) => 'Remarque';
}

void main() {
  testWidgets('should fill in what an inner scope leaves out from outer ones', (
    tester,
  ) async {
    final theme = TagflowTheme.from(body: const TextStyle(fontSize: 20));
    late TagflowBlockContext seen;
    Widget text(String value) => Text(value);
    await tester.pumpWidget(
      _app(
        TagflowScope(
          theme: theme,
          strings: const _French(),
          registry: const TagflowRegistry()
              .override<HeadingBlock>((_, _) => text('outer heading'))
              .override<QuoteBlock>((_, _) => text('outer quote')),
          child: TagflowScope(
            registry: const TagflowRegistry()
                .override<HeadingBlock>((_, _) => text('inner heading'))
                .override<DividerBlock>((_, _) => text('inner divider')),
            child: TagflowView(
              document: doc([
                heading(1, 'x'),
                quote('x'),
                divider(),
                callout(CalloutTone.note, 'x'),
              ]),
              registry: const TagflowRegistry().override<DividerBlock>((
                context,
                _,
              ) {
                seen = context;
                return text('view divider');
              }),
            ),
          ),
        ),
      ),
    );
    expect(find.text('inner heading'), findsOneWidget);
    expect(find.text('outer quote'), findsOneWidget);
    expect(find.text('view divider'), findsOneWidget);
    expect(find.text('Remarque'), findsOneWidget);
    expect(seen.theme, theme);
  });

  testWidgets('should decorate every block and replace claimed spans', (
    tester,
  ) async {
    final decorated = <String>[];
    await tester.pumpWidget(
      _app(
        TagflowView(
          document: doc([
            quote(paragraph(['Hi ', link('@ana', 'user:1'), '!'])),
          ]),
          registry: const TagflowRegistry()
              .decorate((_, block, child) {
                decorated.add(block.id);
                return child;
              })
              .overrideSpans(
                (_, span, style) => span.link?.scheme == 'user'
                    ? TextSpan(text: 'Ana', style: style)
                    : null,
              ),
        ),
      ),
    );
    expect(decorated, ['b0', 'b0.0']);
    expect(find.text('Hi Ana!', findRichText: true), findsOneWidget);
  });

  testWidgets('should rebuild only the blocks an update changes', (
    tester,
  ) async {
    final built = <String>[];
    Widget count(TagflowBlockContext context, Block block, Widget child) {
      built.add(block.id);
      return child;
    }

    Future<void> pump(String second) => tester.pumpWidget(
      _app(
        TagflowView(
          // Equal settings and content, built anew each time.
          document: doc([
            paragraph('one'),
            quote([paragraph('kept'), paragraph(second)]),
          ]),
          registry: const TagflowRegistry().decorate(count),
        ),
      ),
    );
    await pump('two');
    expect(built, ['b0', 'b1', 'b1.0', 'b1.1']);
    built.clear();
    await pump('three');
    expect(built, isNot(contains('b0')));
    expect(built, contains('b1.1'));
    expect(find.text('three', findRichText: true), findsOneWidget);
    built.clear();
    await pump('three');
    expect(built, isEmpty);
  });

  test('should derive every style from a few typographic choices', () {
    final theme = TagflowTheme.from(
      body: const TextStyle(fontFamily: 'Serif', fontSize: 20),
      heading: const TextStyle(fontFamily: 'Sans', letterSpacing: -1),
      palette: TagflowPalette.dark,
    );
    expect(theme.headingStyle(1).fontFamily, 'Sans');
    expect(theme.headingStyle(1).fontSize, 35);
    expect(theme.paragraphStyle.color, TagflowPalette.dark.ink);
    expect(theme.mutedStyle.fontFamily, 'Serif');
    expect(theme.blockSpacing, 15);
    expect(theme.lerp(theme, 0.5), theme);
  });
}
