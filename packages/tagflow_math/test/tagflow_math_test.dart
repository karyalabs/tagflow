import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tagflow_math/tagflow_math.dart';

import 'math_fonts.dart';

const _style = TextStyle(fontSize: 20, color: Color(0xFF000000));

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double textScale = 1,
  TextDirection textDirection = TextDirection.ltr,
}) => tester.pumpWidget(
  MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
    child: Directionality(
      textDirection: textDirection,
      child: Align(alignment: Alignment.topLeft, child: child),
    ),
  ),
);

void main() {
  setUpAll(loadMathFonts);

  testWidgets('should be as wide and tall as its glyphs', (tester) async {
    await _pump(tester, const TagflowMath('x', style: _style));

    // KaTeX_Math-Italic: x is 0.57153 em wide and 0.43056 em tall.
    final size = tester.getSize(find.byType(TagflowMath));
    expect(size.width, moreOrLessEquals(0.57153 * 1.21 * 20, epsilon: 0.01));
    expect(size.height, moreOrLessEquals(0.43056 * 1.21 * 20, epsilon: 0.01));
  });

  testWidgets('should sit on the baseline of the text', (tester) async {
    await _pump(
      tester,
      const Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          TagflowMath('x', key: Key('plain'), style: _style),
          TagflowMath(r'x_{\frac{a}{b}}', key: Key('deep'), style: _style),
        ],
      ),
    );

    // Neither has anything above the x, so only the deep one reaches lower.
    final plain = tester.getRect(find.byKey(const Key('plain')));
    final deep = tester.getRect(find.byKey(const Key('deep')));
    expect(deep.top, moreOrLessEquals(plain.top, epsilon: 0.01));
    expect(deep.bottom, greaterThan(plain.bottom + 5));
  });

  testWidgets('should follow the text scale once', (tester) async {
    Future<double> widthAt(double scale, Widget math) async {
      await _pump(tester, math, textScale: scale);
      return tester.getSize(find.byKey(const Key('math'))).width;
    }

    const block = TagflowMath('a+b', key: Key('math'), style: _style);
    final one = await widthAt(1, block);
    expect(await widthAt(2, block), moreOrLessEquals(2 * one, epsilon: 0.01));

    // Text scales the widgets inside it by itself.
    final inline = Text.rich(
      TagflowMath.span('a+b', style: _style),
      key: const Key('math'),
      style: _style,
    );
    final spanOne = await widthAt(1, inline);
    final spanTwo = await widthAt(2, inline);
    expect(spanTwo, moreOrLessEquals(2 * spanOne, epsilon: 2));
  });

  testWidgets('should scroll display math that is too wide', (tester) async {
    await _pump(
      tester,
      SizedBox(
        width: 100,
        child: TagflowMath('x + ' * 20, display: true, style: _style),
      ),
      textDirection: TextDirection.rtl,
    );

    expect(tester.takeException(), isNull);
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scrollable.position.maxScrollExtent, greaterThan(100));
    expect(scrollable.axisDirection, AxisDirection.right);
  });

  testWidgets('should break inline math after a relation', (tester) async {
    Widget math(String tex) => SizedBox(
      width: 180,
      child: Text.rich(TagflowMath.span(tex, style: _style), style: _style),
    );
    final pieces = find.byWidgetPredicate(
      (widget) => widget is Semantics && widget.properties.label != null,
    );

    for (final direction in TextDirection.values) {
      await _pump(
        tester,
        math('abcdefgh = ijklmnop'),
        textDirection: direction,
      );
      expect(pieces, findsNWidgets(2));
      expect(
        tester.getTopLeft(pieces.last).dy,
        greaterThan(tester.getTopLeft(pieces.first).dy),
      );
    }

    // On one line, the pieces keep their order in text from the right.
    await _pump(
      tester,
      Text.rich(TagflowMath.span('abcdefgh = ijklmnop', style: _style)),
      textDirection: TextDirection.rtl,
    );
    expect(
      tester.getTopLeft(pieces.last).dx,
      greaterThan(tester.getTopLeft(pieces.first).dx),
    );

    await _pump(tester, math('x > 0'));
    expect(pieces, findsOneWidget);
  });

  testWidgets('should show source it cannot read', (tester) async {
    for (final tex in [r'\foo', r'\frac{', r'\begin{x} a', '', '}{', r'^\']) {
      await _pump(tester, TagflowMath(tex, display: true, style: _style));
      expect(tester.takeException(), isNull, reason: tex);
    }
    await _pump(tester, const TagflowMath(r'\foo', style: _style));
    // Four typewriter characters of 0.525 em.
    expect(
      tester.getSize(find.byType(TagflowMath)).width,
      moreOrLessEquals(4 * 0.525 * 1.21 * 20, epsilon: 0.01),
    );
  });

  testWidgets('should speak the formula or the given label', (tester) async {
    final semantics = tester.ensureSemantics();

    await _pump(tester, const TagflowMath('x^2', style: _style));
    expect(find.bySemanticsLabel('x squared'), findsOneWidget);

    await _pump(tester, const TagflowMath('x^3', style: _style));
    expect(find.bySemanticsLabel('x cubed'), findsOneWidget);

    await _pump(
      tester,
      const TagflowMath('x^2', style: _style, semanticsLabel: 'x al cuadrado'),
    );
    expect(find.bySemanticsLabel('x al cuadrado'), findsOneWidget);

    semantics.dispose();
  });

  testWidgets('should take its color from the text around it', (tester) async {
    const teal = Color(0xFF008080);
    await _pump(
      tester,
      const DefaultTextStyle(
        style: TextStyle(fontSize: 20, color: teal),
        child: TagflowMath(r'\overline{x}'),
      ),
    );

    expect(
      tester.renderObject<RenderBox>(find.byType(TagflowMath)),
      paints..rect(color: teal),
    );
  });
}
