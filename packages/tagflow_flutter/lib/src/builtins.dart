import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart' hide TableCell;
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_flutter/src/block_context.dart';
import 'package:tagflow_flutter/src/code_block.dart';
import 'package:tagflow_flutter/src/image.dart';
import 'package:tagflow_flutter/src/table.dart';
import 'package:tagflow_flutter/src/theme.dart';

/// Builds the built-in widget for [block].
///
/// The switch is exhaustive over the sealed [Block] type, so a new block
/// type fails to compile until it renders here.
Widget buildBuiltIn(TagflowBlockContext context, Block block) {
  final theme = context.theme;
  return switch (block) {
    ParagraphBlock(:final spans) => context.text(spans),
    HeadingBlock(:final level, :final spans) => Semantics(
      header: true,
      headingLevel: level,
      child: context.text(spans, style: theme.headingStyle(level)),
    ),
    ListBlock() => _list(context, block),
    ListItem() => _listItem(context, block),
    QuoteBlock(:final children) => Container(
      padding: const EdgeInsetsDirectional.only(start: 12),
      decoration: BoxDecoration(
        border: BorderDirectional(start: theme.quoteBorder),
      ),
      child: context.renderAll(children),
    ),
    CalloutBlock() => _callout(context, block),
    DisclosureBlock(
      :final summary,
      :final children,
      :final initiallyExpanded,
    ) =>
      TagflowDisclosure(
        summary: context.text(summary),
        initiallyExpanded: initiallyExpanded,
        color: theme.mutedStyle.color,
        child: context.renderAll(children),
      ),
    CodeBlock() => _code(context, block),
    MathBlock() => _math(context, block),
    ImageBlock() => buildImage(context, block),
    DividerBlock() => ExcludeSemantics(
      child: Container(
        height: 1,
        margin: const EdgeInsets.symmetric(vertical: 8),
        color: theme.dividerColor,
      ),
    ),
    TableBlock() => buildTable(context, block),
    EmbedBlock() => context.registry.buildFallback(context, block),
  };
}

/// The fallback used when a registry sets none: a muted label for an
/// [EmbedBlock.unsupported] placeholder, nothing for anything else.
Widget defaultFallback(TagflowBlockContext context, Block block) {
  if (block is EmbedBlock && block.type == EmbedBlock.unsupported) {
    return Text(
      context.strings.unsupported,
      style: context.theme.mutedStyle.copyWith(
        fontSize: MediaQuery.textScalerOf(context.buildContext)
            .scale(context.theme.mutedStyle.fontSize ?? 12),
      ),
      textScaler: TextScaler.noScaling,
    );
  }
  return const SizedBox.shrink();
}

Widget _list(TagflowBlockContext context, ListBlock list) => Semantics(
  container: true,
  role: SemanticsRole.list,
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: context.theme.blockSpacing / 3,
    children: [for (final item in list.items) context.render(item)],
  ),
);

Widget _listItem(TagflowBlockContext context, ListItem item) {
  final theme = context.theme;
  final list = context.parent;
  final items = list is ListBlock ? list.items : [item];
  final index = items.indexWhere((other) => other.id == item.id);
  final position = index < 0 ? 0 : index;
  final ordered = list is ListBlock && list.ordered;
  final start = list is ListBlock ? list.start : 1;
  final checked = item.checked;

  final style = theme.paragraphStyle;
  final marker = checked == null
      ? Text.rich(
          context.spans([Span(ordered ? '${start + position}.' : '•')]),
          softWrap: false,
          textScaler: TextScaler.noScaling,
        )
      : _Checkbox(
          checked: checked,
          color: theme.linkStyle.color ?? style.color ?? theme.dividerColor,
          size: MediaQuery.textScalerOf(context.buildContext)
              .scale(style.fontSize ?? 16),
          lineHeight: style.height ?? 1.2,
        );

  final onTask = context.onTask;
  final toggle = checked == null || onTask == null ? null : () => onTask(item);
  final semantic = Semantics(
    label: context.strings.listItem(position + 1, items.length),
    checked: checked,
    onTap: toggle,
    excludeSemantics: true,
    child: marker,
  );
  final row = Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // The marker takes at least the indent and grows for long numbers.
      ConstrainedBox(
        constraints: BoxConstraints(minWidth: theme.listIndent),
        child: Padding(
          padding: const EdgeInsetsDirectional.only(end: 6),
          child: semantic,
        ),
      ),
      Expanded(
        child: stackBlocks(
          item.children,
          context.render,
          // A nested list continues its item, as close as items are.
          space: (above, below) => below is ListBlock
              ? theme.blockSpacing / 3
              : theme.spaceBetween(above, below),
        ),
      ),
    ],
  );
  return Semantics(
    container: true,
    role: SemanticsRole.listItem,
    // A tap anywhere on a task item toggles it, which gives touch a large
    // target; links inside it still win their own taps.
    child: toggle == null
        ? row
        : GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: toggle,
            excludeFromSemantics: true,
            child: MouseRegion(cursor: SystemMouseCursors.click, child: row),
          ),
  );
}

