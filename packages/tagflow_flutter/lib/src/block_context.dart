import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:tagflow/code.dart' show Highlighter;
import 'package:tagflow/tagflow.dart'
    show
        Block,
        CodeBlock,
        ContainerBlock,
        ImageBlock,
        ListBlock,
        ListItem,
        Mark,
        Span,
        TableBlock;
import 'package:tagflow_flutter/src/builtins.dart';
import 'package:tagflow_flutter/src/linked_text.dart';
import 'package:tagflow_flutter/src/registry.dart';
import 'package:tagflow_flutter/src/strings.dart';
import 'package:tagflow_flutter/src/text_style.dart';
import 'package:tagflow_flutter/src/theme.dart';
import 'package:tagflow_flutter/src/view_scope.dart';

/// What a [TagflowBlockBuilder] gets to render one block.
///
/// Render nested blocks with [render] and [renderAll] so they go back
/// through the [registry], and turn spans into text with [spans] or [text]
/// so marks, links, the theme and the text scale apply the same way
/// everywhere.
final class TagflowBlockContext {
  TagflowBlockContext._(
    this.buildContext,
    this._scope,
    this.parent,
    this._block,
    this.position,
    this._recognizers,
  );

  /// The build context of the widget hosting this block.
  final BuildContext buildContext;

  /// The block that rendered this one, or null at the top level.
  ///
  /// Use it for what the parent itself says, such as whether a list is
  /// ordered or which tone a callout has. A block is not rebuilt when only a
  /// sibling changes, so what this says about them may be out of date.
  final Block? parent;

  /// The position of a list item among the items of its list, counted from
  /// 0, and 0 for any other block.
  @internal
  final int position;

  final ViewScope _scope;
  final LinkRecognizers _recognizers;

  // The block being built, so nested renders know their parent.
  final Block? _block;

  late final Map<String, int> _positions = switch (_block) {
    ListBlock(:final items) => {
      for (final (index, item) in items.indexed) item.id: index,
    },
    _ => const {},
  };

  /// The registry this view renders with.
  TagflowRegistry get registry => _scope.registry;

  /// The theme this view renders with.
  TagflowTheme get theme => _scope.theme;

  /// Called with the target of a link the reader activates, or null when
  /// links are not interactive.
  ValueChanged<Uri>? get onLink => _scope.onLink;

  /// Called with a task item whose checkbox the reader taps, or null when
  /// tasks are read-only.
  ValueChanged<ListItem>? get onTask => _scope.onTask;

  /// Called with an image the reader taps, or null when images are not
  /// interactive.
  ValueChanged<ImageBlock>? get onImage => _scope.onImage;

  /// Called with a code block whose copy button the reader activates, in
  /// place of copying it to the clipboard, or null to copy it.
  ValueChanged<CodeBlock>? get onCopyCode => _scope.onCopyCode;

  /// Colors code blocks.
  Highlighter get highlighter => _scope.settings.highlighter;

  /// The words to put on screen.
  TagflowStrings get strings => _scope.settings.strings;

  /// The [ImageProvider] that loads [image], from the image resolver of the
  /// nearest `TagflowScope`.
  ImageProvider imageFor(ImageBlock image) =>
      _scope.settings.imageResolver(image);

  /// Renders [block] through the registry, keyed by its id so it keeps its
  /// state while it stays in the document.
  Widget render(Block block) => BlockHost(
    key: ValueKey(block.id),
    block: block,
    parent: _block,
    position: _positions[block.id] ?? 0,
    scope: _scope,
  );

  /// Renders [blocks] in a column, separated by the theme's spacing (see
  /// [TagflowTheme.spaceBetween]).
  Widget renderAll(List<Block> blocks) =>
      stackBlocks(blocks, render, space: theme.spaceBetween);

  /// Renders [block] with its built-in renderer, skipping app overrides and
  /// extensions. Useful for an override that decorates the default.
  Widget builtIn(Block block) => buildBuiltIn(this, block);

  /// Builds an [InlineSpan] from [spans] on top of [style], which defaults
  /// to the theme's paragraph style.
  ///
  /// Each span goes through the registry's inline builders first (see
  /// [TagflowRegistry.overrideSpans]). The rest is text: marks and links
  /// are styled from the theme, and font sizes are already scaled by the
  /// ambient text scale, so show the result with [TextScaler.noScaling] (as
  /// [text] does). Links call [onLink]. Call it while building, not from a
  /// later callback, so the link recognizers it creates are owned and
  /// disposed by this block.
  InlineSpan spans(List<Span> spans, {TextStyle? style}) =>
      _inline(spans, style, _recognizers);

