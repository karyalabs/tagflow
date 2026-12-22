import 'package:flutter/widgets.dart';
import 'package:tagflow/tagflow.dart' show ImageBlock;
import 'package:tagflow_flutter/src/block_context.dart';
import 'package:tagflow_flutter/src/theme.dart';

/// The built-in image: scaled down to fit the available width, rounded, and
/// shown as a muted box with its alt text until it loads or if it fails.
Widget buildImage(TagflowBlockContext context, ImageBlock image) {
  final alt = image.alt;
  final width = _positive(image.width);
  final height = _positive(image.height);
  // With both sides known the box keeps its aspect ratio before the image
  // loads, so the page does not jump when it arrives.
  final ratio = width != null && height != null ? width / height : null;

  Widget picture = Image(
    image: context.imageFor(image.url),
    width: ratio == null ? width : null,
    height: ratio == null ? height : null,
    fit: BoxFit.contain,
    excludeFromSemantics: true,
    frameBuilder: (_, child, frame, synchronous) =>
        frame == null && !synchronous
        ? _Placeholder(image: image, theme: context.theme, fill: ratio != null)
        : child,
    errorBuilder: (_, _, _) =>
        _Placeholder(image: image, theme: context.theme, fill: ratio != null),
  );
  if (ratio != null) picture = AspectRatio(aspectRatio: ratio, child: picture);
  picture = ClipRRect(borderRadius: _radius, child: picture);

  final onImage = context.onImage;
  final onTap = onImage == null ? null : () => onImage(image);
  if (onTap != null) {
    picture = GestureDetector(
      onTap: onTap,
      excludeFromSemantics: true,
      child: MouseRegion(cursor: SystemMouseCursors.click, child: picture),
    );
  }
  // The label sits outside the image so it holds while the placeholder
  // shows. An empty alt marks the image decorative and hides it, tap
  // included: it carries nothing a screen reader needs.
  return Align(
    alignment: AlignmentDirectional.centerStart,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width ?? double.infinity),
      child: alt.isEmpty
          ? ExcludeSemantics(child: picture)
          : Semantics(
              container: true,
              image: true,
              label: alt,
              onTap: onTap,
              child: picture,
            ),
    ),
  );
}

const _radius = BorderRadius.all(Radius.circular(6));

double? _positive(double? value) =>
    value != null && value.isFinite && value > 0 ? value : null;

/// The muted box that stands in for an image that is loading or failed.
class _Placeholder extends StatelessWidget {
  const _Placeholder({
    required this.image,
    required this.theme,
    required this.fill,
  });

  final ImageBlock image;
  final TagflowTheme theme;

  /// Whether to fill a box already sized by the image's aspect ratio.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final muted = theme.mutedStyle;
    final scaler = MediaQuery.textScalerOf(context);
    final alt = image.alt.isEmpty
        ? null
        : ExcludeSemantics(
            child: Text(
              image.alt,
              textAlign: TextAlign.center,
              textScaler: TextScaler.noScaling,
              style: muted.copyWith(
                fontSize: scaler.scale(muted.fontSize ?? 12),
              ),
            ),
          );
    final box = DecoratedBox(
      decoration: BoxDecoration(
        color: theme.codeBlockBackground,
        borderRadius: _radius,
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Center(widthFactor: 1, heightFactor: 1, child: alt),
      ),
    );
    if (fill) return SizedBox.expand(child: box);
    // Without a known aspect ratio, reserve a row of the available width,
    // or of the intended size where the block gives one.
    return LimitedBox(
      maxWidth: 240,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: double.infinity,
          minHeight: _positive(image.height) ?? 48,
          maxHeight: _positive(image.height) ?? double.infinity,
        ),
        child: box,
      ),
    );
  }
}
