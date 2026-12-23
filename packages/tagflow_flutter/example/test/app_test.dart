import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tagflow_example/main.dart';
import 'package:tagflow_example/samples.dart';

void main() {
  // The real widths, since the test font is much wider.
  setUpAll(() async {
    for (final (family, file) in [
      ('Inter', 'Inter'),
      ('Literata', 'Literata'),
      ('JetBrains Mono', 'JetBrainsMono'),
    ]) {
      final font = FontLoader(family)
        ..addFont(rootBundle.load('fonts/$file-Regular.ttf'))
        ..addFont(rootBundle.load('fonts/$file-SemiBold.ttf'));
      await font.load();
    }
  });

  Future<void> open(WidgetTester tester, String tab) async {
    await tester.tap(find.text(tab).first);
    await tester.pump();
  }

  testWidgets('should work on every screen', (tester) async {
    await tester.pumpWidget(const TagflowExample());
    await tester.pump();

    final task = find.text('Check this task and the Markdown follows');
    await tester.ensureVisible(task);
    await tester.tap(task);
    await tester.pump();
    // Only the task changed: the Markdown survives the round trip.
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      playgroundMarkdown.replaceFirst('- [ ]', '- [x]'),
    );
    await tester.enterText(find.byType(EditableText), '# Typed');
    await tester.pump();
    expect(find.text('Typed'), findsOneWidget);

    await open(tester, 'Stream');
    // Long enough for the whole fake answer to stream in.
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(find.text('Try it at 20 m/s'), findsOneWidget);
    expect(find.text('Replay'), findsOneWidget);

    await open(tester, 'Build');
    expect(find.text('2 of 4 tasks done'), findsOneWidget);
    await tester.tap(find.text('Add a task'));
    await tester.pump();
    expect(find.text('2 of 5 tasks done'), findsOneWidget);
    await tester.tap(find.text('@ada'));
    await tester.pump();
    expect(find.text('Open user:ada'), findsOneWidget);

    await open(tester, 'HTML');
    expect(find.text('Field notes: building a reading app'), findsOneWidget);

    await open(tester, 'Read');
    // The book is large enough to be decoded in another isolate.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump();
    expect(find.text('I. Down the Rabbit-Hole'), findsOneWidget);

    await open(tester, 'Keys');
    await tester.tap(find.text('Press right, then Enter, to check this task'));
    await tester.pump();
    expect(find.textContaining('- [x] Press right'), findsOneWidget);
  });

  testWidgets('should fit a small phone with large text', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const TagflowExample());

    // An overflow anywhere fails the test.
    for (final look in ['Plain', 'Book', 'Dense']) {
      await open(tester, look);
      for (final tab in ['Write', 'Stream', 'Build', 'HTML', 'Read', 'Keys']) {
        await open(tester, tab);
        await tester.pump(const Duration(seconds: 1));
      }
    }
  });
}
