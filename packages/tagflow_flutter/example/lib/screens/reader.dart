import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_example/samples.dart';
import 'package:tagflow_example/ui.dart';
import 'package:tagflow_kata/tagflow_kata.dart';

/// The stream screen's answer in a keyboard-driven reader. Toggled tasks
/// are written back to Markdown.
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({required this.onLink, required this.onNotice, super.key});

  final ValueChanged<Uri> onLink;
  final ValueChanged<String> onNotice;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  final _reader = DocumentReader(const MarkdownAdapter().parse(streamAnswer));

  @override
  void dispose() {
    _reader.dispose();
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
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // Outside the scroll view, so the hints stay while the reader
      // scrolls the active block into view.
      const Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 16,
          runSpacing: 8,
          children: [
            _Key('↑ ↓', 'blocks'),
            _Key('← →', 'links, tasks, copy'),
            _Key('Enter', 'activate'),
          ],
        ),
      ),
      Expanded(
        child: Screen(
          children: [
            Panel(
              child: TagflowReaderView(
                reader: _reader,
                onAction: _onAction,
                autofocus: true,
              ),
            ),
            const Hint(
              'Toggle a task, and the Markdown below is written back from '
              'the document by MarkdownWriter.',
            ),
            Source(const MarkdownWriter().write(_reader.document)),
          ],
        ),
      ),
    ],
  );
}

/// A keyboard key and what it does.
class _Key extends StatelessWidget {
  const _Key(this.keys, this.action);

  final String keys;
  final String action;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: palette.line),
            borderRadius: BorderRadius.circular(5),
            color: palette.surface,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            child: Text(keys, style: palette.mono.copyWith(fontSize: 13)),
          ),
        ),
        Hint(action),
      ],
    );
  }
}
