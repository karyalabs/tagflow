/// The few widgets the example needs, built on the widgets library alone.
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:tagflow/code.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';

/// Whether two panes fit side by side.
bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 900;

/// Carries the color behind the content, the one color a [TagflowTheme]
/// leaves to the app.
class PageColor extends InheritedWidget {
  const PageColor({required this.color, required super.child, super.key});

  final Color color;

  @override
  bool updateShouldNotify(PageColor oldWidget) => color != oldWidget.color;
}

/// The colors of the app around the content, taken from the same theme so
/// the two always match.
class AppColors {
  AppColors.of(BuildContext context)
    : this._(
        TagflowTheme.of(context),
        context.dependOnInheritedWidgetOfExactType<PageColor>()!.color,
      );

  AppColors._(TagflowTheme theme, this.page)
    : wash = theme.codeBlockBackground,
      line = theme.dividerColor,
      ink = theme.paragraphStyle.color!,
      muted = theme.mutedStyle.color!,
      accent = theme.linkStyle.color!;

  final Color page;
  final Color wash;
  final Color line;
  final Color ink;
  final Color muted;
  final Color accent;
}

/// Makes [child] a button for pointer, keyboard and screen readers, with a
/// ring while it has keyboard focus.
class Tap extends StatefulWidget {
  const Tap({
    required this.label,
    required this.onTap,
    required this.child,
    this.selected,
    super.key,
  });

  final String label;
  final VoidCallback onTap;
  final bool? selected;
  final Widget child;

  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: widget.selected,
    label: widget.label,
    onTap: widget.onTap,
    excludeSemantics: true,
    child: FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      // Only when a key moved the focus here. On the web the first click
      // also focuses the first button, which needs no ring.
      onShowFocusHighlight: (focused) => setState(
        () => _focused =
            focused && HardwareKeyboard.instance.logicalKeysPressed.isNotEmpty,
      ),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onTap(),
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: AppColors.of(context).accent,
              width: 2,
              style: _focused ? BorderStyle.solid : BorderStyle.none,
            ),
          ),
          child: widget.child,
        ),
      ),
    ),
  );
}

/// The app's sections, the selected one underlined.
class Tabs<T> extends StatelessWidget {
  const Tabs({
    required this.options,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final wide = isWide(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final MapEntry(:key, :value) in options.entries)
          // A phone shares its whole width between the tabs.
          Flexible(
            fit: wide ? FlexFit.loose : FlexFit.tight,
            child: Tap(
              label: value,
              selected: key == selected,
              onTap: () => onChanged(key),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      width: 2,
                      color: key == selected ? colors.accent : colors.page,
                    ),
                  ),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: wide ? 14 : 4),
                  child: Center(
                    widthFactor: wide ? 1 : null,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        value,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: key == selected ? colors.ink : colors.muted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A row of mutually exclusive choices.
class Segmented<T> extends StatelessWidget {
  const Segmented({
    required this.options,
    required this.selected,
    required this.onChanged,
    this.fontOf,
    super.key,
  });

  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onChanged;

  /// The font family of a choice, or null for the app's own.
  final String Function(T option)? fontOf;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: colors.wash,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final MapEntry(:key, :value) in options.entries)
            Tap(
              label: value,
              selected: key == selected,
              onTap: () => onChanged(key),
              child: Container(
                height: 28,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: key == selected ? colors.page : null,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  value,
                  style: TextStyle(
                    fontFamily: fontOf?.call(key),
                    fontSize: 13,
                    color: key == selected ? colors.ink : colors.muted,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A small text button.
class Button extends StatelessWidget {
  const Button({required this.label, required this.onTap, super.key});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Tap(
      label: label,
      onTap: onTap,
      child: Container(
        height: 32,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          border: Border.all(color: colors.line),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(label, style: const TextStyle(fontSize: 13)),
      ),
    );
  }
}

/// Switches between light and dark.
class BrightnessButton extends StatelessWidget {
  const BrightnessButton({required this.onTap, super.key});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tap(
    label: 'Switch between light and dark',
    onTap: onTap,
    child: SizedBox.square(
      dimension: 32,
      child: CustomPaint(painter: _HalfDisc(AppColors.of(context).ink)),
    ),
  );
}

class _HalfDisc extends CustomPainter {
  const _HalfDisc(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final disc = Rect.fromCircle(center: size.center(Offset.zero), radius: 7);
    canvas
      ..drawArc(disc, -1.5708, 3.1416, true, Paint()..color = color)
      ..drawOval(
        disc,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
  }

  @override
  bool shouldRepaint(_HalfDisc oldDelegate) => oldDelegate.color != color;
}

/// A strip of controls across the app or a pane, 48 pixels tall.
class Bar extends StatelessWidget {
  const Bar({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.3, // Its height is fixed. The content scales freely.
    child: Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(children: children),
    ),
  );
}

/// What goes in beside what comes out, or above it on a phone.
class SplitView extends StatelessWidget {
  const SplitView({required this.source, required this.result, super.key});

  final Widget source;
  final Widget result;

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final line = BorderSide(color: AppColors.of(context).line);
    return Flex(
      direction: wide ? Axis.horizontal : Axis.vertical,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 2,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: wide ? Border(right: line) : Border(bottom: line),
            ),
            child: source,
          ),
        ),
        Expanded(flex: 3, child: result),
      ],
    );
  }
}

/// A titled part of a screen.
class Pane extends StatelessWidget {
  const Pane({
    required this.title,
    required this.child,
    this.trailing,
    super.key,
  });

