import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:tagflow/tagflow.dart' show Span;
import 'package:tagflow_flutter/src/control.dart';
import 'package:tagflow_flutter/src/highlight.dart';

/// Groups neighboring [spans] with the same link, so that a link with a bold
/// word in it is one link. The link is null for text without one.
Iterable<(Uri? link, List<Span> spans)> linkRuns(List<Span> spans) sync* {
  var run = <Span>[];
  for (final span in spans) {
    if (run.isNotEmpty && run.last.link != span.link) {
      yield (run.last.link, run);
      run = [];
    }
    run.add(span);
  }
  if (run.isNotEmpty) yield (run.last.link, run);
}

/// Makes [inline], text or a widget of any registry builder, act as a link.
///
/// A builder's own recognizers stay as they are. [outline] is the color of
/// the focus outline, which shows while [isOutlined].
InlineSpan linked(
  InlineSpan inline, {
  required VoidCallback onTap,
  required GestureRecognizer Function() recognizer,
  required Color outline,
  required bool isOutlined,
}) => switch (inline) {
  TextSpan(recognizer: null) => TextSpan(
    text: inline.text,
    style: isOutlined
        ? (inline.style ?? const TextStyle()).copyWith(
            background: Paint()
              ..color = outline
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          )
        : inline.style,
    recognizer: inline.text == null ? null : recognizer(),
    mouseCursor: SystemMouseCursors.click,
    onEnter: inline.onEnter,
    onExit: inline.onExit,
    semanticsLabel: inline.semanticsLabel,
    locale: inline.locale,
    spellOut: inline.spellOut,
    children: [
      for (final child in inline.children ?? const <InlineSpan>[])
        linked(
          child,
          onTap: onTap,
          recognizer: recognizer,
          outline: outline,
          isOutlined: isOutlined,
        ),
    ],
  ),
  WidgetSpan(:final child) => WidgetSpan(
    alignment: inline.alignment,
    baseline: inline.baseline,
    style: inline.style,
    child: Semantics(
      container: true,
      link: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        excludeFromSemantics: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          // For what is selectable in there, which has a cursor of its own.
          child: DefaultSelectionStyle.merge(
            mouseCursor: SystemMouseCursors.click,
            child: FocusOutline(
              visible: isOutlined,
              color: outline,
              child: child,
            ),
          ),
        ),
      ),
    ),
  ),
  _ => inline,
};

/// Marks the link at [position] among the links of a text, so that its place
/// on the page can be found.
class LinkSpan extends TextSpan {
  /// Creates a link made of [children].
  const LinkSpan(this.position, {required super.children});

  /// The position of the link in reading order, counted from 0.
  final int position;

  @override
  bool operator ==(Object other) =>
      super == other && other is LinkSpan && other.position == position;

  @override
  int get hashCode => Object.hash(super.hashCode, position);
}

/// The tap recognizers of the links in one text, kept between builds so
/// that a tap that is under way when the text changes still ends on the
/// link it began on.
class LinkRecognizers {
  var _used = <(Uri, TapGestureRecognizer)>[];
  var _spare = <(Uri, TapGestureRecognizer)>[];

  /// Runs [build], and disposes the recognizers it no longer asks for.
  T collect<T>(T Function() build) {
    _spare = _used;
    _used = [];
    final result = build();
    for (final (_, recognizer) in _spare) {
      recognizer.dispose();
    }
    _spare = [];
    return result;
  }

  /// A recognizer that calls [onTap] for a tap on [link].
  TapGestureRecognizer of(Uri link, {required VoidCallback onTap}) {
    final index = _spare.indexWhere((entry) => entry.$1 == link);
    final entry = index < 0
        ? (link, TapGestureRecognizer())
        : _spare.removeAt(index);
    _used.add(entry);
    return entry.$2..onTap = onTap;
  }

  /// Disposes every recognizer.
  void dispose() {
    for (final (_, recognizer) in _used) {
      recognizer.dispose();
    }
    _used = [];
  }
}

/// Text with links in it, each of which takes the keyboard focus in turn.
class LinkedText extends StatefulWidget {
  /// Creates the text that [builder] makes.
  const LinkedText({
    required this.blockId,
    required this.links,
    required this.onLink,
    required this.builder,
    super.key,
  });

