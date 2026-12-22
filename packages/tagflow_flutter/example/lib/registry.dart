import 'package:flutter/widgets.dart';
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';
import 'package:tagflow_math/tagflow_math.dart';

/// What this app adds to the built-in blocks.
final appRegistry = const TagflowRegistry()
    .overrideSpans(_mention)
    .withEmbeds({'acme.chart@1': _chart})
    .extend(tagflowMath);

/// Links to `user:` show as a chip.
InlineSpan? _mention(TagflowBlockContext context, Span span, TextStyle style) {
  final user = span.link;
  if (user?.scheme != 'user') return null; // Text, as usual.
  final color = context.theme.linkStyle.color!;
  return WidgetSpan(
    alignment: PlaceholderAlignment.baseline,
    baseline: TextBaseline.alphabetic,
    child: GestureDetector(
      onTap: () => context.onLink?.call(user!),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7),
        decoration: ShapeDecoration(
          color: color.withValues(alpha: 0.12),
          shape: const StadiumBorder(),
        ),
        child: Text(
          span.text,
          style: style.copyWith(decoration: TextDecoration.none),
          textScaler: TextScaler.noScaling, // The style is scaled.
        ),
      ),
    ),
  );
}

/// An app's own block, drawn from the embed's JSON attributes.
Widget _chart(TagflowBlockContext context, EmbedBlock embed) {
  final values = (embed.attributes['values']! as List).cast<num>();
  final top = values.reduce((a, b) => a > b ? a : b);
  final theme = context.theme;
  return Semantics(
    label: '${embed.attributes['title']}: ${values.join(', ')}',
    excludeSemantics: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text('${embed.attributes['title']}', style: theme.mutedStyle),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 6,
          children: [
            for (final value in values)
              Expanded(
                child: Column(
                  spacing: 4,
                  children: [
                    Text('$value', style: theme.mutedStyle),
                    Container(
                      width: 28,
                      height: 88 * value / top,
                      decoration: BoxDecoration(
                        color: theme.linkStyle.color,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    ),
  );
}
