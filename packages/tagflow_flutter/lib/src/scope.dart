import 'package:flutter/widgets.dart';
import 'package:tagflow/code.dart' show BuiltInHighlighter, Highlighter;
import 'package:tagflow_flutter/src/block_context.dart';
import 'package:tagflow_flutter/src/registry.dart';
import 'package:tagflow_flutter/src/strings.dart';
import 'package:tagflow_flutter/src/theme.dart';
import 'package:tagflow_flutter/src/view.dart';

/// Sets how every tagflow view below it renders, so an app decides once:
///
/// ```dart
/// TagflowScope(
///   theme: TagflowTheme.from(palette: TagflowPalette.dark),
///   registry: tagflowMath, // from package:tagflow_math
///   imageResolver: (url) => CachedNetworkImageProvider('$url'),
///   child: const MyApp(),
/// )
/// ```
///
/// Everything is optional. What a scope leaves out comes from the scope
/// above it, or from the defaults. What differs from view to view, such as
/// [TagflowView.onLink], stays on the view.
class TagflowScope extends StatelessWidget {
  /// Creates a scope around [child].
  const TagflowScope({
    required this.child,
    this.theme,
    this.registry,
    this.highlighter,
    this.imageResolver,
    this.strings,
    super.key,
  });

  /// The tokens views render with.
  final TagflowTheme? theme;

  /// Decides which widget renders each block and span. It is consulted
  /// after a view's own registry and before the one of an outer scope.
  final TagflowRegistry? registry;

  /// Colors code blocks. The default is [BuiltInHighlighter]; pass a
  /// `PlainHighlighter` to turn highlighting off.
  final Highlighter? highlighter;

  /// Turns image URLs into the providers that load them, for example to
  /// use an app's image cache or to load assets. The default is
  /// [NetworkImage].
  final TagflowImageResolver? imageResolver;

  /// The words tagflow puts on screen. The default is English.
  final TagflowStrings? strings;

  /// The widgets this scope covers.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final outer = TagflowSettings.of(context);
    final registry = this.registry;
    return InheritedTagflowSettings(
      settings: TagflowSettings(
        theme: theme ?? outer.theme,
        registry: registry == null
            ? outer.registry
            : registry.extend(outer.registry),
        highlighter: highlighter ?? outer.highlighter,
        imageResolver: imageResolver ?? outer.imageResolver,
        strings: strings ?? outer.strings,
      ),
      child: child,
    );
  }
}

/// The resolved settings of the scopes above a widget.
@immutable
final class TagflowSettings {
  /// Creates settings; the defaults are those without any scope.
  const TagflowSettings({
    this.theme,
    this.registry = const TagflowRegistry(),
    this.highlighter = const BuiltInHighlighter(),
    this.imageResolver = _network,
    this.strings = const TagflowStrings(),
  });

  /// The settings for widgets below [context].
  factory TagflowSettings.of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<InheritedTagflowSettings>()
          ?.settings ??
      const TagflowSettings();

  static ImageProvider _network(Uri url) => NetworkImage(url.toString());

  /// The theme, or null when no scope sets one.
  final TagflowTheme? theme;

  /// The registries of every scope, innermost first.
  final TagflowRegistry registry;

  /// The code highlighter.
  final Highlighter highlighter;

  /// Turns image URLs into providers.
  final TagflowImageResolver imageResolver;

  /// The words tagflow puts on screen.
  final TagflowStrings strings;

  @override
  bool operator ==(Object other) =>
      other is TagflowSettings &&
      other.theme == theme &&
      other.registry == registry &&
      other.highlighter == highlighter &&
      other.imageResolver == imageResolver &&
      other.strings == strings;

  @override
  int get hashCode =>
      Object.hash(theme, registry, highlighter, imageResolver, strings);
}

/// Carries [settings] down the tree.
class InheritedTagflowSettings extends InheritedWidget {
  /// Provides [settings] to [child].
  const InheritedTagflowSettings({
    required this.settings,
    required super.child,
    super.key,
  });

  /// The settings below this widget.
  final TagflowSettings settings;

  @override
  bool updateShouldNotify(InheritedTagflowSettings oldWidget) =>
      settings != oldWidget.settings;
}
