/// Syntax highlighting for code blocks, in pure Dart.
///
/// ```dart
/// import 'package:tagflow/code.dart';
///
/// const highlighter = BuiltInHighlighter();
/// for (final token in highlighter.highlight(code, language: 'dart')) {
///   print('${token.kind.name}: ${token.text}');
/// }
/// ```
///
/// A separate library, so apps that never highlight code do not import it.
library;

export 'src/code/highlighter.dart';
