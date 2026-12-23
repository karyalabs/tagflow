import 'dart:collection';

import 'package:meta/meta.dart';
import 'package:tagflow/src/model/blocks.dart';
import 'package:tagflow/src/model/document.dart';
import 'package:tagflow/src/model/span.dart';

/// One heading in a [TagflowDocumentQueries.outline].
@immutable
final class OutlineEntry {
  /// Creates an entry for the heading [id] of [level] reading [text].
  const OutlineEntry({
    required this.id,
    required this.level,
    required this.text,
  });

  /// The id of the heading block, to scroll to or link at.
  final String id;

  /// The heading level, from 1 to 6.
  final int level;

  /// The heading as plain text.
  final String text;

  @override
  bool operator ==(Object other) =>
      other is OutlineEntry &&
      other.id == id &&
      other.level == level &&
      other.text == text;

  @override
  int get hashCode => Object.hash(id, level, text);

  @override
  String toString() => 'OutlineEntry($id, h$level, $text)';
}

/// One task list item in a [TagflowDocumentQueries.tasks].
@immutable
final class TaskEntry {
  /// Creates an entry for the task item [id] reading [text].
  const TaskEntry({
    required this.id,
    required this.text,
    required this.checked,
  });

  /// The id of the [ListItem], to toggle with `DocumentEditor.toggleTask`.
  final String id;

  /// The text of the item's first paragraph, as plain text.
  final String text;

  /// Whether the task is done.
  final bool checked;

  @override
  bool operator ==(Object other) =>
      other is TaskEntry &&
      other.id == id &&
      other.text == text &&
      other.checked == checked;

  @override
  int get hashCode => Object.hash(id, text, checked);

  @override
  String toString() => 'TaskEntry($id, ${checked ? '[x]' : '[ ]'} $text)';
}

/// The task items of a document in reading order, with counts.
final class DocumentTasks extends IterableBase<TaskEntry> {
  DocumentTasks._(List<TaskEntry> tasks) : _tasks = List.unmodifiable(tasks);

  final List<TaskEntry> _tasks;

  @override
  Iterator<TaskEntry> get iterator => _tasks.iterator;

  @override
  int get length => _tasks.length;

  /// How many tasks are checked.
  int get done => _tasks.where((task) => task.checked).length;

  /// How many tasks are not checked yet.
  int get remaining => length - done;
}

/// One link in a [TagflowDocumentQueries.links].
@immutable
final class LinkEntry {
  /// Creates an entry for a link to [url] reading [text] in block [blockId].
  const LinkEntry({
    required this.blockId,
    required this.text,
    required this.url,
  });

  /// The id of the block whose text holds the link, or of the linked image.
  final String blockId;

  /// The link text, joined across spans with different marks, or the
  /// description of a linked image.
  final String text;

  /// The link target.
  final Uri url;

  @override
  bool operator ==(Object other) =>
      other is LinkEntry &&
      other.blockId == blockId &&
      other.text == text &&
      other.url == url;

  @override
  int get hashCode => Object.hash(blockId, text, url);

  @override
  String toString() => 'LinkEntry($blockId, $text -> $url)';
}

/// The inline text a block shows itself, not counting its children.
List<Span> _ownSpans(Block block) => switch (block) {
  ParagraphBlock(:final spans) || HeadingBlock(:final spans) => spans,
  CalloutBlock(:final title) => title,
  DisclosureBlock(:final summary) => summary,
  ListBlock() ||
  ListItem() ||
  QuoteBlock() ||
  CodeBlock() ||
  MathBlock() ||
  ImageBlock() ||
  DividerBlock() ||
  TableBlock() ||
  EmbedBlock() => const [],
};

final _word = RegExp(r'\S+');

/// Stands in for inline math while counting words.
const _mathWord = '\uFFFC';

/// Reads what a document holds: its outline, tasks, links and length.
///
/// Each getter walks the whole document, so keep the result rather than
/// asking again for the same document. For blocks of one type, filter
/// `allBlocks`: `document.allBlocks.whereType<ImageBlock>()`.
extension TagflowDocumentQueries on TagflowDocument {
  /// Every heading in reading order, for a table of contents.
  ///
  /// Indent each entry by its [OutlineEntry.level] to show the structure.
  List<OutlineEntry> get outline => [
    for (final block in allBlocks)
      if (block case HeadingBlock(:final id, :final level, :final spans))
        OutlineEntry(id: id, level: level, text: plainText(spans)),
  ];

  /// Every task list item in reading order, with how many are [done][
  /// DocumentTasks.done].
  DocumentTasks get tasks => DocumentTasks._([
    for (final block in allBlocks)
      if (block case ListItem(:final id, :final checked?, :final children))
        TaskEntry(
          id: id,
          checked: checked,
          text: plainText(
            children
                .map(_ownSpans)
                .firstWhere(
                  (spans) => spans.isNotEmpty,
                  orElse: () => const [],
                ),
          ),
        ),
  ]);

  /// Every link in reading order.
  ///
  /// Neighboring spans with the same target are one link, so a link with a
  /// bold word inside comes out once. A linked image is a link of its own.
  List<LinkEntry> get links {
    final links = <LinkEntry>[];
    for (final block in allBlocks) {
      if (block case ImageBlock(:final id, :final alt, :final link?)) {
        links.add(LinkEntry(blockId: id, text: alt, url: link));
        continue;
      }
      Uri? url;
      final text = StringBuffer();
      void flush() {
        if (url case final target?) {
          links.add(LinkEntry(blockId: block.id, text: '$text', url: target));
        }
        text.clear();
      }

      for (final span in _ownSpans(block)) {
        if (span.link != url) flush();
        url = span.link;
        text.write(span.text);
      }
      flush();
    }
    return links;
  }

  /// How many words the document's text holds: paragraphs, headings,
  /// callout titles and disclosure summaries, wherever they are. Code blocks,
  /// math, image descriptions and embed data do not count.
  int get wordCount => allBlocks.fold(0, (count, block) {
    final text = [
      for (final span in _ownSpans(block))
        if (span.has(Mark.math)) _mathWord else span.text,
    ].join();
    // What touches the math, such as a comma, is not a word either.
    return count +
        _word
            .allMatches(text)
            .where((word) => !word[0]!.contains(_mathWord))
            .length;
  });
}
