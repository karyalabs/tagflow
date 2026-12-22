import 'package:flutter/gestures.dart';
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
/// the focus outline while the link has one.
InlineSpan linked(
  InlineSpan inline, {
  required VoidCallback onTap,
  required GestureRecognizer Function() recognizer,
  Color? outline,
}) => switch (inline) {
  TextSpan(recognizer: null) => TextSpan(
    text: inline.text,
    style: outline == null
        ? inline.style
        : (inline.style ?? const TextStyle()).copyWith(
            background: Paint()
              ..color = outline
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          ),
    recognizer: inline.text == null ? null : recognizer(),
    mouseCursor: SystemMouseCursors.click,
    semanticsLabel: inline.semanticsLabel,
    locale: inline.locale,
    spellOut: inline.spellOut,
    children: [
      for (final child in inline.children ?? const <InlineSpan>[])
        linked(child, onTap: onTap, recognizer: recognizer, outline: outline),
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
          child: outline == null
              ? child
              : FocusOutline(visible: true, color: outline, child: child),
        ),
      ),
    ),
  ),
  _ => inline,
};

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
  int? _focused;

  @override
  void dispose() {
    _recognizers.dispose();
    super.dispose();
  }

  // Only a widget can take the focus, and a link is a piece of text. So
  // each link has an invisible stop the size of the text, underneath it.
  Widget _stop(int index, Uri link) => Positioned.fill(
    child: Actions(
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onLink(link),
        ),
      },
      child: Focus(
        // Screen readers have the link itself.
        includeSemantics: false,
        onFocusChange: (hasFocus) => setState(() {
          if (hasFocus) {
            _focused = index;
          } else if (_focused == index) {
            _focused = null;
          }
        }),
        child: const SizedBox.expand(),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final outlined =
        _focused ?? TagflowHighlight.linkOf(context, widget.blockId);
    return Stack(
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        for (final (index, link) in widget.links.indexed) _stop(index, link),
        _recognizers.collect(() => widget.builder(_recognizers, outlined)),
      ],
    );
  }
}
