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
  int _sent = 0;

  @override
  void initState() {
    super.initState();
    _play();
  }

  void _play() {
    _timer?.cancel();
    _answer.dispose();
    _answer = MarkdownStream();
    _sent = 0;
    _timer = Timer.periodic(const Duration(milliseconds: 40), (timer) {
      if (_sent == _tokens.length) {
        timer.cancel();
        _answer.close();
      } else {
        _answer.add(_tokens[_sent++]);
      }
      setState(() {}); // Only for the left pane; the view follows updates.
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _answer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SplitView(
    source: Pane(
      title: 'What the model sends: $_sent of ${_tokens.length} tokens',
      child: FollowEnd(
        builder: (controller) => Source(
          _tokens.take(_sent).join(),
          language: 'markdown',
          controller: controller,
        ),
      ),
    ),
    result: Pane(
      title: 'What the reader sees',
      trailing: Button(
        label: _answer.isClosed ? 'Replay' : 'Restart',
        onTap: () => setState(_play),
      ),
      child: FollowEnd(
        // A new stream per replay, so the view starts from empty.
        key: ObjectKey(_answer),
        builder: (controller) => ScrollingPage(
          controller: controller,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 20,
            children: [
              const _Question(streamQuestion),
              TagflowStreamView(
                updates: _answer.updates,
                initial: _answer.document,
                onLink: widget.onLink,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Question extends StatelessWidget {
  const _Question(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerEnd,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.of(context).wash,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(text, style: TagflowTheme.of(context).paragraphStyle),
    ),
  );
}
