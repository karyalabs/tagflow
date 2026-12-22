import 'package:flutter/widgets.dart';
import 'package:tagflow/tagflow.dart'
    show CodeBlock, ImageBlock, ListItem, TagflowDocument;
import 'package:tagflow_flutter/src/block_context.dart';
import 'package:tagflow_flutter/src/registry.dart';
import 'package:tagflow_flutter/src/selection.dart';
import 'package:tagflow_flutter/src/theme.dart';
import 'package:tagflow_flutter/src/view.dart';
import 'package:tagflow_flutter/src/view_scope.dart';

/// Renders a [TagflowDocument] as a sliver that builds its top-level
/// blocks lazily, as they scroll into view, so long documents scroll
/// smoothly.
///
/// It renders each block exactly as [TagflowView] does: through the same
/// [registry], keyed by its id and separated by the theme's block
/// spacing. Put it in a [CustomScrollView], next to an app's own slivers:
///
/// ```dart
/// CustomScrollView(
///   slivers: [
///     const SliverToBoxAdapter(child: Header()),
///     SliverPadding(
///       padding: const EdgeInsets.all(16),
///       sliver: TagflowSliver(document: document, onLink: launchUrl),
///     ),
///   ],
/// )
/// ```
///
/// A block that scrolls far out of view is disposed, so state such as an
/// open disclosure lasts only while the block is near the viewport. To make
/// text selectable across blocks, wrap the scroll view in a selection area.
class TagflowSliver extends StatelessWidget {
  /// Creates a sliver of [document].
  const TagflowSliver({
    required this.document,
    this.registry,
    this.theme,
    this.onLink,
    this.onTask,
    this.onImage,
    this.onCopyCode,
    super.key,
  });

  /// The document to render.
  final TagflowDocument document;

  /// See [TagflowView.registry].
  final TagflowRegistry? registry;

  /// See [TagflowView.theme].
  final TagflowTheme? theme;

  /// See [TagflowView.onLink].
  final ValueChanged<Uri>? onLink;

  /// See [TagflowView.onTask].
  final ValueChanged<ListItem>? onTask;

  /// See [TagflowView.onImage].
  final ValueChanged<ImageBlock>? onImage;

  /// See [TagflowView.onCopyCode].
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
    builder: _build,
  );

  Widget _build(BuildContext context, ViewScope scope) {
    final root = rootContext(context, scope);
    final blocks = document.blocks;
    Map<String, int>? positions;
    return SliverList.separated(
      itemCount: blocks.length,
      itemBuilder: (_, index) => SelectableBlocks(
        key: ValueKey(blocks[index].id),
        endsLine: true,
        child: root.render(blocks[index]),
      ),
      separatorBuilder: (_, index) => SizedBox(
        height: scope.theme.spaceBetween(blocks[index], blocks[index + 1]),
      ),
      // Lets a block that moves keep its state, found by its id key.
      findItemIndexCallback: (key) {
        if (key is! ValueKey<String>) return null;
        positions ??= {
          for (final (index, block) in blocks.indexed) block.id: index,
        };
        return positions![key.value];
      },
    );
  }
}
