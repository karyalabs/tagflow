import 'package:flutter/widgets.dart';
import 'package:tagflow/tagflow.dart' show TagflowDocument;
import 'package:tagflow_flutter/src/block_context.dart';
import 'package:tagflow_flutter/src/selection.dart';
import 'package:tagflow_flutter/src/view_scope.dart';

/// How the top-level blocks of a view enter.
enum BlockEntrance {
  /// Blocks render as they are, with no wrapper.
  none,

  /// Blocks render in a [FadeInBlock] that shows them at once, so the
  /// blocks of a later [fadeIn] build keep their state.
  appear,

  /// Blocks render in a [FadeInBlock], and those new to the view fade in.
  fadeIn,
}

/// Builds the body of a document view: the top-level blocks of [document]
/// in a column, entering as [entrance] says, in a selectable region when
/// [selectable] is true.
Widget buildDocument(
  BuildContext context, {
  required TagflowDocument document,
  required ViewScope scope,
  required bool selectable,
  BlockEntrance entrance = BlockEntrance.none,
}) {
  final root = rootContext(context, scope);
  final blocks = document.blocks;
  final content = switch (entrance) {
    BlockEntrance.none => root.renderAll(blocks),
    BlockEntrance.appear || BlockEntrance.fadeIn => stackBlocks(
      blocks,
      (block) => FadeInBlock(
        key: ValueKey(block.id),
        animate: entrance == BlockEntrance.fadeIn,
        child: root.render(block),
      ),
      space: scope.theme.spaceBetween,
    ),
  };
  // Inside an app's own selection area, other views may follow this one.
  final joined = SelectableBlocks(endsLine: !selectable, child: content);
  return selectable
      ? SelectableRegion(
          selectionControls: emptyTextSelectionControls,
          child: joined,
        )
      : joined;
}

/// Fades [child] in when it is first built with [animate], unless the
/// platform asks for reduced motion. Later builds never fade again.
class FadeInBlock extends StatefulWidget {
  /// Creates a wrapper that fades [child] in if [animate] is true.
  const FadeInBlock({required this.animate, required this.child, super.key});

  /// Whether to fade in on the first build.
  final bool animate;

  /// The block.
  final Widget child;

  @override
  State<FadeInBlock> createState() => _FadeInBlockState();
}

class _FadeInBlockState extends State<FadeInBlock>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _opacity;
  var _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (!widget.animate || reduced) return;
    final controller = _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    )..forward();
    _opacity = controller.drive(CurveTween(curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final opacity = _opacity;
    return opacity == null
        ? widget.child
        : FadeTransition(opacity: opacity, child: widget.child);
  }
}
