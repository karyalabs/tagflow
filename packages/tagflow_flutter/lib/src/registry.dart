// `override` is a method here, which hides the annotation of that name.
import 'dart:core' as core show override;
import 'dart:core';

import 'package:flutter/foundation.dart' show listEquals, mapEquals;
import 'package:flutter/widgets.dart';
import 'package:tagflow/tagflow.dart' show Block, EmbedBlock, Span;
import 'package:tagflow_flutter/src/block_context.dart';
import 'package:tagflow_flutter/src/builtins.dart';

/// Builds the widget for a [block] of type [B].
typedef TagflowBlockBuilder<B extends Block> = Widget Function(
  TagflowBlockContext context,
  B block,
);

/// Wraps the widget of a [block], [child], in another one.
typedef TagflowBlockDecorator = Widget Function(
  TagflowBlockContext context,
  Block block,
  Widget child,
);

/// Builds the inline content for a [span], or returns null to leave it to
/// the next builder and finally to plain styled text.
///
/// [style] is the resolved style of the span: the text around it with the
/// theme's marks and link applied, its font size already scaled by the
/// ambient text scale.
typedef TagflowSpanBuilder = InlineSpan? Function(
  TagflowBlockContext context,
  Span span,
  TextStyle style,
);

/// Decides which widget renders each block of a document.
///
/// A registry is immutable; every method returns a new one. For each block
/// the first match wins, in this order:
///
/// 1. this registry's own builders: an embed builder for the block's
///    [EmbedBlock.type] (see [withEmbeds]), then builders added with
///    [override], the most recent first;
/// 2. the [extensions], in list order, each resolved the same way (a
///    tables or charts package ships its builders as one such registry);
/// 3. the built-in renderer for the block type;
/// 4. the fallback (see [withFallback]), used for embeds nothing claims.
///
/// ```dart
/// final registry = const TagflowRegistry(extensions: [chartsRegistry])
///     .override<HeadingBlock>((context, block) => MyHeading(block))
///     .withEmbeds({'acme.chart': (context, block) => MyChart(block)})
///     .withFallback((context, block) => const SizedBox.shrink());
/// ```
///
/// [decorate] wraps whatever widget that order picks. Inline content has
/// builders too, resolved in the same order: see
/// [overrideSpans].
///
/// Builders render nested blocks with [TagflowBlockContext.render], which
/// goes back through the same registry, so the order holds at every depth.
@immutable
class TagflowRegistry {
  /// Creates a registry that composes [extensions] beneath its own
  /// builders.
  const TagflowRegistry({this.extensions = const []})
    : _overrides = const [],
      _spans = const [],
      _decorators = const [],
      _embeds = const {},
      _fallback = null;

  const TagflowRegistry._({
    required this.extensions,
    required this._overrides,
    required this._spans,
    required this._decorators,
    required this._embeds,
    required this._fallback,
  });

  /// Registries consulted after this one's own builders, in order.
  final List<TagflowRegistry> extensions;

  final List<_Override> _overrides;
  final List<TagflowSpanBuilder> _spans;
  final List<TagflowBlockDecorator> _decorators;
  final Map<String, TagflowBlockBuilder<EmbedBlock>> _embeds;
  final TagflowBlockBuilder<Block>? _fallback;

  /// Returns a registry that renders every block of type [B] with
  /// [builder], ahead of earlier overrides, extensions and built-ins.
  ///
  /// [B] may be a supertype, such as `ContainerBlock`, to cover several
  /// block types at once.
  TagflowRegistry override<B extends Block>(TagflowBlockBuilder<B> builder) =>
      _copy(overrides: [..._overrides, _Override<B>(builder)]);

  /// Returns a registry that wraps the widget of every block with
  /// [decorator], whichever builder made it, for example to add a comment
  /// button or to mark the block being read aloud.
  ///
  /// Decorators added later go around earlier ones, and those of
  /// [extensions] go inside.
  TagflowRegistry decorate(TagflowBlockDecorator decorator) =>
      _copy(decorators: [..._decorators, decorator]);

  /// Returns a registry that offers every span of text to [builder] first,
  /// for example to show mentions as chips:
  ///
  /// ```dart
  /// registry.overrideSpans(
  ///   (context, span, style) => span.link?.scheme == 'user'
  ///       ? WidgetSpan(
  ///           alignment: PlaceholderAlignment.middle,
  ///           child: UserChip(span.text),
  ///         )
  ///       : null,
  /// )
  /// ```
  ///
  /// The content policy that read the document has to allow such a link
  /// scheme. What [builder] returns for a span with a link stays a link: a
  /// tap on it calls the view's `onLink`.
  TagflowRegistry overrideSpans(TagflowSpanBuilder builder) =>
      _copy(spans: [..._spans, builder]);

