import 'package:meta/meta.dart';
import 'package:tagflow/src/code/markdown_line.dart';

part 'languages.dart';
part 'scanners.dart';

/// What a piece of highlighted code is, which decides how it is styled.
enum TokenKind {
  /// Text with no special meaning, including whitespace.
  plain,

  /// A reserved word, such as `if`, `class` or `return`.
  keyword,

  /// The name of a type, such as `String` or `int`.
  type,

  /// The name of a function or method being called or declared.
  function,

  /// A variable, such as `$HOME` in a shell script or a CSS custom
  /// property.
  variable,

  /// A built-in constant, such as `true`, `null` or an all-caps name, and
  /// CSS keyword values. In Markdown, inline code and the box of a task.
  constant,

  /// A string or character literal, and the text of a link in Markdown.
  string,

  /// A number literal, and colors in CSS.
  number,

  /// A comment.
  comment,

  /// An operator, such as `=`, `+` or `=>`. In Markdown, the marker of a list
  /// item or quote and the delimiters of emphasis.
  operator,

  /// Brackets, separators and other punctuation.
  punctuation,

  /// A markup tag name, or a CSS element selector.
  tag,

  /// A markup attribute, an object key in JSON and YAML, a CSS property, or
  /// the target of a link in Markdown.
  attribute,

  /// An annotation, decorator, preprocessor line or other metadata, and the
  /// file and hunk headers of a diff.
  meta,

  /// A heading or bold text, in Markdown.
  heading,

  /// A line a diff adds.
  inserted,

  /// A line a diff removes.
  deleted,
}

/// A piece of highlighted code: its [text] and what [kind] of text it is.
@immutable
final class CodeToken {
  /// Creates a token of [text] of [kind].
  const CodeToken(this.text, this.kind);

  /// The text, exactly as it appears in the code.
  final String text;

  /// What the text is.
  final TokenKind kind;

  @override
  bool operator ==(Object other) =>
      other is CodeToken && other.text == text && other.kind == kind;

  @override
  int get hashCode => Object.hash(text, kind);

  @override
  String toString() => 'CodeToken(${kind.name}, "$text")';
}

/// Splits code into [CodeToken]s for styling.
///
/// Implement it to plug in another highlighter, such as one backed by a
/// full grammar engine. The tokens of [highlight] must join back to the
/// code exactly, so a renderer can show them in place of the code.
// A named interface, rather than a function type, documents the contract
// and lets apps pass highlighters that carry their own configuration.
// ignore: one_member_abstracts
abstract interface class Highlighter {
  /// The tokens of [code], written in [language], such as `dart`.
  ///
  /// Returns code it cannot highlight as one [TokenKind.plain] token, and
  /// an empty list for empty code. It must not throw.
  List<CodeToken> highlight(String code, {String? language});
}

/// A highlighter that leaves all code plain, to turn highlighting off.
final class PlainHighlighter implements Highlighter {
  /// Creates the highlighter.
  const PlainHighlighter();

  @override
  List<CodeToken> highlight(String code, {String? language}) => [
    if (code.isNotEmpty) CodeToken(code, TokenKind.plain),
  ];
}

/// A fast highlighter for the languages people paste most, built in so
/// code blocks are highlighted with no setup.
///
/// It reads Dart, JavaScript and TypeScript, Python, JSON, YAML, shell,
/// Swift, Kotlin, Java, C and C++, C#, Go, Rust, HTML and XML, CSS, SQL,
/// Markdown (with highlighted fenced code) and diffs. [languages] lists
/// the names and aliases it accepts; they match case-insensitively, and
/// `language-x` classes and info strings such as `dart title="main.dart"`
/// are read too.
///
/// It is a single-pass scanner rather than a full parser: every input is
/// highlighted in linear time and nothing throws, at the cost of the rare
/// misread, such as a JavaScript regular expression literal.
final class BuiltInHighlighter implements Highlighter {
  /// Creates the built-in highlighter.
  const BuiltInHighlighter();

  /// Every language name and alias this highlighter accepts, in lower case.
  static Set<String> get languages => _byAlias.keys.toSet();

  /// Whether [language] is one this highlighter reads.
  bool supports(String? language) => _resolve(language) != null;

  @override
  List<CodeToken> highlight(String code, {String? language}) {
    if (code.isEmpty) return const [];
    final grammar = _resolve(language);
    if (grammar == null) return [CodeToken(code, TokenKind.plain)];
    final sink = _Sink(code);
    _scan(grammar, sink, 0, code.length);
    return sink.finish();
  }
}

/// The grammar for a language name, alias, `language-x` class or info
/// string, or null when there is none.
_Grammar? _resolve(String? language) {
  if (language == null) return null;
  var name = language.trim().toLowerCase();
  if (name.isEmpty) return null;
  final end = name.indexOf(RegExp(r'[\s,{}]'), 1);
  if (end > 0) name = name.substring(0, end);
  name = name.replaceFirst(RegExp('^[{.]+'), '');
  for (final prefix in const ['language-', 'lang-']) {
    if (name.startsWith(prefix)) name = name.substring(prefix.length);
  }
  return _byAlias[name];
}

/// Collects tokens by their range in the source, merging neighbours of the
/// same kind so the output stays small.
final class _Sink {
  _Sink(this.source);

  final String source;
  final _tokens = <CodeToken>[];
  var _start = 0;
  var _end = 0;
  TokenKind? _kind;

  void add(int start, int end, TokenKind kind) {
    if (end <= start) return;
    assert(start == _end, 'tokens must cover the source in order');
    if (kind == _kind) {
      _end = end;
      return;
    }
    _flush();
    _start = start;
    _end = end;
    _kind = kind;
  }

  void _flush() {
    final kind = _kind;
    if (kind != null) {
      _tokens.add(CodeToken(source.substring(_start, _end), kind));
    }
  }

  List<CodeToken> finish() {
    _flush();
    _kind = null;
    return _tokens;
  }
}