  /// Shows [spans] as one block of text. See [spans].
  ///
  /// Each link in it also takes the keyboard focus, which [spans] cannot do.
  Widget text(List<Span> spans, {TextStyle? style, TextAlign? textAlign}) {
    Widget show(InlineSpan content) => Text.rich(
      content,
      // A line of nothing but code, math or a chip is still as tall as one
      // of plain text, so table cells and list items line up.
      strutStyle: StrutStyle.fromTextStyle(content.style!),
      textAlign: textAlign,
      textScaler: TextScaler.noScaling,
    );
    final onLink = this.onLink;
    final links = [for (final (link, _) in linkRuns(spans)) ?link];
    if (onLink == null || links.isEmpty) {
      return show(_inline(spans, style, _recognizers));
    }
    return LinkedText(
      blockId: _block?.id ?? '',
      links: links,
      onLink: onLink,
      builder: (recognizers, outlined) =>
          show(_inline(spans, style, recognizers, outlined: outlined)),
    );
  }

  InlineSpan _inline(
    List<Span> spans,
    TextStyle? style,
    LinkRecognizers recognizers, {
    int? outlined,
  }) {
    final base = style ?? theme.paragraphStyle;
    final children = <InlineSpan>[];
    var position = 0;
    for (final (link, run) in linkRuns(spans)) {
      final parts = <InlineSpan>[];
      for (final span in run) {
        final resolved = resolveStyle(buildContext, _styleFor(span, base));
        var inline =
            registry.buildSpan(this, span, resolved) ??
            _plain(
              span,
              // Math that nothing typesets shows its source as code.
              span.marks.contains(Mark.math)
                  ? resolveStyle(
                      buildContext,
                      _codeStyle(_styleFor(span, base)),
                    )
                  : resolved,
            );
        if (link != null && onLink != null) {
          inline = linked(
            inline,
            onTap: () => onLink!(link),
            recognizer: () => recognizers.of(link, onTap: () => onLink!(link)),
            outline: theme.focusColor,
            isOutlined: position == outlined,
          );
        }
        parts.add(inline);
      }
      if (link == null) {
        children.addAll(parts);
      } else {
        children.add(LinkSpan(position++, children: parts));
      }
    }
    return TextSpan(
      style: resolveStyle(buildContext, base),
      children: children,
    );
  }

  InlineSpan _plain(Span span, TextStyle style) {
    final text = TextSpan(text: span.text, style: style);
    // A text style cannot shift the baseline, and few fonts have raised and
    // lowered glyphs for more than digits, so the text moves as a widget.
    final rise = switch (span.marks) {
      final marks when marks.contains(Mark.superscript) => -0.45,
      final marks when marks.contains(Mark.subscript) => 0.2,
      _ => 0.0,
    };
    if (rise == 0) return text;
    return WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: Transform.translate(
        offset: Offset(0, rise * (style.fontSize ?? 14)),
        child: Text.rich(text, textScaler: TextScaler.noScaling),
      ),
    );
  }

  // The code style of the theme goes with its paragraphs, so in a heading
  // code is as much smaller than the heading as it is than a paragraph.
  TextStyle _codeStyle(TextStyle around) {
    final code = theme.inlineCodeStyle;
    final (size, body) = (code.fontSize, theme.paragraphStyle.fontSize);
    final merged = around.merge(code);
    return size == null || body == null
        ? merged
        : merged.copyWith(fontSize: (around.fontSize ?? body) * size / body);
  }

  TextStyle _styleFor(Span span, TextStyle base) {
    var style = base;
    final decorations = <TextDecoration>[?base.decoration];
    for (final mark in span.marks) {
      switch (mark) {
        case Mark.strong:
          style = style.copyWith(fontWeight: FontWeight.bold);
        case Mark.emphasis:
          style = style.copyWith(fontStyle: FontStyle.italic);
        case Mark.underline:
          decorations.add(TextDecoration.underline);
        case Mark.strikethrough:
          decorations.add(TextDecoration.lineThrough);
        case Mark.code:
          style = _codeStyle(style);
        case Mark.math:
          break;
        case Mark.superscript || Mark.subscript:
          // A line height of one keeps the line as tall as its other text.
          style = style.copyWith(
            fontSize: (style.fontSize ?? 14) * 0.75,
            height: 1,
          );
      }
    }
    if (span.link != null) {
      style = style.merge(theme.linkStyle);
      if (theme.linkStyle.decoration != null) {
        decorations.add(theme.linkStyle.decoration!);
      }
    }
    if (decorations.isNotEmpty) {
      style = style.copyWith(decoration: TextDecoration.combine(decorations));
    }
    return style;
  }
}

