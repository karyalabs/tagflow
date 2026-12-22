import 'package:markdown/markdown.dart' as md;
import 'package:meta/meta.dart';

/// The inline content of texts that are parsed again and again, such as the
/// rows of a growing table.
///
/// Reading inline content is most of the work of parsing Markdown, so a
/// stream keeps what it read for its last update.
@internal
final class InlineMemory {
  Map<String, List<md.Node>> _recent = {};
  Map<String, List<md.Node>> _current = {};

  /// Forgets the texts that were not read since the last call.
  void turn() {
    _recent = _current;
    _current = {};
  }

  /// A document that parses like [document] and remembers what it reads.
  md.Document wrap(md.Document document) => _Remembering(document, this);

  List<md.Node> _read(String text, List<md.Node> Function(String) parse) =>
      _current[text] ??= _recent[text] ?? parse(text);
}

final class _Remembering extends md.Document {
  _Remembering(md.Document document, this.memory)
    : super(
        blockSyntaxes: document.blockSyntaxes,
        inlineSyntaxes: document.inlineSyntaxes,
        // The syntaxes above include those of the extension set.
        extensionSet: md.ExtensionSet.none,
        encodeHtml: document.encodeHtml,
      );

  final InlineMemory memory;

  @override
  List<md.Node> parseInline(String text) =>
      // With definitions the same text can read differently.
      linkReferences.isEmpty && footnoteReferences.isEmpty
      ? memory._read(text, super.parseInline)
      : super.parseInline(text);
}
