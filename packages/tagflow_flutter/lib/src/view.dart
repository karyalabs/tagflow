import 'package:flutter/widgets.dart';
import 'package:tagflow/tagflow.dart'
    show CodeBlock, ImageBlock, ListItem, TagflowDocument;
import 'package:tagflow_flutter/src/body.dart';
import 'package:tagflow_flutter/src/registry.dart';
import 'package:tagflow_flutter/src/sliver.dart';
import 'package:tagflow_flutter/src/theme.dart';
import 'package:tagflow_flutter/src/view_scope.dart';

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
    this.registry,
    this.theme,
    this.onLink,
    this.onTask,
    this.onImage,
    this.selectable = false,
    this.onCopyCode,
    super.key,
  });

  /// The document to render.
  final TagflowDocument document;

  /// Decides which widget renders each block, ahead of the registry of the
  /// `TagflowScope` above.
  final TagflowRegistry? registry;

  /// The tokens to render with. Defaults to [TagflowTheme.of], which
  /// reads the `TagflowScope` above.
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
  /// screen. An image with a link goes to [onLink] instead, when that is
  /// set. Images are not interactive when this is null.
  final ValueChanged<ImageBlock>? onImage;

  /// Whether the reader can select and copy text across blocks.
  ///
  /// Selection uses a [SelectableRegion] with no toolbar of its own, so it
  /// needs no design system: keyboard copy works anywhere, and an app that
  /// wants a toolbar wraps the view in its own selection area instead.
  final bool selectable;

  /// Called with a code block whose copy button the reader activates.
  ///
  /// When null, the button copies the code to the clipboard. Set it to
  /// copy another way or to also confirm the copy in the app.
  final ValueChanged<CodeBlock>? onCopyCode;

  @override
  Widget build(BuildContext context) => ViewScopeBuilder(
    registry: registry,
    theme: theme,
    callbacks: ViewCallbacks(
      onLink: onLink,
      onTask: onTask,
      onImage: onImage,
      onCopyCode: onCopyCode,
    ),
    builder: (context, scope) => buildDocument(
      context,
      document: document,
      scope: scope,
      selectable: selectable,
    ),
  );
}