  /// The block this is the text of, for [TagflowHighlight].
  final String blockId;

  /// The links of the text, in reading order.
  final List<Uri> links;

  /// Called with a link that the keyboard activates.
  final ValueChanged<Uri> onLink;

  /// Builds the text, with an outline around the link at the given position.
  final Widget Function(LinkRecognizers recognizers, int? outlined) builder;

  @override
  State<LinkedText> createState() => _LinkedTextState();
}

class _LinkedTextState extends State<LinkedText> {
  final _recognizers = LinkRecognizers();
  late var _links = _keysOf(widget.links);
  (Uri, int)? _focused;

  // A link is known by where it goes and how many before it go there too, so
  // it keeps the focus while the text around it changes.
  static List<(Uri, int)> _keysOf(List<Uri> links) {
    final counts = <Uri, int>{};
    return [
      for (final link in links)
        (link, counts.update(link, (count) => count + 1, ifAbsent: () => 0)),
    ];
  }

  @override
  void didUpdateWidget(LinkedText oldWidget) {
    super.didUpdateWidget(oldWidget);
    _links = _keysOf(widget.links);
    if (!_links.contains(_focused)) _focused = null;
  }

  @override
  void dispose() {
    _recognizers.dispose();
    super.dispose();
  }

  // Only a widget can take the focus, and a link is a piece of text. So
  // each link has an invisible stop underneath the text.
  Widget _stop(int index, (Uri, int) link) => Positioned.fill(
    key: ValueKey(link),
    child: Actions(
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onLink(link.$1),
        ),
      },
      child: Focus(
        // Screen readers have the link itself.
        includeSemantics: false,
        onFocusChange: (hasFocus) => setState(() {
          if (hasFocus) {
            _focused = link;
          } else if (_focused == link) {
            _focused = null;
          }
        }),
        child: _LinkStop(index),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final focused = _links.indexWhere((link) => link == _focused);
    final outlined = focused < 0
        ? TagflowHighlight.linkOf(context, widget.blockId)
        : focused;
    return Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        for (final (index, link) in _links.indexed) _stop(index, link),
        _recognizers.collect(() => widget.builder(_recognizers, outlined)),
      ],
    );
  }
}

/// Fills the box of a text for the link at [position] in it, and gives the
/// place of that link as its own: a text can be taller than the screen, and
/// what scrolls into view with the focus should be the link.
class _LinkStop extends LeafRenderObjectWidget {
  const _LinkStop(this.position);

  final int position;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderLinkStop(position);

  @override
  void updateRenderObject(BuildContext context, _RenderLinkStop renderObject) =>
      renderObject.position = position;
}

class _RenderLinkStop extends RenderBox {
  _RenderLinkStop(this.position);

  int position;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  Rect get paintBounds => _link ?? super.paintBounds;

  @override
  Rect get semanticBounds => _link ?? super.semanticBounds;

  // Where the link starts. The rest of one that wraps is on the next lines,
  // and counting those in would put it before links on the same line.
  Rect? get _link {
    Rect? found;
    void visit(RenderObject box) {
      if (found != null) return;
      if (box is RenderParagraph) {
        if (_rangeIn(box.text) case final range?) {
          final boxes = box.getBoxesForSelection(range);
          if (boxes.isEmpty) return;
          found = MatrixUtils.transformRect(
            box.getTransformTo(this),
            boxes.first.toRect(),
          );
        }
        return;
      }
      box.visitChildren(visit);
    }

    // The text is beside the stop, in the same stack.
    parent?.visitChildren(visit);
    return found;
  }

  TextSelection? _rangeIn(InlineSpan text) {
    var offset = 0;
    TextSelection? visit(InlineSpan span) {
      final start = offset;
      if (span is TextSpan) {
        offset += span.text?.length ?? 0;
        for (final child in span.children ?? const <InlineSpan>[]) {
          if (visit(child) case final found?) return found;
        }
      } else {
        offset++;
      }
      return span is LinkSpan && span.position == position
          ? TextSelection(baseOffset: start, extentOffset: offset)
          : null;
    }

    return visit(text);
  }
}
