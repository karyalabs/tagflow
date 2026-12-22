import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:tagflow/code.dart' show CodeToken, Highlighter;
import 'package:tagflow_flutter/src/scope.dart';
import 'package:tagflow_flutter/src/strings.dart';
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
    this.highlighter,
    this.theme,
    this.onCopy,
    super.key,
  });

  /// The code, with its line breaks.
  final String code;

  /// The language of [code], such as `dart`, shown in the header and
  /// passed to [highlighter]. Null when unknown.
  final String? language;

  /// Splits [code] into tokens to color. Defaults to the one of the
  /// `TagflowScope` above.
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
  Highlighter? _highlighter;
  List<CodeToken>? _tokens;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _useHighlighter();
  }

  @override
  void didUpdateWidget(TagflowCodeBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.code != widget.code ||
        oldWidget.language != widget.language) {
      _tokens = null;
    }
    _useHighlighter();
  }

  void _useHighlighter() {
    final next = widget.highlighter ?? TagflowSettings.of(context).highlighter;
    if (next == _highlighter) return;
    _highlighter = next;
    _tokens = null;
  }

  // Highlighting runs once per change of the code, not on every rebuild,
  // so a streamed answer only rehighlights the block that grew.
  List<CodeToken> get _highlighted => _tokens ??= _highlighter!.highlight(
    widget.code,
    language: widget.language,
  );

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
    final code = Text.rich(
      TextSpan(
        style: scaled(base.copyWith(fontSize: base.fontSize ?? 14)),
        children: [
          for (final token in _highlighted)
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
                  _CopyButton(
                    onCopy: _copy,
                    strings: TagflowSettings.of(context).strings,
                    style: muted,
                  ),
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
  const _CopyButton({
    required this.onCopy,
    required this.strings,
    required this.style,
  });

  final Future<void> Function() onCopy;
  final TagflowStrings strings;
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
    // The button keeps its label, so a screen reader needs to be told.
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        widget.strings.copied,
        Directionality.of(context),
      ),
    );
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
      label: widget.strings.copyCode,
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
                _copied ? widget.strings.copied : widget.strings.copy,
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
