import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:tagflow/editing.dart';
import 'package:tagflow/tagflow.dart' show Mark;
import 'package:tagflow_flutter/src/markdown_controller.dart';
import 'package:tagflow_flutter/src/theme.dart';

/// A text field to write Markdown in, which looks like the page it becomes.
///
/// ```dart
/// final note = TagflowMarkdownController(text: '# Groceries\n\n- [ ] ');
///
/// TagflowMarkdownField(controller: note, onChanged: save)
/// ```
///
/// Enter goes on with a list or a quote, and ends it in an empty item. A URL
/// pasted over selected text makes that text a link. With a keyboard there
/// are the shortcuts people know, with Command on Apple platforms and
/// Control elsewhere:
///
/// | Keys | What they do |
/// | --- | --- |
/// | B, I, E | Bold, italic, code |
/// | Shift X | Strikethrough |
/// | K | Link |
/// | Z, Shift Z | Undo, redo |
/// | Tab, Shift Tab | Move list items in and out (without Command) |
///
/// For an app's own shortcuts, handle the keys in [focusNode], which gets
/// them first. For a toolbar, call [TagflowMarkdownController.edit], and wrap
/// it in a [TextFieldTapRegion] so that a tap on it leaves the field focused.
///
/// The look comes from the [TagflowTheme]. The cursor and the selection have
/// the colors of the [DefaultSelectionStyle].
class TagflowMarkdownField extends StatefulWidget {
  /// Creates a field for the text of [controller].
  const TagflowMarkdownField({
    required this.controller,
    this.focusNode,
    this.placeholder,
    this.onChanged,
    this.minLines,
    this.maxLines,
    this.expands = false,
    this.autofocus = false,
    this.readOnly = false,
    this.undoController,
    this.scrollController,
    this.scrollPhysics,
    this.inputFormatters = const [],
    this.selectionControls,
    this.contextMenuBuilder = _defaultContextMenu,
    super.key,
  });

  /// The text, which the app owns.
  final TagflowMarkdownController controller;

  /// The focus of the field, for an app that wants to move it.
  final FocusNode? focusNode;

  /// What the field shows while it is empty.
  final String? placeholder;

  /// Called with the text when the person changed it.
  final ValueChanged<String>? onChanged;

  /// The height of the field while its text is shorter, in lines.
  final int? minLines;

  /// The height in lines at which the text starts to scroll. Without one the
  /// field grows with its text.
  final int? maxLines;

  /// Whether the field fills the height it is given.
  final bool expands;

  /// Whether the field takes the focus when it appears.
  final bool autofocus;

  /// Whether the text can be selected but not changed.
  final bool readOnly;

  /// Undoes and redoes, for an app that has buttons for it. The keys work
  /// without one.
  final UndoHistoryController? undoController;

  /// Scrolls the text.
  final ScrollController? scrollController;

  /// How the text scrolls.
  final ScrollPhysics? scrollPhysics;

  /// Checks what is typed, for example to limit its length.
  final List<TextInputFormatter> inputFormatters;

  /// The handles of the selection on touch screens. The widgets library has
  /// none, so pass those of the app's design system, for example
  /// `materialTextSelectionHandleControls`.
  final TextSelectionControls? selectionControls;

  /// Builds the menu with Copy and Paste. By default that is the menu of the
  /// system on iOS, and none elsewhere.
  final EditableTextContextMenuBuilder? contextMenuBuilder;

  static Widget _defaultContextMenu(
    BuildContext context,
    EditableTextState field,
  ) => SystemContextMenu.isSupported(context)
      ? SystemContextMenu.editableText(editableTextState: field)
      : const SizedBox.shrink();

  @override
  State<TagflowMarkdownField> createState() => _TagflowMarkdownFieldState();
}

