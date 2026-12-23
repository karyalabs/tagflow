/// Builds documents that read like their content, without hand-written ids.
///
/// ```dart
/// import 'package:tagflow/build.dart';
///
/// final notes = doc([
///   heading(1, 'Release notes'),
///   paragraph(['Read the ', link('guide', 'https://example.com'), '.']),
///   bullets([task('Ship it', done: true), task('Tell people')]),
/// ]);
/// ```
///
/// A separate library, because short names like `paragraph`, `bold` and
/// `link` would crowd the main import.
library;

export 'src/builder/draft.dart' hide DraftIds, explicitIdOf;
