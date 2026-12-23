import 'package:flutter/widgets.dart';
import 'package:tagflow/code.dart' show Highlighter;
import 'package:tagflow/editing.dart';
import 'package:tagflow_flutter/src/scope.dart';
import 'package:tagflow_flutter/src/text_style.dart';
import 'package:tagflow_flutter/src/theme.dart';

/// Holds Markdown while a person writes it, and shows it as it will read:
/// headings are large, `**bold**` is bold, and the characters that are there
/// for Markdown step back.
///
/// It is meant for a `TagflowMarkdownField`, and works in any other text
/// field that has [StrutStyle.disabled], without which every line gets the
/// height of the first.
///
/// [edit] makes the changes a toolbar has buttons for:
///
/// ```dart
/// onPressed: () => controller.edit((it) => it.toggle(Mark.strong)),
/// ```
class TagflowMarkdownController extends TextEditingController {
  /// Creates a controller, with [text] to start from.
  TagflowMarkdownController({super.text});

  /// The text with what is selected in it. Before the field first had focus,
  /// that is the end of the text.
  MarkdownSelection get markdown => markdownSelectionOf(value);

  /// Changes the text and the selection, for example to make the selected
  /// text bold. A person can undo it like anything they typed.
  ///
  /// Like any change that comes from the app, it does not call the
  /// `onChanged` of the field. Listen to the controller to hear of all.
  void edit(MarkdownSelection Function(MarkdownSelection markdown) change) =>
      value = valueOfMarkdown(change(markdown), like: selection);

  // Kept for as long as they are true: a field asks for its text on every
  // move of the cursor.
  List<MarkdownRun>? _runs;
  String? _source;
  Highlighter? _highlighter;
  TextSpan? _span;
  TagflowTheme? _theme;
  TextStyle? _style;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    required bool withComposing,
    TextStyle? style,
  }) {
    final theme = TagflowTheme.of(context);
    final highlighter = TagflowSettings.of(context).highlighter;
    if (text != _source || highlighter != _highlighter) _runs = null;
    if (_runs == null || theme != _theme || style != _style) _span = null;
    _source = text;
    _highlighter = highlighter;
    _theme = theme;
    _style = style;

    final runs = _runs ??= markdownRuns(text, highlighter: highlighter);
    final span = _span ??= TextSpan(
      style: style,
      children: [
        for (final run in runs)
          TextSpan(
            text: run.text,
            style: _styleOf(run, theme, style ?? theme.paragraphStyle),
          ),
      ],
    );
    if (!withComposing || !value.isComposingRangeValid) return span;
    return _underlined(span, value.composing);
  }

  TextStyle _styleOf(MarkdownRun run, TagflowTheme theme, TextStyle text) {
    final around = switch (run) {
      MarkdownRun(:final heading?) => theme.headingStyle(heading),
      MarkdownRun(:final code?) => theme.codeBlockStyle.merge(
        theme.codeTheme.styles[code],
      ),
      _ => text,
    };
    final style = theme.styleOf(run.marks, around, isLink: run.isLink);
    final background = style.backgroundColor;
    return style.copyWith(
      color: run.isSyntax ? theme.mutedStyle.color : null,
      // Where a person wants all text bold, headings are too.
      fontWeight: text.fontWeight == FontWeight.bold ? FontWeight.bold : null,
      // A field paints what is selected under the text.
      backgroundColor: background?.withValues(alpha: background.a / 2),
    );
  }

  /// [span] with a line under [range], which a keyboard is still working on.
  TextSpan _underlined(TextSpan span, TextRange range) {
    final children = <TextSpan>[];
    var at = 0;
    for (final child in span.children!.cast<TextSpan>()) {
      final text = child.text!;
      final from = (range.start - at).clamp(0, text.length);
      final to = (range.end - at).clamp(0, text.length);
      at += text.length;
      if (from == to) {
        children.add(child);
        continue;
      }
      final underlined = child.style!.copyWith(
        decoration: TextDecoration.underline,
      );
      children.addAll([
        TextSpan(text: text.substring(0, from), style: child.style),
        TextSpan(text: text.substring(from, to), style: underlined),
        TextSpan(text: text.substring(to), style: child.style),
      ]);
    }
    return TextSpan(style: span.style, children: children);
  }
}

/// What is selected in [value], as Markdown.
MarkdownSelection markdownSelectionOf(TextEditingValue value) {
  final TextEditingValue(:text, :selection) = value;
  return selection.isValid
      ? MarkdownSelection(text, selection.start, selection.end)
      : MarkdownSelection(text, text.length);
}

/// [markdown] as the value of a text field, selected in the direction that the
/// person selected in.
TextEditingValue valueOfMarkdown(
  MarkdownSelection markdown, {
  TextSelection? like,
}) {
  final MarkdownSelection(:text, :start, :end) = markdown;
  final isBackwards = like != null && like.extentOffset < like.baseOffset;
  return TextEditingValue(
    text: text,
    selection: TextSelection(
      baseOffset: isBackwards ? end : start,
      extentOffset: isBackwards ? start : end,
    ),
  );
}
