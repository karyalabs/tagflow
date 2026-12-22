/// The few widgets the example needs, built on the widgets library alone.
library;

import 'package:flutter/widgets.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';

/// The app's colors, taken from the ambient [TagflowTheme] plus a page and
/// surface color.
class Palette {
  Palette.of(BuildContext context)
    : this._(
        TagflowTheme.of(context),
        MediaQuery.platformBrightnessOf(context) == Brightness.dark,
      );

  Palette._(TagflowTheme theme, this.dark)
    : page = dark ? const Color(0xFF0D1117) : const Color(0xFFFFFFFF),
      surface = theme.codeBlockBackground,
      line = theme.dividerColor,
      ink = theme.paragraphStyle.color!,
      muted = theme.mutedStyle.color!,
      accent = theme.linkStyle.color!,
      mono = theme.codeBlockStyle;

  final bool dark;
  final Color page;
  final Color surface;
  final Color line;
  final Color ink;
  final Color muted;
  final Color accent;
  final TextStyle mono;
}

/// A row of mutually exclusive choices, like a segmented control.
class Segmented<T> extends StatelessWidget {
  const Segmented({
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
    final palette = Palette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final MapEntry(:key, :value) in options.entries)
              _Segment(
                label: value,
                selected: key == selected,
                onTap: () => onChanged(key),
              ),
          ],
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Tap(
      label: label,
      selected: selected,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? palette.page : null,
          borderRadius: BorderRadius.circular(7),
          boxShadow: selected
              ? const [BoxShadow(color: Color(0x22000000), blurRadius: 3)]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? palette.ink : palette.muted,
          ),
        ),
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
    final palette = Palette.of(context);
    return Tap(
      label: label,
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: palette.line),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(label, style: TextStyle(color: palette.ink)),
        ),
      ),
    );
  }
}

/// Makes [child] a focusable, tappable button for pointer, keyboard and
/// screen readers.
class Tap extends StatelessWidget {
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
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    excludeSemantics: true,
    child: FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            onTap();
            return null;
          },
        ),
      },
      child: GestureDetector(onTap: onTap, child: child),
    ),
  );
}

/// A rounded, outlined area with an optional caption above it.
class Panel extends StatelessWidget {
  const Panel({required this.child, this.caption, super.key});

  final String? caption;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (caption case final caption?)
          Padding(
            padding: const EdgeInsets.only(bottom: 6, left: 2),
            child: Text(
              caption.toUpperCase(),
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 0.8,
                fontWeight: FontWeight.w600,
                color: palette.muted,
              ),
            ),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: palette.line),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(padding: const EdgeInsets.all(16), child: child),
        ),
      ],
    );
  }
}

/// A scrolling page with a readable maximum width.
class Screen extends StatelessWidget {
  const Screen({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: children,
        ),
      ),
    ),
  );
}

/// Monospace source text, such as Markdown, HTML or JSON.
class Source extends StatelessWidget {
  const Source(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(12),
        child: Text(text.trimRight(), style: palette.mono),
      ),
    );
  }
}

/// A muted line of explanation.
class Hint extends StatelessWidget {
  const Hint(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(fontSize: 13, color: Palette.of(context).muted),
  );
}
