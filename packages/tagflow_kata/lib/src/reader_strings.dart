import 'package:meta/meta.dart';
import 'package:tagflow/tagflow.dart' show CalloutTone;

/// What a `DocumentReader` calls the things it stops on, as a screen
/// reader says them.
///
/// The defaults are English. Extend this class to translate them, and pass
/// it to the reader.
@immutable
class ReaderStrings {
  /// Creates the English strings.
  const ReaderStrings();

  /// A heading of [level] reading [text].
  String heading(int level, String text) => 'Heading level $level, $text';

  /// List item [position], counted from 1, of [count], reading [text].
  ///
  /// In a numbered list, [number] is the number on screen, which differs from
  /// the position in a list that does not start at 1.
  String listItem(int position, int count, String text, {int? number}) =>
      number == null || number == position
      ? 'Item $position of $count, $text'
      : 'Number $number, item $position of $count, $text';

  /// The checkbox of a task item.
  String task({required bool checked}) =>
      checked ? 'Checkbox, checked' : 'Checkbox, not checked';

  /// A link reading [text].
  String link(String text) => 'Link, $text';

  /// The toggle of a disclosure.
  String disclosure({required bool expanded}) =>
      expanded ? 'Collapse' : 'Expand';

  /// A callout of [tone] without a title of its own.
  String callout(CalloutTone tone) => switch (tone) {
    CalloutTone.note => 'Note',
    CalloutTone.tip => 'Tip',
    CalloutTone.important => 'Important',
    CalloutTone.warning => 'Warning',
    CalloutTone.caution => 'Caution',
  };

  /// A code block of [lines] lines in [language], when it names one.
  String code(int lines, String? language) =>
      ['Code', ?language, '$lines ${lines == 1 ? 'line' : 'lines'}'].join(', ');

  /// The copy button of a code block.
  String get copyCode => 'Copy code';

  /// Display math.
  String math(String tex) => 'Math, ${formula(tex)}';

  /// How to say [tex], both in a sentence and on its own. The default
  /// reads the source; an app with `tagflow_math` returns
  /// `describeMath(parseMath(tex))`.
  String formula(String tex) => tex;

  /// The copy button of display math.
  String get copyMath => 'Copy math';

  /// An image with the alternative text [alt].
  String image(String alt) => 'Image, $alt';

  /// A table of [rows] by [columns].
  String table(int rows, int columns) =>
      'Table, $rows ${rows == 1 ? 'row' : 'rows'}, '
      '$columns ${columns == 1 ? 'column' : 'columns'}';
}
