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
/// }
/// ```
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
  String listItem(int position, int count) => 'Item $position of $count';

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
