import 'package:flutter/foundation.dart';
import 'package:tagflow/tagflow.dart' show CalloutTone;

/// The words tagflow itself puts on screen or tells a screen reader.
///
/// The defaults are English. To translate them, extend this class, for
/// example over an app's generated localizations, and give it to a
/// `TagflowScope`:
///
/// ```dart
/// class AppTagflowStrings extends TagflowStrings {
///   const AppTagflowStrings(this.l10n);
///
///   final AppLocalizations l10n;
///
///   @override
///   String get copy => l10n.copy;
///
///   @override
///   bool operator ==(Object other) =>
///       other is AppTagflowStrings && other.l10n == l10n;
///
///   @override
///   int get hashCode => l10n.hashCode;
/// }
/// ```
///
/// Two equal objects say the same words, so documents are not rendered again
/// for a new one. Without the `==` above, they are.
@immutable
class TagflowStrings {
  /// Creates the English strings.
  const TagflowStrings();

  /// The label of a code block's copy button.
  String get copy => 'Copy';

  /// What the copy button reads, and a screen reader says, after a copy.
  String get copied => 'Copied';

  /// The copy button's screen reader label.
  String get copyCode => 'Copy code';

  /// The label of content that was replaced by a placeholder.
  String get unsupported => 'Unsupported content';

  /// The screen reader label of a list item's marker: item [position],
  /// counted from 1, of [count].
  ///
  /// In a numbered list, [number] is the number on screen, which differs from
  /// the position in a list that does not start at 1.
  String listItem(int position, int count, {int? number}) =>
      number == null || number == position
      ? 'Item $position of $count'
      : 'Number $number, item $position of $count';

  /// The screen reader label of display math that shows as [tex] source,
  /// because no math renderer is registered.
  String math(String tex) => 'Math, $tex';

  /// The title of a callout of [tone] that has none of its own.
  String callout(CalloutTone tone) => switch (tone) {
    CalloutTone.note => 'Note',
    CalloutTone.tip => 'Tip',
    CalloutTone.important => 'Important',
    CalloutTone.warning => 'Warning',
    CalloutTone.caution => 'Caution',
  };
}
