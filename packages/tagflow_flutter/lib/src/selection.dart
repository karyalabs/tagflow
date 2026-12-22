import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Lets people select [child] along with the text around it, and copies it
/// as [text].
///
/// Without it, something drawn rather than written, such as a chart or an
/// icon in a sentence, is missing from what they copy:
///
/// ```dart
/// TagflowSelectable(text: ':tada:', child: MyEmoji('tada'))
/// ```
///
/// It is selected as a whole, and does nothing where nothing is selectable.
class TagflowSelectable extends StatelessWidget {
  /// Creates a [child] that copies as [text].
  const TagflowSelectable({required this.text, required this.child, super.key});

  /// What the clipboard gets.
  final String text;

  /// What the page shows.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final registrar = SelectionContainer.maybeOf(context);
    if (registrar == null) return child;
    return MouseRegion(
      cursor: SystemMouseCursors.text,
      child: _SelectableBox(
        text: text,
        registrar: registrar,
        color:
            DefaultSelectionStyle.of(context).selectionColor ??
            DefaultSelectionStyle.defaultColor,
        child: child,
      ),
    );
  }
}

class _SelectableBox extends SingleChildRenderObjectWidget {
  const _SelectableBox({
    required this.text,
    required this.registrar,
    required this.color,
    required super.child,
  });

  final String text;
  final SelectionRegistrar registrar;
  final Color color;

  @override
  _RenderSelectableBox createRenderObject(BuildContext context) =>
      _RenderSelectableBox(text, color)..registrar = registrar;

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSelectableBox renderObject,
  ) => renderObject
    ..text = text
    ..color = color
    ..registrar = registrar;
}

class _RenderSelectableBox extends RenderProxyBox
    with Selectable, SelectionRegistrant {
  _RenderSelectableBox(this.text, this._color);

  String text;

  Color get color => _color;
  Color _color;
  set color(Color value) {
    if (value == _color) return;
    _color = value;
    markNeedsPaint();
  }

  // Where each edge of the selection is, or null while it is not known. The
  // box is taken as a whole, so an edge is before it or after it.
  _Edge? _start;
  _Edge? _end;
  LayerLink? _startHandle;
  LayerLink? _endHandle;

  final _changes = _Changes();

  Rect get _box => Offset.zero & size;

  bool get _isSelected => _start != null && _end != null && _start != _end;

  @override
  SelectionGeometry get value {
    if (!_isSelected) {
      return const SelectionGeometry(
        status: SelectionStatus.none,
        hasContent: true,
      );
    }
    SelectionPoint point(_Edge edge) => SelectionPoint(
      localPosition: edge == _Edge.before ? _box.bottomLeft : _box.bottomRight,
      lineHeight: size.height,
      handleType: edge == _Edge.before
          ? TextSelectionHandleType.left
          : TextSelectionHandleType.right,
    );
    return SelectionGeometry(
      status: SelectionStatus.uncollapsed,
      hasContent: true,
      startSelectionPoint: point(_start!),
      endSelectionPoint: point(_end!),
      selectionRects: [_box],
    );
  }

  @override
  void addListener(VoidCallback listener) => _changes.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _changes.removeListener(listener);

  void _select(_Edge? start, _Edge? end) {
    if (start == _start && end == _end) return;
    _start = start;
    _end = end;
    markNeedsPaint();
    _changes.notify();
  }

  @override
  SelectionResult dispatchSelectionEvent(SelectionEvent event) {
    switch (event) {
      case SelectionEdgeUpdateEvent():
        final point = globalToLocal(event.globalPosition);
        final result = SelectionUtils.getResultBasedOnRect(_box, point);
        final edge = switch (result) {
          SelectionResult.previous => _Edge.before,
          SelectionResult.next => _Edge.after,
          _ => point.dx < size.width / 2 ? _Edge.before : _Edge.after,
        };
        event.type == SelectionEventType.startEdgeUpdate
            ? _select(edge, _end)
            : _select(_start, edge);
        return result;
      case ClearSelectionEvent():
        _select(null, null);
        return SelectionResult.none;
      case SelectAllSelectionEvent():
        _select(_Edge.before, _Edge.after);
        return SelectionResult.none;
      case SelectWordSelectionEvent() || SelectParagraphSelectionEvent():
        _select(_Edge.before, _Edge.after);
        return SelectionResult.end;
      case GranularlyExtendSelectionEvent(:final forward, :final isEnd):
        return _extend(forward: forward, isEnd: isEnd);
      case DirectionallyExtendSelectionEvent(:final direction, :final isEnd):
        final forward =
            direction == SelectionExtendDirection.forward ||
            direction == SelectionExtendDirection.nextLine;
        return _extend(forward: forward, isEnd: isEnd);
      default:
        return SelectionResult.none;
    }
  }

  // Moves one edge of the selection by keyboard. The first press takes the
  // box in or lets go of it; the next goes on to the neighbor.
  SelectionResult _extend({required bool forward, required bool isEnd}) {
    final (near, far) = forward
        ? (_Edge.before, _Edge.after)
        : (_Edge.after, _Edge.before);
    if ((isEnd ? _end : _start) == far) {
      return forward ? SelectionResult.next : SelectionResult.previous;
    }
    isEnd ? _select(_start ?? near, far) : _select(far, _end ?? near);
    return SelectionResult.end;
  }

  @override
  SelectedContent? getSelectedContent() =>
      _isSelected ? SelectedContent(plainText: text) : null;

  @override
  SelectedContentRange? getSelection() {
    if (!_isSelected) return null;
    int offset(_Edge edge) => edge == _Edge.before ? 0 : contentLength;
    return SelectedContentRange(
      startOffset: offset(_start!),
      endOffset: offset(_end!),
    );
  }

  @override
  int get contentLength => math.max(1, text.length);

  @override
  List<Rect> get boundingBoxes => [_box];

  @override
  void pushHandleLayers(LayerLink? startHandle, LayerLink? endHandle) {
    if (startHandle == _startHandle && endHandle == _endHandle) return;
    _startHandle = startHandle;
    _endHandle = endHandle;
    // A selection lets go of its handles after the box has left the page.
    if (attached) markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_isSelected) {
      context.canvas.drawRect(offset & size, Paint()..color = _color);
    }
    super.paint(context, offset);
    void leader(LayerLink? link, SelectionPoint? point) {
      if (link == null || point == null) return;
      context.pushLayer(
        LeaderLayer(link: link, offset: offset + point.localPosition),
        (_, _) {},
        Offset.zero,
      );
    }

    leader(_startHandle, value.startSelectionPoint);
    leader(_endHandle, value.endSelectionPoint);
  }

  @override
  void dispose() {
    super.dispose();
    _changes.dispose();
  }
}

