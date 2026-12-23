import 'package:flutter/widgets.dart';

/// Makes [child] a control for a pointer and the keyboard, with an outline
/// while the keyboard is on it. The caller adds the semantics.
class Control extends StatefulWidget {
  /// Creates a control that calls [onTap].
  const Control({
    required this.onTap,
    required this.color,
    required this.child,
    this.highlighted = false,
    super.key,
  });

  /// Called on a tap, and on Enter or Space while focused.
  final VoidCallback onTap;

  /// The color of the outline.
  final Color color;

  /// Whether to show the outline without the focus.
  final bool highlighted;

  /// What the control looks like.
  final Widget child;

  @override
  State<Control> createState() => _ControlState();
}

class _ControlState extends State<Control> {
  var _focused = false;

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
    mouseCursor: SystemMouseCursors.click,
    actions: {
      ActivateIntent: CallbackAction<ActivateIntent>(
        onInvoke: (_) => widget.onTap(),
      ),
    },
    onShowFocusHighlight: (value) => setState(() => _focused = value),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      excludeFromSemantics: true,
      child: FocusOutline(
        visible: _focused || widget.highlighted,
        color: widget.color,
        child: widget.child,
      ),
    ),
  );
}

/// Draws an outline just outside [child] while [visible].
class FocusOutline extends StatelessWidget {
  /// Creates an outline of [color].
  const FocusOutline({
    required this.visible,
    required this.color,
    required this.child,
    super.key,
  });

  /// Whether the outline shows.
  final bool visible;

  /// The color of the outline.
  final Color color;

  /// What it goes around.
  final Widget child;

  // The box is always there, so the child keeps its state.
  @override
  Widget build(BuildContext context) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: visible
        ? BoxDecoration(
            border: Border.all(
              color: color,
              width: 2,
              strokeAlign: BorderSide.strokeAlignOutside,
            ),
            borderRadius: const BorderRadius.all(Radius.circular(4)),
          )
        : const BoxDecoration(),
    child: child,
  );
}
