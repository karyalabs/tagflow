import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_example/samples.dart';
import 'package:tagflow_example/ui.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';

/// A fake model answer, streamed token by token.
class StreamScreen extends StatefulWidget {
  const StreamScreen({required this.onLink, super.key});

  final ValueChanged<Uri> onLink;

  @override
  State<StreamScreen> createState() => _StreamScreenState();
}

class _StreamScreenState extends State<StreamScreen> {
  /// Words and the whitespace after them, roughly what a model sends.
  static final _tokens = RegExp(r'\S+\s*|\s+')
      .allMatches(streamAnswer)
      .map((match) => match[0]!)
      .toList();

  MarkdownStream _answer = MarkdownStream();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _play();
  }

  void _play() {
    _timer?.cancel();
    _answer.dispose();
    _answer = MarkdownStream();
    var next = 0;
    _timer = Timer.periodic(const Duration(milliseconds: 25), (timer) {
      if (next == _tokens.length) {
        timer.cancel();
        _answer.close();
      } else {
        _answer.add(_tokens[next++]);
      }
      setState(() {}); // Only for the caption; the view follows updates.
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _answer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final document = _answer.document;
    return Screen(
      children: [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: palette.accent,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Text(
                streamQuestion,
                style: TextStyle(color: palette.page),
              ),
            ),
          ),
        ),
        TagflowStreamView(
          // A new stream per replay, so the view starts from empty.
          key: ObjectKey(_answer),
          updates: _answer.updates,
          initial: document,
          onLink: widget.onLink,
        ),
        Row(
          spacing: 12,
          children: [
            Button(
              label: _answer.isClosed ? 'Replay' : 'Restart',
              onTap: () => setState(_play),
            ),
            Expanded(
              child: Hint(
                '${_answer.isClosed ? 'Done' : 'Streaming'}: revision '
                '${document.revision}, ${document.blocks.length} blocks',
              ),
            ),
          ],
        ),
      ],
    );
  }
}
