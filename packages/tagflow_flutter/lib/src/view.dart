import 'package:flutter/widgets.dart';
import 'package:tagflow/code.dart' show BuiltInHighlighter, Highlighter;
import 'package:tagflow/tagflow.dart'
    show CodeBlock, ImageBlock, ListItem, TagflowDocument;
import 'package:tagflow_flutter/src/block_context.dart';
import 'package:tagflow_flutter/src/body.dart';
import 'package:tagflow_flutter/src/registry.dart';
import 'package:tagflow_flutter/src/sliver.dart';
import 'package:tagflow_flutter/src/theme.dart';

/// Renders a [TagflowDocument] as native Flutter widgets.
///
/// Every block is built by [registry] and keyed by its id, so a block that
/// stays in the document keeps its state, such as whether a disclosure is
/// expanded, when [document] is replaced by an updated one.
///
/// Blocks render in a [Column] in document order, which is also the order
/// screen readers follow. Put the view in a scrollable to scroll it, or
/// use a [TagflowSliver] for long documents, which builds only the blocks
/// in view.
class TagflowView extends StatelessWidget {
  /// Creates a view of [document].
  const TagflowView({
    required this.document,
    this.registry = const TagflowRegistry(),
    this.theme,
    this.onLink,
    this.onTask,
    this.onImage,
    this.imageResolver,
    this.selectable = false,
    this.highlighter = const BuiltInHighlighter(),
    this.onCopyCode,
    super.key,
  });

  /// The document to render.
  final TagflowDocument document;

  /// Decides which widget renders each block.
  final TagflowRegistry registry;

  /// The tokens to render with. Defaults to [TagflowTheme.of].
  final TagflowTheme? theme;

  /// Called with the target of a link the reader activates. Links are not
  /// interactive when this is null.
  final ValueChanged<Uri>? onLink;

  /// Called with a task item whose checkbox the reader taps or activates
  /// with a screen reader. Tasks are read-only when this is null. The view
  /// does not change the document: flip [ListItem.checked] and pass the
  /// new document back.
  final ValueChanged<ListItem>? onTask;

  /// Called with an image the reader taps, for example to open it full
  /// screen. Images with alt text get a screen reader tap action too.
  /// Images are not interactive when this is null.
  final ValueChanged<ImageBlock>? onImage;

  /// Turns image URLs into the providers that load them, for example to
  /// use an app's image cache or to load assets. Images load with a
  /// [NetworkImage] when this is null.
  final TagflowImageResolver? imageResolver;

  /// Whether the reader can select and copy text across blocks.
  ///
  /// Selection uses a [SelectableRegion] with no toolbar of its own, so it
  /// needs no design system: keyboard copy works anywhere, and an app that
  /// wants a toolbar wraps the view in its own selection area instead.
  final bool selectable;

  /// Highlights code blocks, with colors from [TagflowTheme.codeTheme].
  ///
  /// Defaults to the [BuiltInHighlighter] from `package:tagflow/code.dart`;
  /// pass another [Highlighter] to plug in your own, or null to show code
  /// unhighlighted.
  final Highlighter? highlighter;

  /// Called with a code block whose copy button the reader activates.
  ///
  /// When null, the button copies the code to the clipboard. Set it to
  /// copy another way or to also confirm the copy in the app.
  final ValueChanged<CodeBlock>? onCopyCode;

  @override
  Widget build(BuildContext context) => buildDocument(
    context,
    document: document,
    selectable: selectable,
    scope: ViewScope(
      registry: registry,
      theme: theme ?? TagflowTheme.of(context),
      onLink: onLink,
      onTask: onTask,
      onImage: onImage,
      imageResolver: imageResolver,
      highlighter: highlighter,
      onCopyCode: onCopyCode,
    ),
  );
}
