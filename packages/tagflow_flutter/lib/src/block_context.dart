import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:tagflow/code.dart' show Highlighter;
import 'package:tagflow/tagflow.dart'
    show Block, CodeBlock, ImageBlock, ListItem, Mark, Span;
import 'package:tagflow_flutter/src/builtins.dart';
import 'package:tagflow_flutter/src/registry.dart';
import 'package:tagflow_flutter/src/scope.dart';
import 'package:tagflow_flutter/src/strings.dart';
import 'package:tagflow_flutter/src/theme.dart';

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
    this._pool,
  );

  /// The build context of the widget hosting this block.
  final BuildContext buildContext;

  /// The block that rendered this one, or null at the top level.
  final Block? parent;

  final ViewScope _scope;
  final _RecognizerPool _pool;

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

  /// The [ImageProvider] that loads [url], from the image resolver of the
  /// nearest `TagflowScope`.
  ImageProvider imageFor(Uri url) => _scope.settings.imageResolver(url);

  /// Renders [block] through the registry, keyed by its id so it keeps its
  /// state while it stays in the document.
  Widget render(Block block) => BlockHost(
    key: ValueKey(block.id),
    block: block,
    parent: _self,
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
  /// are styled from the theme, links call [onLink], and
  /// font sizes are already scaled by the ambient text scale, so show the
  /// result with [TextScaler.noScaling] (as [text] does). Call it while
  /// building, not from a later callback, so the link recognizers it creates
  /// are owned and disposed by this block.
  InlineSpan spans(List<Span> spans, {TextStyle? style}) {
    final base = style ?? theme.paragraphStyle;
    final scaler = MediaQuery.textScalerOf(buildContext);
    TextStyle scaled(TextStyle s) =>
        s.copyWith(fontSize: scaler.scale(s.fontSize ?? 14));
    return TextSpan(
      style: scaled(base),
      children: [
        for (final span in spans)
          registry.buildSpan(this, span, scaled(_styleFor(span, base))) ??
              _plain(
                span,
                // Math that nothing typesets shows its source as code.
                scaled(
                  span.marks.contains(Mark.math)
                      ? _styleFor(span, base).merge(theme.inlineCodeStyle)
                      : _styleFor(span, base),
                ),
              ),
      ],
    );
  }

  InlineSpan _plain(Span span, TextStyle style) {
    final text = _linked(span, style);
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

  TextSpan _linked(Span span, TextStyle style) {
    final link = span.link;
    final onLink = this.onLink;
    if (link == null || onLink == null) {
      return TextSpan(text: span.text, style: style);
    }
    return TextSpan(
      text: span.text,
      style: style,
      recognizer: _pool.next()..onTap = () => onLink(link),
      mouseCursor: SystemMouseCursors.click,
    );
  }

  /// Shows [spans] as one block of text. See [spans].
  Widget text(List<Span> spans, {TextStyle? style, TextAlign? textAlign}) {
    final content = this.spans(spans, style: style);
    return Text.rich(
      content,
      // A line of nothing but code, math or a chip is still as tall as one
      // of plain text, so table cells and list items line up.
      strutStyle: StrutStyle.fromTextStyle(content.style!),
      textAlign: textAlign,
      textScaler: TextScaler.noScaling,
    );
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
          style = style.merge(theme.inlineCodeStyle);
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

  // The block being built, so nested renders know their parent. Set by the
  // host before the builder runs.
  Block? _self;
}

/// Everything the blocks of one view share.
///
/// Two equal scopes render a block the same way, so a block skips its
/// rebuild when neither it nor the scope changed.
@immutable
final class ViewScope {
  const ViewScope._({
    required this.settings,
    required this.registry,
    required this.theme,
    required this.onLink,
    required this.onTask,
    required this.onImage,
    required this.onCopyCode,
  });

  /// Resolves what a view leaves out from the `TagflowScope`s above
  /// [context].
  factory ViewScope.of(
    BuildContext context, {
    TagflowRegistry? registry,
    TagflowTheme? theme,
    ValueChanged<Uri>? onLink,
    ValueChanged<ListItem>? onTask,
    ValueChanged<ImageBlock>? onImage,
    ValueChanged<CodeBlock>? onCopyCode,
  }) {
    final settings = TagflowSettings.of(context);
    return ViewScope._(
      settings: settings,
      registry: registry?.extend(settings.registry) ?? settings.registry,
      theme: theme ?? TagflowTheme.of(context),
      onLink: onLink,
      onTask: onTask,
      onImage: onImage,
      onCopyCode: onCopyCode,
    );
  }

  /// The app-wide settings.
  final TagflowSettings settings;

  /// The registry blocks render through.
  final TagflowRegistry registry;

  /// The resolved theme.
  final TagflowTheme theme;

  /// The link callback.
  final ValueChanged<Uri>? onLink;

  /// The task callback.
  final ValueChanged<ListItem>? onTask;

  /// The image tap callback.
  final ValueChanged<ImageBlock>? onImage;

  /// The code copy callback.
  final ValueChanged<CodeBlock>? onCopyCode;

  /// A copy that renders with [theme].
  ViewScope withTheme(TagflowTheme theme) => ViewScope._(
    settings: settings,
    registry: registry,
    theme: theme,
    onLink: onLink,
    onTask: onTask,
    onImage: onImage,
    onCopyCode: onCopyCode,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ViewScope &&
          other.settings == settings &&
          other.registry == registry &&
          other.theme == theme &&
          other.onLink == onLink &&
          other.onTask == onTask &&
          other.onImage == onImage &&
          other.onCopyCode == onCopyCode;

  @override
  int get hashCode => Object.hash(
    settings,
    registry,
    theme,
    onLink,
    onTask,
    onImage,
    onCopyCode,
  );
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

/// Turns the URL of an image block into the [ImageProvider] that loads it.
///
/// Give one to a `TagflowScope` to load images through an app's own cache,
/// or from assets or files:
///
/// ```dart
/// TagflowScope(
///   imageResolver: (url) => url.scheme == 'asset'
///       ? AssetImage(url.path)
///       : NetworkImage(url.toString()),
///   child: const MyApp(),
/// )
/// ```
typedef TagflowImageResolver = ImageProvider Function(Uri url);

/// Creates the context the top-level blocks of a view render from.
TagflowBlockContext rootContext(BuildContext context, ViewScope scope) =>
    TagflowBlockContext._(context, scope, null, _RecognizerPool());

/// A copy of [context] whose nested blocks render with [theme], such as
/// the bold header cells of a table.
TagflowBlockContext themedContext(
  TagflowBlockContext context,
  TagflowTheme theme,
) => TagflowBlockContext._(
  context.buildContext,
  context._scope.withTheme(theme),
  context.parent,
  context._pool,
).._self = context._self;

/// Hosts one block: owns its link recognizers and builds it through the
/// registry.
class BlockHost extends StatefulWidget {
  /// Creates a host for [block].
  const BlockHost({
    required this.block,
    required this.parent,
    required this.scope,
    super.key,
  });

  /// The block to build.
  final Block block;

  /// The block that rendered this one.
  final Block? parent;

  /// The view settings.
  final ViewScope scope;

  @override
  State<BlockHost> createState() => _BlockHostState();
}

class _BlockHostState extends State<BlockHost> {
  final _pool = _RecognizerPool();

  // Kept while nothing the block renders from changes. Returning the same
  // widget makes Flutter skip the subtree, so an update to one block of a
  // long or streaming document costs that block alone.
  Widget? _built;

  @override
  void didUpdateWidget(BlockHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The parent is compared by identity: an equal parent did not rebuild,
    // so a new one means that something about it changed.
    if (!identical(oldWidget.parent, widget.parent) ||
        oldWidget.block != widget.block ||
        oldWidget.scope != widget.scope) {
      _built = null;
    }
  }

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
    _pool.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _built ??= _render(context);

  Widget _render(BuildContext context) {
    _pool.reset();
    final blockContext = TagflowBlockContext._(
      context,
      widget.scope,
      widget.parent,
      _pool,
    ).._self = widget.block;
    return widget.scope.registry.build(blockContext, widget.block);
  }
}

final class _RecognizerPool {
  final _recognizers = <TapGestureRecognizer>[];
  var _used = 0;

  void reset() => _used = 0;

  TapGestureRecognizer next() {
    if (_used == _recognizers.length) {
      _recognizers.add(TapGestureRecognizer());
    }
    return _recognizers[_used++];
  }

  void dispose() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }
}