/// Stacks the widgets [build] makes for [blocks], with [space] between
/// each two of them.
Widget stackBlocks(
  List<Block> blocks,
  Widget Function(Block block) build, {
  required double Function(Block above, Block below) space,
}) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    for (final (index, block) in blocks.indexed) ...[
      if (index > 0) SizedBox(height: space(blocks[index - 1], block)),
      build(block),
    ],
  ],
);

/// Makes the [ImageProvider] that loads an [image].
///
/// Give one to a `TagflowScope` to load images through an app's own cache,
/// or from assets or files:
///
/// ```dart
/// ImageProvider loadImage(ImageBlock image) =>
///     CachedNetworkImageProvider('${image.url}');
///
/// TagflowScope(imageResolver: loadImage, child: const MyApp())
/// ```
///
/// Pass a function that stays the same between builds, such as this one: a
/// new one renders every document again.
typedef TagflowImageResolver = ImageProvider Function(ImageBlock image);

/// Creates the context the top-level blocks of a view render from.
TagflowBlockContext rootContext(BuildContext context, ViewScope scope) =>
    TagflowBlockContext._(context, scope, null, null, 0, LinkRecognizers());

/// A copy of [context] whose nested blocks render with [theme], such as
/// the bold header cells of a table.
TagflowBlockContext themedContext(
  TagflowBlockContext context,
  TagflowTheme theme,
) => TagflowBlockContext._(
  context.buildContext,
  context._scope.withTheme(theme),
  context.parent,
  context._block,
  context.position,
  context._recognizers,
);

/// Hosts one block: owns its link recognizers and builds it through the
/// registry.
class BlockHost extends StatefulWidget {
  /// Creates a host for [block].
  const BlockHost({
    required this.block,
    required this.parent,
    required this.position,
    required this.scope,
    super.key,
  });

  /// The block to build.
  final Block block;

  /// The block that rendered this one.
  final Block? parent;

  /// See [TagflowBlockContext.position].
  final int position;

  /// The view settings.
  final ViewScope scope;

  @override
  State<BlockHost> createState() => _BlockHostState();
}

class _BlockHostState extends State<BlockHost> {
  final _recognizers = LinkRecognizers();

  // Kept while nothing the block renders from changes. Returning the same
  // widget makes Flutter skip the subtree, so an update to one block of a
  // long or streaming document costs that block alone.
  Widget? _built;

  @override
  void didUpdateWidget(BlockHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.position != widget.position ||
        oldWidget.block != widget.block ||
        oldWidget.scope != widget.scope ||
        !_isSameAround(oldWidget.parent, widget.parent)) {
      _built = null;
    }
  }

  // Whether two parents say the same about their children, which leaves out
  // the children themselves: a list that streams in gets a new last item
  // with every word, and the others have nothing to do with that.
  static bool _isSameAround(Block? a, Block? b) => switch ((a, b)) {
    _ when identical(a, b) => true,
    // An item says how many there are.
    (final ListBlock a, final ListBlock b)
        when a.items.length != b.items.length =>
      false,
    (final ContainerBlock a, final ContainerBlock b) =>
      a.withChildren(const []) == b.withChildren(const []),
    (final TableBlock a, final TableBlock b) =>
      a.id == b.id &&
          a.headerRows == b.headerRows &&
          listEquals(a.columns, b.columns),
    _ => a == b,
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _built = null;
  }

  @override
  void reassemble() {
    super.reassemble();
    _built = null;
  }

  @override
  void dispose() {
    _recognizers.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _built ??= _recognizers.collect<Widget>(() => _render(context));

  Widget _render(BuildContext context) => widget.scope.registry.build(
    TagflowBlockContext._(
      context,
      widget.scope,
      widget.parent,
      widget.block,
      widget.position,
      _recognizers,
    ),
    widget.block,
  );
}