  final String title;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Bar(
        children: [
          Expanded(
            child: Text(
              title,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: AppColors.of(context).muted,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
      Expanded(child: child),
    ],
  );
}

/// The space around the content of a pane [width] wide, which keeps lines
/// to a readable length.
EdgeInsets pagePadding(double width) {
  const measure = 640.0;
  final side = (width - measure) / 2;
  return EdgeInsets.fromLTRB(
    side < 16 ? 16 : side,
    8,
    side < 16 ? 16 : side,
    48,
  );
}

/// A scrolling page of content.
class ScrollingPage extends StatelessWidget {
  const ScrollingPage({required this.child, this.controller, super.key});

  final ScrollController? controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      controller: controller,
      padding: pagePadding(constraints.maxWidth),
      child: child,
    ),
  );
}

/// The style of source text in the app, whatever the look.
TextStyle sourceStyle(BuildContext context) =>
    TagflowTheme.of(context).codeBlockStyle.copyWith(fontSize: 13, height: 1.6);

/// [text] as spans in the colors of the theme, with the highlighter that
/// tagflow's own code blocks use.
TextSpan highlight(BuildContext context, String text, String language) {
  final theme = TagflowTheme.of(context);
  return TextSpan(
    style: sourceStyle(context),
    children: [
      for (final token in const BuiltInHighlighter().highlight(
        text,
        language: language,
      ))
        TextSpan(text: token.text, style: theme.codeTheme.styleOf(token.kind)),
    ],
  );
}

/// Scrolling source text. Lines wrap when [wrap] is true, as suits prose,
/// and scroll sideways otherwise.
class Source extends StatelessWidget {
  const Source(
    this.text, {
    required this.language,
    this.wrap = true,
    this.controller,
    super.key,
  });

  final String text;
  final String language;
  final bool wrap;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final code = Text.rich(
      highlight(context, text.trimRight(), language),
      softWrap: wrap,
    );
    return SingleChildScrollView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      child: wrap
          ? code
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: code,
            ),
    );
  }
}

/// Keeps the scroll view [builder] makes at its end while the content
/// grows, until the reader scrolls away from it.
class FollowEnd extends StatefulWidget {
  const FollowEnd({required this.builder, super.key});

  final Widget Function(ScrollController controller) builder;

  @override
  State<FollowEnd> createState() => _FollowEndState();
}

class _FollowEndState extends State<FollowEnd> {
  final _controller = ScrollController();
  bool _following = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification is UserScrollNotification ||
        notification is ScrollEndNotification) {
      _following = notification.metrics.extentAfter < 24;
    }
    return false;
  }

  bool _onGrowth(ScrollMetricsNotification notification) {
    if (_following && notification.depth == 0) {
      _controller.jumpTo(notification.metrics.maxScrollExtent);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: _onGrowth,
        child: NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: widget.builder(_controller),
        ),
      );
}

/// A short message over the content.
class Toast extends StatelessWidget {
  const Toast(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: colors.ink,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(message, style: TextStyle(color: colors.page)),
      ),
    );
  }
}
