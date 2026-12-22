import 'package:flutter/widgets.dart';

/// Marks one link or control of the views below it, which then shows the
/// outline that keyboard focus gives it.
///
/// A cursor that moves through a document without moving the focus, such as
/// the one of `tagflow_kata`, uses this to show where it is:
///
/// ```dart
/// TagflowHighlight(
///   blockId: 'intro',
///   link: 0, // the first link of that paragraph
///   child: TagflowView(document: document, onLink: launchUrl),
/// )
/// ```
class TagflowHighlight extends InheritedModel<String> {
  /// Marks [link] in the text of the block [blockId], or the block's own
  /// control when [link] is null. Marks nothing when [blockId] is null.
  const TagflowHighlight({
    required this.blockId,
    required super.child,
    this.link,
    super.key,
  });

  /// The block whose link or control is marked.
  final String? blockId;

  /// The position of the marked link among the links of the block's text,
  /// counted from 0. Neighboring spans with the same target are one link.
  ///
  /// Null marks the block's control: the checkbox of a task, the summary of
  /// a disclosure, the copy button of a code block, or an image.
  final int? link;

  /// Which link in the text of [blockId] is marked, if any.
  static int? linkOf(BuildContext context, String blockId) {
    final marked = _of(context, blockId);
    return marked?.blockId == blockId ? marked?.link : null;
  }

  /// Whether the control of [blockId] is marked.
  static bool controlOf(BuildContext context, String blockId) {
    final marked = _of(context, blockId);
    return marked?.blockId == blockId && marked?.link == null;
  }

  static TagflowHighlight? _of(BuildContext context, String blockId) =>
      InheritedModel.inheritFrom<TagflowHighlight>(context, aspect: blockId);

  @override
  bool updateShouldNotify(TagflowHighlight oldWidget) =>
      blockId != oldWidget.blockId || link != oldWidget.link;

  // Only the block that was left and the one that was entered rebuild.
  @override
  bool updateShouldNotifyDependent(
    TagflowHighlight oldWidget,
    Set<String> dependencies,
  ) =>
      dependencies.contains(blockId) ||
      dependencies.contains(oldWidget.blockId);
}
