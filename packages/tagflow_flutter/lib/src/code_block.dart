import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:tagflow/code.dart'
    show BuiltInHighlighter, CodeToken, Highlighter;
import 'package:tagflow_flutter/src/theme.dart';

/// A block of code with a header that names its [language] and a copy
/// button, highlighted by [highlighter] in the colors of
/// [TagflowTheme.codeTheme].
///
/// This is what a `TagflowView` renders code blocks with. It is public so
/// a registry override can reuse it, for example to add a run button
/// beside it:
///
/// ```dart
/// registry.override<CodeBlock>(
///   (context, block) => TagflowCodeBlock(
///     code: block.text,
///     language: block.language,
///     highlighter: context.highlighter,
///     theme: context.theme,
///   ),
/// )
/// ```
///
/// Long lines scroll sideways rather than wrap, so code keeps its shape.
class TagflowCodeBlock extends StatefulWidget {
  /// Creates a code block showing [code].
  const TagflowCodeBlock({
    required this.code,
    this.language,
    this.highlighter = const BuiltInHighlighter(),
    this.theme,
    this.onCopy,
    super.key,
  });

  /// The code, with its line breaks.
  final String code;

  /// The language of [code], such as `dart`, shown in the header and
  /// passed to [highlighter]. Null when unknown.
  final String? language;

  /// Splits [code] into tokens to color, or null to show it plain.
  final Highlighter? highlighter;

  /// The tokens to render with. Defaults to [TagflowTheme.of].
  final TagflowTheme? theme;

  /// Called when the reader activates the copy button, in place of
  /// copying [code] to the clipboard. Null to copy to the clipboard.
  final VoidCallback? onCopy;

  @override
  State<TagflowCodeBlock> createState() => _CodeBlockState();
}

class _CodeBlockState extends State<TagflowCodeBlock> {
  List<CodeToken>? _tokens;

  @override
  void didUpdateWidget(TagflowCodeBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.code != widget.code ||
        oldWidget.language != widget.language ||
        oldWidget.highlighter != widget.highlighter) {
      _tokens = null;
    }
  }

  // Highlighting runs once per change of the code, not on every rebuild,
  // so a streamed answer only rehighlights the block that grew.
  List<CodeToken>? get _highlighted {
    final highlighter = widget.highlighter;
    if (highlighter == null) return null;
    return _tokens ??= highlighter.highlight(
      widget.code,
      language: widget.language,
    );
  }

  Future<void> _copy() async {
    final onCopy = widget.onCopy;
    if (onCopy != null) {
      onCopy();
    } else {
      await Clipboard.setData(ClipboardData(text: widget.code));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme ?? TagflowTheme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    TextStyle scaled(TextStyle style) => style.fontSize == null
        ? style
        : style.copyWith(fontSize: scaler.scale(style.fontSize!));
    final base = theme.codeBlockStyle;
    final codeTheme = theme.codeTheme;
    final tokens = _highlighted;
    final code = Text.rich(
      TextSpan(
        text: tokens == null ? widget.code : null,
        style: scaled(base.copyWith(fontSize: base.fontSize ?? 14)),
        children: [
          if (tokens != null)
            for (final token in tokens)
              TextSpan(
                text: token.text,
                style: switch (codeTheme.styleOf(token.kind)) {
                  final style? => scaled(style),
                  null => null,
                },
              ),
        ],
      ),
      softWrap: false,
      textScaler: TextScaler.noScaling,
    );
    final muted = scaled(theme.mutedStyle);
    final label = widget.language?.trim().split(RegExp(r'\s')).first ?? '';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.codeBlockBackground,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SelectionContainer.disabled(
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: muted,
                      textScaler: TextScaler.noScaling,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  _CopyButton(onCopy: _copy, style: muted),
                ],
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: code,
          ),
        ],
      ),
    );
  }
}

/// A text button that reads "Copy", then "Copied" for two seconds after
/// the reader activates it by pointer, keyboard or screen reader.
class _CopyButton extends StatefulWidget {
  const _CopyButton({required this.onCopy, required this.style});

  final Future<void> Function() onCopy;
  final TextStyle style;

  @override
  State<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<_CopyButton> {
  static const _confirmation = Duration(seconds: 2);

  Timer? _reset;
  var _copied = false;
  var _highlighted = false;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  Future<void> _activate() async {
    await widget.onCopy();
    if (!mounted) return;
    setState(() => _copied = true);
    _reset?.cancel();
    _reset = Timer(_confirmation, () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.style.color ?? const Color(0xFF59636E);
    return Semantics(
      container: true,
      button: true,
      label: 'Copy code',
      onTap: _activate,
      excludeSemantics: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => _activate(),
          ),
        },
        onShowFocusHighlight: (value) => setState(() => _highlighted = value),
        onShowHoverHighlight: (value) => setState(() => _highlighted = value),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _activate,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _highlighted ? color.withValues(alpha: 0.12) : null,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                _copied ? 'Copied' : 'Copy',
                style: widget.style,
                textScaler: TextScaler.noScaling,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
