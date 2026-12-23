import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tagflow/tagflow.dart' show Mark;
import 'package:tagflow_flutter/tagflow_flutter.dart';

void main() {
  late TagflowMarkdownController controller;
  late List<String> changes;

  Future<void> pump(WidgetTester tester, String text, {String? placeholder}) {
    controller = TagflowMarkdownController(text: text);
    addTearDown(controller.dispose);
    changes = [];
    return tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFFFFFFFF),
        builder: (_, _) => FocusScope(
          autofocus: true,
          child: Overlay.wrap(
            child: TagflowMarkdownField(
              controller: controller,
              placeholder: placeholder,
              onChanged: changes.add,
              autofocus: true,
            ),
          ),
        ),
      ),
    );
  }

  void select(int start, [int? end]) => controller.selection = TextSelection(
    baseOffset: start,
    extentOffset: end ?? start,
  );

  Map<String, TextStyle> styles(WidgetTester tester) {
    final found = <String, TextStyle>{};
    final field = tester.state<EditableTextState>(find.byType(EditableText));
    field.renderEditable.text!.visitChildren((span) {
      if (span case TextSpan(:final text?, :final style?)) found[text] = style;
      return true;
    });
    return found;
  }

  testWidgets('should show Markdown as it will read, and all of its source', (
    tester,
  ) async {
    const text = '# Big\n\nsome **bold** [link](https://a.b)\n';
    await pump(tester, text);
    final theme = TagflowTheme.of(tester.element(find.byType(EditableText)));
    final found = styles(tester);

    expect(found['Big']!.fontSize, theme.headingStyle(1).fontSize);
    expect(found['bold']!.fontWeight, FontWeight.bold);
    expect(found['**']!.color, theme.mutedStyle.color);
    expect(found['link']!.color, theme.linkStyle.color);
    expect(
      tester
          .state<EditableTextState>(find.byType(EditableText))
          .renderEditable
          .plainText,
      text,
    );
  });

  testWidgets('should underline what the keyboard is still working on', (
    tester,
  ) async {
    await pump(tester, '');
    await tester.showKeyboard(find.byType(EditableText));
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'a **bold** b',
        selection: TextSelection.collapsed(offset: 6),
        composing: TextRange(start: 2, end: 6),
      ),
    );
    await tester.pump();
    final found = styles(tester);
    expect(found['bo']!.decoration, TextDecoration.underline);
    expect(found['bo']!.fontWeight, FontWeight.bold);
    expect(found['ld']!.decoration, isNot(TextDecoration.underline));
  });

  // What was there, what came from the keyboard, and what becomes of it. The
  // cursor or selection is between |s, a word being written between ‹›.
  for (final (name, before, typed, after) in [
    ('Enter in a list', '- one|', '- one\n|', '- one\n- |'),
    ('Enter in an empty item', '- one\n- |', '- one\n- \n|', '- one\n\n|'),
    ('Enter that corrects a word', '- ‹teh›|', '- the\n|', '- the\n- |'),
    ('Enter in text', 'one|', 'one\n|', 'one\n|'),
    ('Enter in a word', '- ‹te|h›', '- te\n|h', '- te\n- |h'),
    ('a clause of a word', '‹|今日|は›', '明日は|', '明日は|'),
    ('a pasted line', '- a|', '- a b\n|', '- a b\n|'),
    ('a URL over text', 'a |b|', 'a https://c.d|', 'a [b](https://c.d)|'),
    ('a URL in text', 'a |', 'a https://c.d|', 'a https://c.d|'),
    ('a letter over text', 'a |b|', 'a c|', 'a c|'),
  ]) {
    testWidgets('should take $name', (tester) async {
      await pump(tester, '');
      await tester.showKeyboard(find.byType(EditableText));
      controller.value = _value(before);
      tester.testTextInput.updateEditingValue(_value(typed));
      expect(controller.value, _value(after));
      expect(changes.last, _value(after).text);
    });
  }

  testWidgets('should make text bold with a shortcut, and undo it', (
    tester,
  ) async {
    await pump(tester, 'a word');
    select(2, 6);
    // Undo takes changes that follow each other quickly as one.
    await tester.pump(const Duration(seconds: 1));
    await _press(tester, LogicalKeyboardKey.keyB);
    expect(controller.text, 'a **word**');
    expect(controller.selection.textInside(controller.text), 'word');
    expect(changes, ['a **word**']);

    await tester.pump(const Duration(seconds: 1));
    await _press(tester, LogicalKeyboardKey.keyZ);
    expect(controller.text, 'a word');
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('should undo to exactly what was there', (tester) async {
    await pump(tester, '');
    await tester.showKeyboard(find.byType(EditableText));
    // Undone, the line break comes back, and is not an Enter in a list.
    for (final text in ['- a\n|b', '- a|b']) {
      tester.testTextInput.updateEditingValue(_value(text));
      await tester.pump(const Duration(seconds: 1));
    }
    await _press(tester, LogicalKeyboardKey.keyZ);
    expect(controller.value, _value('- a\n|b'));
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('should not undo into the text that was there before', (
    tester,
  ) async {
    await pump(tester, 'one');
    await tester.enterText(find.byType(EditableText), 'one more');
    await pump(tester, 'two');
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byType(EditableText), 'two more');
    await tester.pump(const Duration(seconds: 1));
    for (var i = 0; i < 3; i++) {
      await _press(tester, LogicalKeyboardKey.keyZ);
    }
    expect(controller.text, 'two');
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('should tell a screen reader that it can be written in', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, '', placeholder: 'Write something');
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pump();
    expect(
      tester.getSemantics(find.byType(EditableText)),
      isSemantics(
        label: 'Write something',
        isTextField: true,
        hasTapAction: true,
        hasFocusAction: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('should move items with Tab, and the focus elsewhere', (
    tester,
  ) async {
    await pump(tester, '- a\n- b');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expect(controller.text, '- a\n  - b');

    select(2);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expect(controller.text, '- a\n  - b');
  });

  testWidgets('should edit from a toolbar', (tester) async {
    await pump(tester, 'one');
    select(0, 3);
    controller.edit((it) => it.toggle(Mark.strong));
    await tester.pump();
    expect(controller.value, _value('**|one|**'));
  });

  testWidgets('should show a placeholder while it is empty', (tester) async {
    await pump(tester, '', placeholder: 'Write something');
    expect(find.text('Write something'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'a');
    await tester.pump();
    expect(find.text('Write something'), findsNothing);
  });

  testWidgets('should select a word on a double tap', (tester) async {
    await pump(tester, '# Two words');
    final field = tester.state<EditableTextState>(find.byType(EditableText));
    final at = field.renderEditable.localToGlobal(
      field.renderEditable
          .getLocalRectForCaret(const TextPosition(offset: 8))
          .center,
    );
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(at);
    await tester.pumpAndSettle();
    expect(controller.selection.textInside(controller.text), 'words');
  });
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.meta);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.meta);
  await tester.pump();
}

TextEditingValue _value(String marked) {
  final composing = RegExp('‹(.*)›')
      .firstMatch(marked)?[1]
      ?.replaceAll('|', '');
  final plain = marked.replaceAll(RegExp('[‹›]'), '');
  final parts = plain.split('|');
  final start = parts.first.length;
  final text = parts.join();
  final word = composing == null ? -1 : text.indexOf(composing);
  return TextEditingValue(
    text: text,
    selection: TextSelection(
      baseOffset: start,
      extentOffset: parts.length == 3 ? start + parts[1].length : start,
    ),
    composing: composing == null
        ? TextRange.empty
        : TextRange(start: word, end: word + composing.length),
  );
}
