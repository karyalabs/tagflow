import 'dart:math' as math;
import 'dart:ui' show BoxHeightStyle;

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
    final style = DefaultSelectionStyle.of(context);
    return MouseRegion(
      cursor: style.mouseCursor ?? SystemMouseCursors.text,
      child: _SelectableBox(
        text: text,
        registrar: registrar,
        color: style.selectionColor ?? DefaultSelectionStyle.defaultColor,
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
  // box is taken as a whole, so an edge is before it or after it, which is
  // left or right in any language, as Flutter orders what shares a line.
  _Edge? _start;
  _Edge? _end;
  LayerLink? _startHandle;
  LayerLink? _endHandle;

  final _changes = _Changes();

  Rect get _box => Offset.zero & size;

  bool get _isSelected => _start != null && _end != null && _start != _end;

  @override
  SelectionGeometry get value {
    final (start, end) = (_start, _end);
    if (start == null || end == null) {
      return const SelectionGeometry(
        status: SelectionStatus.none,
        hasContent: true,
      );
    }
    // Both edges on one side are a selection too, an empty one. Flutter
    // counts on its points to know that the selection passed by here.
    SelectionPoint point(_Edge edge) => SelectionPoint(
      localPosition: edge == _Edge.before ? _box.bottomLeft : _box.bottomRight,
      lineHeight: size.height,
      handleType: !_isSelected
          ? TextSelectionHandleType.collapsed
          : edge == _Edge.before
          ? TextSelectionHandleType.left
          : TextSelectionHandleType.right,
    );
    return SelectionGeometry(
      status: _isSelected
          ? SelectionStatus.uncollapsed
          : SelectionStatus.collapsed,
      hasContent: true,
      startSelectionPoint: point(start),
      endSelectionPoint: point(end),
      selectionRects: [if (_isSelected) _box],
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
        final (result, edge) = _hit(event.globalPosition);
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
      case GranularlyExtendSelectionEvent(
        :final forward,
        :final isEnd,
        :final granularity,
      ):
        final result = _extend(forward: forward, isEnd: isEnd);
        // To the end of the page does not stop here.
        if (granularity != TextGranularity.document) return result;
        return forward ? SelectionResult.next : SelectionResult.previous;
      case DirectionallyExtendSelectionEvent(:final direction, :final isEnd):
        final forward =
            direction == SelectionExtendDirection.forward ||
            direction == SelectionExtendDirection.nextLine;
        return _extend(forward: forward, isEnd: isEnd);
      default:
        return SelectionResult.none;
    }
  }

  // Which side of the box an edge of the selection at [globalPosition] is
  // on, and whether it goes on to the text before or after.
  (SelectionResult, _Edge) _hit(Offset globalPosition) {
    // A scrollable around the box sends an edge that has left it to either
    // end of the page.
    if (globalPosition.isInfinite) {
      return globalPosition.dy > 0
          ? (SelectionResult.next, _Edge.after)
          : (SelectionResult.previous, _Edge.before);
    }
    final point = globalToLocal(globalPosition);
    final line = _line;
    if (point.dy < line.top) return (SelectionResult.previous, _Edge.before);
    if (point.dy > line.bottom) return (SelectionResult.next, _Edge.after);
    return switch (point.dx / size.width) {
      < 0 => (SelectionResult.previous, _Edge.before),
      > 1 => (SelectionResult.next, _Edge.after),
      < 0.5 => (SelectionResult.end, _Edge.before),
      _ => (SelectionResult.end, _Edge.after),
    };
  }

  // The line of text the box is in, as tall as the box when it is not in
  // one. A box is often shorter than its line, and a pointer just above it
  // is still beside it.
  Rect get _line {
    for (var around = parent; around != null; around = around.parent) {
      if (around is RenderParagraph) {
        final place = MatrixUtils.transformRect(getTransformTo(around), _box);
        final offset = around.getPositionForOffset(place.center).offset;
        for (final line in around.getBoxesForSelection(
          TextSelection(
            baseOffset: math.max(0, offset - 1),
            extentOffset: offset + 1,
          ),
          boxHeightStyle: BoxHeightStyle.max,
        )) {
          final rect = line.toRect();
          if (rect.contains(place.center)) {
            return rect.expandToInclude(place).shift(-place.topLeft);
          }
        }
        break;
      }
      // Only what is inline has the text right around it.
      if (around is RenderFlex || around is RenderAbstractViewport) break;
    }
    return _box;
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
    final (start, end) = (_start, _end);
    if (start == null || end == null) return null;
    int offset(_Edge edge) => edge == _Edge.before ? 0 : contentLength;
    return SelectedContentRange(
      startOffset: offset(start),
      endOffset: offset(end),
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
  void didChangeDependencies() {
    super.didChangeDependencies();
    _delegate.direction = Directionality.of(context);
  }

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
  TextDirection direction = TextDirection.ltr;

  // Groups join the one around them after a frame, so a nested one would
  // wait for whatever happens to draw the next.
  @override
  void add(Selectable selectable) {
    super.add(selectable);
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  @override
  void didChangeSelectables() {
    super.didChangeSelectables();
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  // Every paragraph, code block and list marker below is one selectable,
  // from the top left to the bottom right. What is not separated by a line
  // break sits side by side, so their places on screen tell the two apart.
  @override
  SelectedContent? getSelectedContent() {
    final rows = <List<String>>[];
    Rect? last;
    for (final selectable in selectables) {
      final range = selectable.getSelection();
      if (range == null || range.startOffset == range.endOffset) continue;
      final text = selectable.getSelectedContent()?.plainText;
      if (text == null) continue;
      final rect = MatrixUtils.transformRect(
        selectable.getTransformTo(null),
        Offset.zero & selectable.size,
      );
      if (last == null || !_isBeside(last, rect)) rows.add([]);
      rows.last.add(text);
      last = rect;
    }
    if (rows.isEmpty) return null;
    final text = [
      for (final row in rows)
        _joined(direction == TextDirection.ltr ? row : row.reversed),
    ].join('\n');
    return SelectedContent(
      plainText: endsLine && _reachesEnd ? '$text\n' : text,
    );
  }

  static String _joined(Iterable<String> row) {
    final text = StringBuffer(row.first);
    var isAtSpace = row.first.endsWith(' ');
    for (final part in row.skip(1)) {
      if (!isAtSpace) text.write('\t');
      text.write(part);
      isAtSpace = part.endsWith(' ');
    }
    return '$text';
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
