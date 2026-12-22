import 'package:kiso/kiso.dart';
import 'package:meta/meta.dart';
import 'package:tagflow/src/adapters/markdown.dart';
import 'package:tagflow/src/adapters/markdown_rewriter.dart';
import 'package:tagflow/src/adapters/markdown_source.dart';
import 'package:tagflow/src/edit/editor.dart';
import 'package:tagflow/src/model/document.dart';
import 'package:tagflow/src/patch/patch.dart';

/// A Markdown text together with its [document], for editing a file that
/// belongs to someone else.
///
/// An edit changes only the source of what it touches. Every other byte
/// stays as it was: bullets, wrapping, blank lines, line breaks, front
/// matter, comments, reference links and whatever else the document leaves
/// out.
///
/// ```dart
/// final file = MarkdownFile.parse(await disk.readAsString());
/// final next = file.update((edit) => edit.toggleTask(item.id));
/// await disk.writeAsString(next.text); // one character is different
/// ```
///
/// Like a [TagflowDocument], a file is an immutable value: [update] and
/// [apply] return a new one.
///
/// ## What an edit rewrites
///
/// - Checking or unchecking a task changes the one character in its box.
/// - Any other change rewrites the lines of the smallest block that changed,
///   also inside lists, quotes, callouts and disclosures, the way
///   `MarkdownWriter` writes them. A code block keeps its fences.
/// - A new block goes after the one before it, with a blank line around it
///   where one is needed. In a list it takes the marker and the spacing of
///   the other items. Later items of a numbered list keep their numbers,
///   which Markdown ignores after the first.
/// - A removed block takes the blank lines on one side with it.
/// - A moved block keeps its source.
///
/// Two lists that an edit puts next to each other would read as one, so the
/// items of one of them get another marker. Every edit but a checked task is
/// checked by reading the new text, which takes about as long as parsing it.
/// Where something else would read differently, such as what follows a code
/// block that was never closed, more is rewritten: the whole top-level
/// block, then the ones next to it, and as a last resort the whole text
/// after the front matter.
///
/// What is rewritten keeps only what the document knows about it. A comment,
/// a link title, a reference link, the lines a paragraph was wrapped into or
/// an image that the policy rejected is lost in the block that was edited,
/// and only there. Text past the `maxBlocks` of the policy is not in the
/// document, and stays.
///
/// ## Ids
///
/// [document] keeps every id across edits, exactly as
/// [TagflowDocument.apply] does, so an app can go on using the ids it holds
/// and undo or send the same patches. The ids in a file that was just parsed
/// come from the position of each block (see [MarkdownAdapter]), so parsing
/// [text] again gives the same ids only as long as no block was added,
/// removed or moved. Keep the [MarkdownFile] while the file is open, and do
/// not store ids next to it.
///
/// ## What reads differently
///
/// Parsing [text] gives the blocks of [document] with other ids and what
/// `MarkdownWriter` documents, such as spaces around a paragraph. Footnotes
/// are an exception, as Markdown decides their place and number: they always
/// read last and in the order of their references, and one without a
/// reference left does not read at all, though its text stays.
@immutable
final class MarkdownFile {
  const MarkdownFile._({
    required this.adapter,
    required this.document,
    required this.frontMatter,
    required this._head,
    required this._body,
  });

  /// Reads [text] with [adapter].
  ///
  /// [text] can be anything. YAML front matter and a byte order mark at the
  /// very start are not part of the document; see [frontMatter].
  factory MarkdownFile.parse(
    String text, {
    MarkdownAdapter adapter = const MarkdownAdapter(),
  }) {
    final (:end, :yaml) = readFrontMatter(text);
    final (:body, :blocks) = MarkdownBody.parse(adapter, text.substring(end));
    return MarkdownFile._(
      adapter: adapter,
      document: TagflowDocument(blocks: blocks),
      frontMatter: yaml,
      head: text.substring(0, end),
      body: body,
    );
  }

  /// The adapter that reads the text.
  final MarkdownAdapter adapter;

  /// The content of the file, without its front matter.
  final TagflowDocument document;

  /// The lines between the `---` that starts the text and the next `---` or
  /// `...`, or null when there are none.
  ///
  /// It is not parsed: pass it to a YAML parser. The first line must not be
  /// blank, so a text that starts with a divider has no front matter.
  final String? frontMatter;

  final String _head;
  final MarkdownBody _body;

  /// The Markdown text.
  String get text => '$_head${_body.text}';

  /// This file with the [changes] made to its [document]; see
  /// `document.edit`.
  ///
  /// ```dart
  /// final next = file.update(
  ///   (edit) => edit
  ///     ..setText('b0', 'A better title')
  ///     ..append(task('Celebrate'), to: 'b2'),
  /// );
  /// ```
  ///
  /// Throws an [ArgumentError] for an edit the document rejects, such as one
  /// that names a missing block.
  MarkdownFile update(void Function(DocumentEditor edit) changes) =>
      apply(document.edit(changes)).value!;

  /// Applies [patch], all or nothing, with the result that
  /// [TagflowDocument.apply] has for it.
  Result<MarkdownFile> apply(DocumentPatch patch) {
    final result = document.apply(patch);
    return switch (result.code) {
      ResultCode.changed => Result.changed(_with(result.value!, patch.ops)),
      ResultCode.unchanged => Result.unchanged(this),
      final code => Result.rejected(code, result.message),
    };
  }

  MarkdownFile _with(TagflowDocument next, List<BlockOp> ops) => MarkdownFile._(
    adapter: adapter,
    document: next,
    frontMatter: frontMatter,
    head: _head,
    body:
        _body.withTasks(document, next, ops) ??
        MarkdownRewriter(
          adapter: adapter,
          head: _head,
          body: _body,
          before: document,
          after: next,
        ).rewrite(),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MarkdownFile && other.document == document && other.text == text;

  @override
  int get hashCode => Object.hash(document, text);
}
