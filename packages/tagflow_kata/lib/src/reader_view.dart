import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:kata/kata.dart';
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';
import 'package:tagflow_kata/src/reader.dart';

/// Shows a [DocumentReader]'s document and drives its cursor from the
/// keyboard.
///
/// While focused, the up and down arrows move between blocks, left and
/// right between a block's text and its targets, and Enter or Space
/// activates the target. The active block and the target in it get an outline
/// and scroll into view, and each move is announced to screen readers. While
/// something inside the document has the focus itself, such as a text field
/// in an embed, the keys go there. Disclosures follow
/// the reader in both directions, so a tap on a summary also opens it for
/// the cursor.
///
/// Everything the reader cannot do itself goes to [onAction]: opening a
/// link, copying code and changing the document, from the keyboard, a tap
/// or a screen reader alike. A tap on a task item, or a screen reader's
/// activate on its checkbox, sends the same [ChangeDocument] as Enter. Apply a
/// [ChangeDocument] patch, then pass the new document to
/// [DocumentReader.update]; the view rebuilds from the reader.
class TagflowReaderView extends StatefulWidget {
  /// Creates a view of [reader].
  const TagflowReaderView({
    required this.reader,
    this.onAction,
    this.onImage,
    this.registry,
    this.theme,
    this.focusNode,
    this.autofocus = false,
    super.key,
  });

  /// The reader to show and drive. The caller owns and disposes it.
  final DocumentReader reader;

  /// Called with each action the host should carry out.
  final ValueChanged<TagflowAction>? onAction;

  /// Called with an image the reader taps, as [TagflowView.onImage].
  final ValueChanged<ImageBlock>? onImage;

  /// The registry to render with, ahead of the one of the `TagflowScope`
  /// above. Disclosures are rendered by the view so they stay in step with
  /// the reader.
  final TagflowRegistry? registry;

  /// The theme, or null for the ambient one, as [TagflowView.theme].
  final TagflowTheme? theme;

  /// The focus node for keyboard input, or null for an internal one.
  final FocusNode? focusNode;

  /// Whether to take focus when first built.
  final bool autofocus;

  @override
  State<TagflowReaderView> createState() => _TagflowReaderViewState();
}

class _TagflowReaderViewState extends State<TagflowReaderView> {
  StreamSubscription<Object?>? _transitions;
  final _active = ValueNotifier<String?>(null);
  final _target = ValueNotifier<(String, int?)?>(null);
  late final _expanded = ValueNotifier(_reader.expanded);
  FocusNode? _ownNode;

  FocusNode get _node => widget.focusNode ?? (_ownNode ??= FocusNode());

  DocumentReader get _reader => widget.reader;

  @override
  void initState() {
    super.initState();
    _node.addListener(_sync);
    _listen();
  }

