import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_example/samples.dart';
import 'package:tagflow_example/ui.dart';
import 'package:tagflow_kata/tagflow_kata.dart';

/// A document in a keyboard-driven reader. Checked tasks are written back
/// to Markdown.
class KeysScreen extends StatefulWidget {
  const KeysScreen({required this.onLink, required this.onNotice, super.key});

  final ValueChanged<Uri> onLink;
  final ValueChanged<String> onNotice;

  @override
  State<KeysScreen> createState() => _KeysScreenState();
}

class _KeysScreenState extends State<KeysScreen> {
  final _reader = DocumentReader(const MarkdownAdapter().parse(readerMarkdown));
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    // Rather than autofocus, which leaves the focus on the tab that opened
    // this screen.
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _reader.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onAction(TagflowAction action) {
    switch (action) {
      case OpenLink(:final url):
        widget.onLink(url);
      case CopyText(:final text):
        unawaited(Clipboard.setData(ClipboardData(text: text)));
        widget.onNotice('Copied ${text.length} characters');
      case ChangeDocument(:final patch):
        if (_reader.document.apply(patch).value case final next?) {
          setState(() => _reader.update(next));
        }
      case ToggleDisclosure():
        break; // The reader already tracks it.
    }
  }

  @override
  Widget build(BuildContext context) => SplitView(
    source: Pane(
      title: 'Written back by MarkdownWriter',
      child: Source(
        const MarkdownWriter().write(_reader.document),
        language: 'markdown',
      ),
    ),
    result: Pane(
      title: '↑ ↓ blocks  ·  ← → links and tasks  ·  Enter to act',
      child: ScrollingPage(
        child: TagflowReaderView(
          reader: _reader,
          onAction: _onAction,
          focusNode: _focus,
        ),
      ),
    ),
  );
}