class _TagflowMarkdownFieldState extends State<TagflowMarkdownField>
    implements TextSelectionGestureDetectorBuilderDelegate {
  late final _gestures = TextSelectionGestureDetectorBuilder(delegate: this);
  FocusNode? _ownFocus;
  UndoHistoryController? _ownUndo;
  var _showsHandles = false;

  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  UndoHistoryController get _undo =>
      widget.undoController ?? (_ownUndo ??= UndoHistoryController());

  @override
  GlobalKey<EditableTextState> editableTextKey = GlobalKey();

  @override
  bool get forcePressEnabled => defaultTargetPlatform == TargetPlatform.iOS;

  @override
  bool get selectionEnabled => true;

  // Undo brings a text back through the formatters, which then must not take
  // it for typing.
  late final _typing = _MarkdownTyping(() => !_isUndoing);
  var _isUndoing = false;

  void _expectUndo() {
    _isUndoing = true;
    scheduleMicrotask(() => _isUndoing = false);
  }

  void _listen(UndoHistoryController undo) => undo
    ..onUndo.addListener(_expectUndo)
    ..onRedo.addListener(_expectUndo);

  void _unlisten(UndoHistoryController undo) => undo
    ..onUndo.removeListener(_expectUndo)
    ..onRedo.removeListener(_expectUndo);

  @override
  void initState() {
    super.initState();
    _listen(_undo);
  }

  @override
  void didUpdateWidget(TagflowMarkdownField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.undoController != oldWidget.undoController) {
      _unlisten(oldWidget.undoController ?? _ownUndo!);
      _listen(_undo);
    }
    // Another text has a history of its own. A new field starts one, and does
    // not get the last change of the old text either.
    if (widget.controller != oldWidget.controller) {
      editableTextKey = GlobalKey();
      if (_focus.hasFocus) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _write();
        });
      }
    }
  }

  @override
  void dispose() {
    _unlisten(_undo);
    _ownFocus?.dispose();
    _ownUndo?.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final value = widget.controller.value;
    // Keys belong to what is being composed, except on Android, where every
    // word is while it is typed.
    if (widget.readOnly ||
        value.isComposingRangeValid &&
            defaultTargetPlatform != TargetPlatform.android) {
      return KeyEventResult.ignored;
    }
    // On the web Flutter leaves undo to the browser, which knows only of what
    // was typed.
    final keyboard = HardwareKeyboard.instance;
    if (_undo.value.canUndo && _command(_z).accepts(event, keyboard)) {
      _undo.undo();
      return KeyEventResult.handled;
    }
    if (_undo.value.canRedo &&
        _command(_z, shift: true).accepts(event, keyboard)) {
      _undo.redo();
      return KeyEventResult.handled;
    }
    for (final MapEntry(key: keys, value: change) in _shortcuts().entries) {
      if (!keys.accepts(event, keyboard)) continue;
      final before = markdownSelectionOf(value);
      final after = change(before);
      if (after == before) {
        // Tab moves the focus where it has nothing to move in the text.
        return event.logicalKey == LogicalKeyboardKey.tab
            ? KeyEventResult.ignored
            : KeyEventResult.handled;
      }
      editableTextKey.currentState?.userUpdateTextEditingValue(
        valueOfMarkdown(after, like: value.selection),
        SelectionChangedCause.keyboard,
      );
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // As the text fields of Flutter do it.
  void _onSelection(TextSelection selection, SelectionChangedCause? cause) {
    final isTouch = switch (defaultTargetPlatform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.fuchsia => true,
      _ => false,
    };
    final showsHandles =
        _gestures.shouldShowSelectionToolbar &&
        _gestures.shouldShowSelectionHandles &&
        cause != SelectionChangedCause.keyboard &&
        widget.controller.text.isNotEmpty &&
        !(selection.isCollapsed &&
            (widget.readOnly || defaultTargetPlatform == TargetPlatform.iOS));
    if (showsHandles != _showsHandles) {
      setState(() => _showsHandles = showsHandles);
    }
    final field = editableTextKey.currentState;
    if (cause == SelectionChangedCause.longPress) {
      field?.bringIntoView(selection.extent);
    } else if (cause == SelectionChangedCause.drag && !isTouch) {
      field?.hideToolbar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = TagflowTheme.of(context);
    final selection = DefaultSelectionStyle.of(context);
    final isApple = _isApple;
    final field = ListenableBuilder(
      listenable: _focus,
      builder: (context, _) => EditableText(
        key: editableTextKey,
        controller: widget.controller,
        focusNode: _focus,
        undoController: _undo,
        style: theme.paragraphStyle,
        // Lines are as high as their text: a heading is not a paragraph.
        strutStyle: StrutStyle.disabled,
        minLines: widget.minLines,
        maxLines: widget.maxLines,
        expands: widget.expands,
        autofocus: widget.autofocus,
        readOnly: widget.readOnly,
        keyboardType: TextInputType.multiline,
        textCapitalization: TextCapitalization.sentences,
        // A keyboard that makes a dash of two hyphens breaks tables and
        // rules, and curly quotes break code.
        smartDashesType: SmartDashesType.disabled,
        smartQuotesType: SmartQuotesType.disabled,
        inputFormatters: [_typing, ...widget.inputFormatters],
        onChanged: widget.onChanged,
        onSelectionChanged: _onSelection,
        cursorColor: selection.cursorColor ?? theme.focusColor,
        backgroundCursorColor: theme.mutedStyle.color ?? theme.focusColor,
        cursorOpacityAnimates: isApple,
        cursorRadius: isApple ? const Radius.circular(2) : null,
        paintCursorAboveText: isApple,
        selectionColor: _focus.hasFocus
            ? selection.selectionColor ??
                  theme.focusColor.withValues(alpha: 0.25)
            : null,
        selectionControls: widget.selectionControls,
        showSelectionHandles: _showsHandles,
        contextMenuBuilder: widget.contextMenuBuilder,
        scrollController: widget.scrollController,
        scrollPhysics: widget.scrollPhysics,
        rendererIgnoresPointer: true,
      ),
    );
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: Actions(
        actions: {
          UndoTextIntent: _ExpectedAction<UndoTextIntent>(_expectUndo),
          RedoTextIntent: _ExpectedAction<RedoTextIntent>(_expectUndo),
        },
        // The field can be smaller than what is there to tap.
        child: TextFieldTapRegion(
          child: Semantics(
            onTap: widget.readOnly ? null : _write,
            onFocus: () => _focus.hasFocus ? _write() : _focus.requestFocus(),
            child: _gestures.buildGestureDetector(
              behavior: HitTestBehavior.translucent,
              child: RepaintBoundary(child: _withPlaceholder(field, theme)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _withPlaceholder(Widget field, TagflowTheme theme) {
    final placeholder = widget.placeholder;
    if (placeholder == null) return field;
    return Stack(
      fit: widget.expands ? StackFit.expand : StackFit.loose,
      children: [
        ValueListenableBuilder(
          valueListenable: widget.controller,
          builder: (_, value, _) => Text(
            value.text.isEmpty ? placeholder : '',
            maxLines: widget.maxLines,
            overflow: TextOverflow.ellipsis,
            style: theme.paragraphStyle.copyWith(color: theme.mutedStyle.color),
          ),
        ),
        field,
      ],
    );
  }

  /// Goes on with the text, or starts at its end.
  void _write() {
    if (widget.readOnly) return;
    final controller = widget.controller;
    if (!controller.selection.isValid) {
      controller.selection = TextSelection.collapsed(
        offset: controller.text.length,
      );
    }
    editableTextKey.currentState?.requestKeyboard();
  }
}

/// Tells the field of an undo, and leaves it to the action of the text field.
class _ExpectedAction<T extends Intent> extends Action<T> {
  _ExpectedAction(this.onInvoke);

  final VoidCallback onInvoke;

  @override
  Object? invoke(T intent) {
    onInvoke();
    return callingAction?.invoke(intent);
  }
}

bool get _isApple =>
    defaultTargetPlatform == TargetPlatform.iOS ||
    defaultTargetPlatform == TargetPlatform.macOS;

const _z = LogicalKeyboardKey.keyZ;

SingleActivator _command(LogicalKeyboardKey key, {bool shift = false}) =>
    SingleActivator(key, meta: _isApple, control: !_isApple, shift: shift);

Map<ShortcutActivator, MarkdownSelection Function(MarkdownSelection)>
_shortcuts() => {
  _command(LogicalKeyboardKey.keyB): (it) => it.toggle(Mark.strong),
  _command(LogicalKeyboardKey.keyI): (it) => it.toggle(Mark.emphasis),
  _command(LogicalKeyboardKey.keyE): (it) => it.toggle(Mark.code),
  _command(LogicalKeyboardKey.keyX, shift: true): (it) =>
      it.toggle(Mark.strikethrough),
  _command(LogicalKeyboardKey.keyK): (it) => it.link(),
  const SingleActivator(LogicalKeyboardKey.tab): (it) => it.indent(),
  const SingleActivator(LogicalKeyboardKey.tab, shift: true): (it) =>
      it.outdent(),
};

/// Turns an Enter into the next item of a list, and a URL pasted over text
/// into a link. A text field has no other place to hear of them: on a touch
/// keyboard they are no keys, but a new text.
class _MarkdownTyping extends TextInputFormatter {
  const _MarkdownTyping(this.isOn);

  final bool Function() isOn;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final TextEditingValue(:text, :selection) = newValue;
    if (!isOn() || newValue.isComposingRangeValid || !selection.isCollapsed) {
      return newValue;
    }
    // What was typed is between the start of what it replaced and the cursor.
    // That is the selection, or the word that a keyboard was working on, which
    // it may correct on Enter.
    final before = markdownSelectionOf(oldValue);
    final wasComposing = oldValue.isComposingRangeValid;
    final word = wasComposing
        ? oldValue.composing
        : TextRange(start: before.start, end: before.end);
    final start = math.min(word.start, before.start);
    final cursor = selection.baseOffset;
    final isTyped =
        cursor > start &&
        text.startsWith(oldValue.text.substring(0, start)) &&
        [
          before.end,
          word.end,
        ].any((end) => text.substring(cursor) == oldValue.text.substring(end));
    if (!isTyped) return newValue;
    final typed = text.substring(start, cursor);

    if (typed.indexOf('\n') == typed.length - 1 &&
        (typed.length == 1 || wasComposing)) {
      return valueOfMarkdown(
        MarkdownSelection(
          text.replaceRange(cursor - 1, cursor, ''),
          cursor - 1,
        ).newLine(),
      );
    }
    if (before.isCursor || typed.length == 1 || wasComposing) return newValue;
    return valueOfMarkdown(before.paste(typed));
  }
}