  @override
  void didUpdateWidget(TagflowReaderView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownNode)?.removeListener(_sync);
      _node.addListener(_sync);
    }
    if (oldWidget.reader != widget.reader) {
      unawaited(_transitions?.cancel());
      _listen();
      _sync();
    }
  }

  @override
  void dispose() {
    unawaited(_transitions?.cancel());
    _node.removeListener(_sync);
    _ownNode?.dispose();
    _active.dispose();
    _target.dispose();
    _expanded.dispose();
    super.dispose();
  }

  void _listen() {
    _transitions = _reader.cursor.transitions.listen((transition) {
      if (transition.before == transition.after) return;
      // A transition without an intent is new content: another document, or
      // a disclosure that opened or closed.
      if (transition.intent == null) setState(() {});
      _sync();
      if (transition.origin == Origin.keyboard) _announce();
    });
  }

  // A link or button inside the document that has the focus shows it, and
  // the cursor comes back with the keys.
  void _sync() {
    final unit = _node.hasPrimaryFocus ? _reader.activeUnit : null;
    _active.value = unit?.id;
    _target.value = switch (unit == null ? null : _reader.activeTarget) {
      LinkTarget(:final blockId, :final position) => (blockId, position),
      TaskTarget() || DisclosureTarget() || CopyTarget() => (unit!.id, null),
      ReadTarget() || null => null,
    };
    if (!setEquals(_expanded.value, _reader.expanded)) {
      _expanded.value = _reader.expanded;
    }
  }

  void _announce() {
    final label = _reader.activeTarget?.label;
    if (label == null) return;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        label,
        Directionality.of(context),
      ),
    );
  }

  void _act(TagflowAction? action) {
    final onAction = widget.onAction;
    if (action == null) return;
    if (onAction != null) return onAction(action);
    // Copying needs no host, as on the button of a code block.
    if (action case CopyText(:final text)) {
      unawaited(Clipboard.setData(ClipboardData(text: text)));
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    // A button or field inside the document has its own use for these keys,
    // and a chord such as Alt and Left belongs to the app or the browser.
    final keys = HardwareKeyboard.instance;
    if (!node.hasPrimaryFocus ||
        keys.isAltPressed ||
        keys.isControlPressed ||
        keys.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final intent = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => const MoveGroup(by: 1),
      LogicalKeyboardKey.arrowUp => const MoveGroup(by: -1),
      LogicalKeyboardKey.arrowRight => const MoveActive(by: 1),
      LogicalKeyboardKey.arrowLeft => const MoveActive(by: -1),
      _ => null,
    };
    if (intent != null) {
      _reader.cursor.apply(intent, origin: Origin.keyboard);
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.space)) {
      _act(_reader.activate());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // Every callback below is a method rather than a closure made in build, so
  // the view's settings stay equal and moving the cursor rebuilds only the
  // blocks it leaves and enters.

  void _openLink(Uri url) => _act(OpenLink(url));

  void _toggleTask(ListItem item) => _act(_reader.toggleTask(item.id));

  void _copyCode(CodeBlock code) => _act(CopyText(code.text));

  Widget _disclosure(TagflowBlockContext context, DisclosureBlock block) {
    final summary = context.text(block.summary);
    return ValueListenableBuilder(
      valueListenable: _expanded,
      builder: (buildContext, expanded, child) => TagflowDisclosure(
        summary: summary,
        semanticLabel: block.summary.any((span) => span.link != null)
            ? plainText(block.summary)
            : null,
        expanded: expanded.contains(block.id),
        theme: context.theme,
        highlighted: TagflowHighlight.controlOf(buildContext, block.id),
        onExpandedChanged: (open) {
          _reader.setExpanded(block.id, expanded: open);
          _act(ToggleDisclosure(blockId: block.id, expanded: open));
        },
        child: child!,
      ),
      child: context.renderAll(block.children),
    );
  }

  Widget _stop(TagflowBlockContext context, Block block, Widget child) => _Stop(
    id: block.id,
    active: _active,
    color: context.theme.focusColor,
    child: child,
  );

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _node,
    autofocus: widget.autofocus,
    onKeyEvent: _onKey,
    child: ValueListenableBuilder(
      valueListenable: _target,
      builder: (_, target, child) => TagflowHighlight(
        blockId: target?.$1,
        link: target?.$2,
        child: child!,
      ),
      child: TagflowView(
        document: _reader.document,
        registry: (widget.registry ?? const TagflowRegistry())
            .override<DisclosureBlock>(_disclosure)
            .decorate(_stop),
        theme: widget.theme,
        onLink: _openLink,
        onTask: _toggleTask,
        onImage: widget.onImage,
        // Without a host to act, the button copies to the clipboard itself.
        onCopyCode: widget.onAction == null ? null : _copyCode,
      ),
    ),
  );
}

/// Outlines the block [id] while it is [active] and scrolls it into view.
class _Stop extends StatefulWidget {
  const _Stop({
    required this.id,
    required this.active,
    required this.color,
    required this.child,
  });

  final String id;
  final ValueListenable<String?> active;
  final Color color;
  final Widget child;

  @override
  State<_Stop> createState() => _StopState();
}

class _StopState extends State<_Stop> {
  late var _active = widget.active.value == widget.id;

  @override
  void initState() {
    super.initState();
    widget.active.addListener(_update);
  }

  @override
  void didUpdateWidget(_Stop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active == widget.active) return;
    oldWidget.active.removeListener(_update);
    widget.active.addListener(_update);
    _active = widget.active.value == widget.id;
  }

  @override
  void dispose() {
    widget.active.removeListener(_update);
    super.dispose();
  }

  void _update() {
    final active = widget.active.value == widget.id;
    if (active == _active) return;
    setState(() => _active = active);
    if (!active) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Scrolls only when the block or its outline is out of view, so the
      // page stays put while the reader moves within it.
      final box = context.findRenderObject()! as RenderBox;
      box.showOnScreen(rect: (Offset.zero & box.size).inflate(12));
    });
  }

  // The box is always there, so a block keeps its state when the cursor
  // enters or leaves it.
  @override
  Widget build(BuildContext context) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: _active
        ? BoxDecoration(
            // Drawn two pixels outside the block, clear of its text.
            border: Border.all(color: widget.color, width: 2, strokeAlign: 3),
            borderRadius: const BorderRadius.all(Radius.circular(4)),
          )
        : const BoxDecoration(),
    child: widget.child,
  );
}
