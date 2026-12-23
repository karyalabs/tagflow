import 'package:flutter/widgets.dart';
import 'package:tagflow/tagflow.dart' show CodeBlock, ImageBlock, ListItem;
import 'package:tagflow_flutter/src/registry.dart';
import 'package:tagflow_flutter/src/scope.dart';
import 'package:tagflow_flutter/src/theme.dart';

/// What a view reports to the app.
@immutable
final class ViewCallbacks {
  /// Creates callbacks; the ones left out make that content not
  /// interactive.
  const ViewCallbacks({
    this.onLink,
    this.onTask,
    this.onImage,
    this.onCopyCode,
  });

  /// The link callback.
  final ValueChanged<Uri>? onLink;

  /// The task callback.
  final ValueChanged<ListItem>? onTask;

  /// The image tap callback.
  final ValueChanged<ImageBlock>? onImage;

  /// The code copy callback.
  final ValueChanged<CodeBlock>? onCopyCode;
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

  /// The app-wide settings.
  final TagflowSettings settings;

  /// The registry blocks render through.
  final TagflowRegistry registry;

  /// The resolved theme.
  final TagflowTheme theme;

  /// See [ViewCallbacks.onLink].
  final ValueChanged<Uri>? onLink;

  /// See [ViewCallbacks.onTask].
  final ValueChanged<ListItem>? onTask;

  /// See [ViewCallbacks.onImage].
  final ValueChanged<ImageBlock>? onImage;

  /// See [ViewCallbacks.onCopyCode].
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

/// Builds a view with the [ViewScope] that its own settings and the
/// `TagflowScope`s above it make.
class ViewScopeBuilder extends StatefulWidget {
  /// Creates a builder; [registry] and [theme] go ahead of the ambient
  /// ones.
  const ViewScopeBuilder({
    required this.registry,
    required this.theme,
    required this.callbacks,
    required this.builder,
    super.key,
  });

  /// The view's own registry.
  final TagflowRegistry? registry;

  /// The view's own theme.
  final TagflowTheme? theme;

  /// The view's callbacks.
  final ViewCallbacks callbacks;

  /// Builds the view.
  final Widget Function(BuildContext context, ViewScope scope) builder;

  @override
  State<ViewScopeBuilder> createState() => _ViewScopeBuilderState();
}

class _ViewScopeBuilderState extends State<ViewScopeBuilder> {
  // Blocks hold on to these methods and never to the callbacks themselves,
  // so a callback written inline, which is a new object on every build of
  // the app, does not rebuild a single block and is never stale either.
  void _onLink(Uri url) => widget.callbacks.onLink?.call(url);

  void _onTask(ListItem item) => widget.callbacks.onTask?.call(item);

  void _onImage(ImageBlock image) => widget.callbacks.onImage?.call(image);

  void _onCopyCode(CodeBlock code) => widget.callbacks.onCopyCode?.call(code);

  @override
  Widget build(BuildContext context) {
    final settings = TagflowSettings.of(context);
    final callbacks = widget.callbacks;
    return widget.builder(
      context,
      ViewScope._(
        settings: settings,
        registry:
            widget.registry?.extend(settings.registry) ?? settings.registry,
        theme: widget.theme ?? TagflowTheme.of(context),
        onLink: callbacks.onLink == null ? null : _onLink,
        onTask: callbacks.onTask == null ? null : _onTask,
        onImage: callbacks.onImage == null ? null : _onImage,
        onCopyCode: callbacks.onCopyCode == null ? null : _onCopyCode,
      ),
    );
  }
}
