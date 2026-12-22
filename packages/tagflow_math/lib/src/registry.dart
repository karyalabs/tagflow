import 'package:flutter/widgets.dart';
import 'package:tagflow/tagflow.dart' show Mark, MathBlock, Span;
import 'package:tagflow_flutter/tagflow_flutter.dart';
import 'package:tagflow_math/src/render/tagflow_math.dart';

/// Typesets the math of tagflow documents: every `MathBlock`, and every
/// span with the math mark on the baseline of the text around it.
///
/// Register it once for the whole app:
///
/// ```dart
/// TagflowScope(registry: tagflowMath, child: const MyApp())
/// ```
///
/// or for one view, beneath the view's own builders:
///
/// ```dart
/// TagflowView(document: document, registry: myRegistry.extend(tagflowMath))
/// ```
final TagflowRegistry tagflowMath = const TagflowRegistry()
    .override<MathBlock>(_block)
    .overrideSpans(_span);

Widget _block(TagflowBlockContext context, MathBlock block) =>
    TagflowMath(block.tex, display: true, style: context.theme.paragraphStyle);

InlineSpan? _span(TagflowBlockContext context, Span span, TextStyle style) =>
    span.marks.contains(Mark.math)
    ? TagflowMath.span(span.text, style: style)
    : null;