Widget _callout(TagflowBlockContext context, CalloutBlock callout) {
  final color = context.theme.calloutColor(callout.tone);
  final title = callout.title.isEmpty
      ? [Span(context.strings.callout(callout.tone))]
      : callout.title;
  return Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.08),
      border: BorderDirectional(start: BorderSide(color: color, width: 4)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.theme.blockSpacing / 2,
      children: [
        context.text(
          title,
          style: context.theme.paragraphStyle.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
        context.renderAll(callout.children),
      ],
    ),
  );
}

Widget _code(TagflowBlockContext context, CodeBlock code) {
  final onCopyCode = context.onCopyCode;
  return TagflowCodeBlock(
    code: code.text,
    language: code.language,
    highlighter: context.highlighter,
    theme: context.theme,
    onCopy: onCopyCode == null ? null : () => onCopyCode(code),
  );
}

/// Math without a renderer: its TeX source as centered code, which scrolls
/// sideways when it is wider than the page.
Widget _math(TagflowBlockContext context, MathBlock math) => Semantics(
  container: true,
  label: context.strings.math(math.tex),
  excludeSemantics: true,
  child: Center(
    heightFactor: 1,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: context.text([
        Span(math.tex),
      ], style: context.theme.codeBlockStyle),
    ),
  ),
);

class _Checkbox extends StatelessWidget {
  const _Checkbox({
    required this.checked,
    required this.color,
    required this.size,
    required this.lineHeight,
  });

  final bool checked;
  final Color color;
  final double size;

  /// The height of the first line of text, as a multiple of [size].
  final double lineHeight;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: math.max(0, size * (lineHeight - 1) / 2)),
    child: Align(
      alignment: AlignmentDirectional.topStart,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: checked ? color : null,
          border: Border.all(color: color, width: 2),
          borderRadius: BorderRadius.circular(3),
        ),
        child: checked
            // Dark on the light accent of a dark theme.
            ? CustomPaint(
                painter: _CheckPainter(
                  color.computeLuminance() > 0.4
                      ? const Color(0xFF000000)
                      : const Color(0xFFFFFFFF),
                ),
              )
            : null,
      ),
    ),
  );
}

// Drawn rather than taken from a font, so it never depends on which glyphs
// the app's font has.
class _ChevronPainter extends CustomPainter {
  const _ChevronPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.shortestSide / 24;
    final path = Path()
      ..moveTo(10 * unit, 7 * unit)
      ..lineTo(15 * unit, 12 * unit)
      ..lineTo(10 * unit, 17 * unit);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * unit
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_ChevronPainter oldDelegate) => oldDelegate.color != color;
}

class _CheckPainter extends CustomPainter {
  const _CheckPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * 0.2, size.height * 0.5)
      ..lineTo(size.width * 0.42, size.height * 0.72)
      ..lineTo(size.width * 0.8, size.height * 0.28);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.14,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter oldDelegate) => oldDelegate.color != color;
}

/// The built-in disclosure: a summary row with a chevron that shows or
/// hides [child].
///
/// It keeps its own open state, starting from [initiallyExpanded], unless
/// [expanded] is given; then the owner controls it and gets each toggle
/// through [onExpandedChanged]. Overrides use the controlled form to drive
/// disclosures from outside, for example from a reading cursor.
class TagflowDisclosure extends StatefulWidget {
  /// Creates a disclosure.
  const TagflowDisclosure({
    required this.summary,
    required this.child,
    this.initiallyExpanded = false,
    this.expanded,
    this.onExpandedChanged,
    this.color,
    super.key,
  });

  /// The always visible row.
  final Widget summary;

  /// The content shown while open.
  final Widget child;

  /// Whether an uncontrolled disclosure starts open.
  final bool initiallyExpanded;

  /// Whether the disclosure is open, or null to let it keep its own state.
  final bool? expanded;

  /// Called with the new open state when the reader toggles it.
  final ValueChanged<bool>? onExpandedChanged;

  /// The color of the chevron. Defaults to the muted color of
  /// [TagflowTheme.of].
  final Color? color;

  @override
  State<TagflowDisclosure> createState() => _DisclosureState();
}

class _DisclosureState extends State<TagflowDisclosure> {
  late bool _own = widget.initiallyExpanded;

  bool get _expanded => widget.expanded ?? _own;

  void _toggle() {
    final next = !_expanded;
    if (widget.expanded == null) setState(() => _own = next);
    widget.onExpandedChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 200);
    final color = widget.color ?? TagflowTheme.of(context).mutedStyle.color;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) => _toggle(),
            ),
          },
          child: Semantics(
            button: true,
            expanded: _expanded,
            onTap: _toggle,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggle,
              excludeFromSemantics: true,
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: AnimatedRotation(
                      turns: _expanded ? 0.25 : 0,
                      duration: duration,
                      child: CustomPaint(
                        size: const Size.square(24),
                        painter: _ChevronPainter(
                          color ?? const Color(0xFF000000),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(child: widget.summary),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: duration,
          alignment: AlignmentDirectional.topStart,
          child: _expanded
              ? Padding(
                  padding: const EdgeInsetsDirectional.only(start: 28, top: 4),
                  child: widget.child,
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}