enum _Edge { before, after }

class _Changes extends ChangeNotifier {
  void notify() => notifyListeners();
}

/// Puts what is copied from the blocks in [child] on lines of its own, and
/// a tab between table cells, where Flutter would run them together.
class SelectableBlocks extends StatefulWidget {
  /// Creates a group of blocks around [child].
  const SelectableBlocks({
    required this.child,
    this.endsLine = false,
    super.key,
  });

  /// The blocks.
  final Widget child;

  /// Whether a selection that reaches the end of the group ends with a line
  /// break, for groups that follow each other with nothing to join them.
  final bool endsLine;

  @override
  State<SelectableBlocks> createState() => _SelectableBlocksState();
}

class _SelectableBlocksState extends State<SelectableBlocks> {
  late final _delegate = _BlocksDelegate(endsLine: widget.endsLine);

  @override
  void dispose() {
    _delegate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SelectionContainer.maybeOf(context) == null
      ? widget.child
      : SelectionContainer(delegate: _delegate, child: widget.child);
}

class _BlocksDelegate extends StaticSelectionContainerDelegate {
  _BlocksDelegate({required this.endsLine});

  final bool endsLine;

  // Groups join the one around them after a frame, so a nested one would
  // wait for whatever happens to draw the next.
  @override
  void add(Selectable selectable) {
    super.add(selectable);
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  // Every paragraph, code block and list marker below is one selectable, in
  // the order they are read. What is not separated by a line break sits side
  // by side, so their places on screen tell the two apart.
  @override
  SelectedContent? getSelectedContent() {
    final text = StringBuffer();
    var isAtSpace = true;
    Rect? last;
    for (final selectable in selectables) {
      final selected = selectable.getSelectedContent()?.plainText ?? '';
      if (selected.isEmpty) continue;
      final rect = MatrixUtils.transformRect(
        selectable.getTransformTo(null),
        Offset.zero & selectable.size,
      );
      if (last != null) {
        if (!_isBeside(last, rect)) {
          text.write('\n');
        } else if (!isAtSpace) {
          text.write('\t');
        }
      }
      text.write(selected);
      isAtSpace = selected.endsWith(' ');
      last = rect;
    }
    if (last == null) return null;
    if (endsLine && _reachesEnd) text.write('\n');
    return SelectedContent(plainText: '$text');
  }

  bool get _reachesEnd {
    final end = selectables.last;
    final range = end.getSelection();
    return range != null &&
        math.max(range.startOffset, range.endOffset) >= end.contentLength;
  }

  static bool _isBeside(Rect a, Rect b) {
    final overlap = math.min(a.bottom, b.bottom) - math.max(a.top, b.top);
    return overlap > math.min(a.height, b.height) / 2;
  }
}