  /// Returns a registry that renders embeds by their namespaced type id,
  /// such as `acme.chart`.
  TagflowRegistry withEmbeds(
    Map<String, TagflowBlockBuilder<EmbedBlock>> builders,
  ) => _copy(embeds: {..._embeds, ...builders});

  /// Returns a registry that renders blocks nothing else claims, which are
  /// embeds of an unknown type, with [builder].
  TagflowRegistry withFallback(TagflowBlockBuilder<Block> builder) =>
      _copy(fallback: builder);

  /// Returns a registry that adds [extension] after the existing ones.
  TagflowRegistry extend(TagflowRegistry extension) =>
      _copy(extensions: [...extensions, extension]);

  /// Builds the widget for [block], following the order above.
  Widget build(TagflowBlockContext context, Block block) => _decorate(
    context,
    block,
    _custom(context, block) ?? buildBuiltIn(context, block),
  );

  Widget _decorate(TagflowBlockContext context, Block block, Widget child) {
    var widget = child;
    for (final extension in extensions.reversed) {
      widget = extension._decorate(context, block, widget);
    }
    for (final decorator in _decorators) {
      widget = decorator(context, block, widget);
    }
    return widget;
  }

  /// Builds the inline content for [span], or returns null when no builder
  /// claims it and it renders as text in [style].
  InlineSpan? buildSpan(
    TagflowBlockContext context,
    Span span,
    TextStyle style,
  ) {
    for (final builder in _spans.reversed) {
      final inline = builder(context, span, style);
      if (inline != null) return inline;
    }
    for (final extension in extensions) {
      final inline = extension.buildSpan(context, span, style);
      if (inline != null) return inline;
    }
    return null;
  }

  /// Builds the fallback widget for [block].
  ///
  /// Without a fallback anywhere in the registry, an
  /// [EmbedBlock.unsupported] placeholder shows a muted label and anything
  /// else renders nothing.
  Widget buildFallback(TagflowBlockContext context, Block block) {
    final fallback = _findFallback();
    return fallback != null
        ? fallback(context, block)
        : defaultFallback(context, block);
  }

  Widget? _custom(TagflowBlockContext context, Block block) {
    if (block is EmbedBlock) {
      final embed = _embeds[block.type];
      if (embed != null) return embed(context, block);
    }
    for (final entry in _overrides.reversed) {
      if (entry.accepts(block)) return entry.build(context, block);
    }
    for (final extension in extensions) {
      final widget = extension._custom(context, block);
      if (widget != null) return widget;
    }
    return null;
  }

  TagflowBlockBuilder<Block>? _findFallback() {
    if (_fallback != null) return _fallback;
    for (final extension in extensions) {
      final fallback = extension._findFallback();
      if (fallback != null) return fallback;
    }
    return null;
  }

  TagflowRegistry _copy({
    List<TagflowRegistry>? extensions,
    List<_Override>? overrides,
    List<TagflowSpanBuilder>? spans,
    List<TagflowBlockDecorator>? decorators,
    Map<String, TagflowBlockBuilder<EmbedBlock>>? embeds,
    TagflowBlockBuilder<Block>? fallback,
  }) => TagflowRegistry._(
    extensions: List.unmodifiable(extensions ?? this.extensions),
    overrides: List.unmodifiable(overrides ?? _overrides),
    spans: List.unmodifiable(spans ?? _spans),
    decorators: List.unmodifiable(decorators ?? _decorators),
    embeds: Map.unmodifiable(embeds ?? _embeds),
    fallback: fallback ?? _fallback,
  );

  @core.override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is TagflowRegistry &&
          listEquals(other.extensions, extensions) &&
          listEquals(other._overrides, _overrides) &&
          listEquals(other._spans, _spans) &&
          listEquals(other._decorators, _decorators) &&
          mapEquals(other._embeds, _embeds) &&
          other._fallback == _fallback;

  @core.override
  int get hashCode => Object.hash(
    Object.hashAll(extensions),
    Object.hashAll(_overrides),
    Object.hashAll(_spans),
    Object.hashAll(_decorators),
    Object.hashAllUnordered(_embeds.keys),
    _fallback,
  );
}

@immutable
final class _Override<B extends Block> {
  const _Override(this.builder);

  final TagflowBlockBuilder<B> builder;

  bool accepts(Block block) => block is B;

  Widget build(TagflowBlockContext context, Block block) =>
      builder(context, block as B);

  @override
  bool operator ==(Object other) =>
      other is _Override<B> && other.builder == builder;

  @override
  int get hashCode => builder.hashCode;
}
