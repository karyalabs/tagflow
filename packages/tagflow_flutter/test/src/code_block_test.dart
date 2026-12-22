import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide TableCell;
import 'package:flutter_test/flutter_test.dart';
import 'package:tagflow/code.dart';
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';

final _block = CodeBlock(id: 'c', text: 'final x = 1;', language: 'dart');

Future<void> _pump(
  WidgetTester tester, {
  ValueChanged<CodeBlock>? onCopyCode,
  Highlighter? highlighter,
}) => tester.pumpWidget(
  WidgetsApp(
    color: const Color(0xFFFFFFFF),
    builder: (context, _) => TagflowScope(
      theme: TagflowTheme.from(),
      highlighter: highlighter,
      child: TagflowView(
        document: TagflowDocument(blocks: [_block]),
        onCopyCode: onCopyCode,
      ),
    ),
  ),
);

/// The style of the code span whose text is [text].
TextStyle? _styleOf(WidgetTester tester, String text) {
  final rich = tester.widget<RichText>(
    find.byWidgetPredicate(
      (widget) =>
          widget is RichText && widget.text.toPlainText() == _block.text,
    ),
  );
  TextStyle? found;
  rich.text.visitChildren((span) {
    if (span is TextSpan && span.text == text) found = span.style;
    return found == null;
  });
  return found;
}

void main() {
  testWidgets('should copy to the clipboard and confirm for two seconds', (
    tester,
  ) async {
    final copied = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') copied.add(call.arguments);
        return null;
      },
    );
    await _pump(tester);
    expect(find.text('dart'), findsOneWidget);

    await tester.tap(find.text('Copy'));
    await tester.pump();
    expect(copied, [
      {'text': 'final x = 1;'},
    ]);
    expect(find.text('Copied'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Copy'), findsOneWidget);
  });

  testWidgets('should expose a copy code button that calls onCopyCode', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final copied = <CodeBlock>[];
    await _pump(tester, onCopyCode: copied.add);

    final button = find.bySemanticsLabel('Copy code');
    expect(
      tester.getSemantics(button),
      isSemantics(label: 'Copy code', isButton: true, hasTapAction: true),
    );
    tester.semantics.tap(find.semantics.byLabel('Copy code'));
    await tester.pump();
    expect(copied, [_block]);
    await tester.pump(const Duration(seconds: 2));
    handle.dispose();
  });

  testWidgets('should color tokens from the theme unless highlighting is off', (
    tester,
  ) async {
    final keyword = TagflowCodeTheme.light.styleOf(TokenKind.keyword)!;
    await _pump(tester);
    expect(_styleOf(tester, 'final')?.color, keyword.color);

    await _pump(tester, highlighter: const PlainHighlighter());
    expect(_styleOf(tester, 'final'), isNull);
  });
}
