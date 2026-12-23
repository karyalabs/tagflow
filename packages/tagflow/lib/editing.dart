/// What a Markdown text field needs: how the source looks while it is
/// written, and the edits that its buttons and shortcuts make.
///
/// ```dart
/// import 'package:tagflow/editing.dart';
///
/// const selection = MarkdownSelection('- milk', 6);
/// print(selection.newLine().text); // "- milk\n- "
/// ```
///
/// `tagflow_flutter` has the text field. A separate library, so apps that
/// only show documents do not import it.
library;

export 'src/compose/markdown_runs.dart';
export 'src/compose/markdown_selection.dart';
