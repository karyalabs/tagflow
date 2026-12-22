import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tagflow_example/main.dart';

void main() {
  testWidgets('should show every screen', (tester) async {
    await tester.pumpWidget(const TagflowExample());
    expect(find.text('Hello, tagflow'), findsOneWidget);

    await tester.tap(find.text('Stream'));
    await tester.pump();
    // Long enough for the whole fake answer to stream in.
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(find.text('Streaming an answer'), findsOneWidget);
    expect(find.textContaining('Done: revision'), findsOneWidget);

    await tester.tap(find.text('HTML'));
    await tester.pump();
    expect(find.text('Field notes: building a reading app'), findsOneWidget);
    expect(find.textContaining('✗'), findsNothing);

    await tester.tap(find.text('Reader'));
    await tester.pump();
    expect(find.text('Streaming an answer'), findsOneWidget);
    final task = find.text('Ship it in your app');
    await tester.ensureVisible(task);
    await tester.tap(task);
    await tester.pump();
    expect(find.textContaining('- [x] Ship it in your app'), findsOneWidget);

    await tester.tap(find.text('Playground'));
    await tester.pump();
    await tester.enterText(find.byType(EditableText), '# Typed');
    await tester.pump();
    expect(find.text('Typed'), findsOneWidget);
  });
}
