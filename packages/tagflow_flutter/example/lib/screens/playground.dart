import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_example/samples.dart';
import 'package:tagflow_example/ui.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';

/// Markdown in, document out: edit the text and the view follows.
class PlaygroundScreen extends StatefulWidget {
  const PlaygroundScreen({required this.onLink, super.key});

  final ValueChanged<Uri> onLink;

  @override
  State<PlaygroundScreen> createState() => _PlaygroundScreenState();
}

enum _Output { rendered, json }

class _PlaygroundScreenState extends State<PlaygroundScreen> {
  final _markdown = TextEditingController(text: playgroundMarkdown);
  final _focus = FocusNode();
  late TagflowDocument _document = _parse();
  _Output _output = _Output.rendered;

  TagflowDocument _parse() => const MarkdownAdapter().parse(_markdown.text);

  @override
  void dispose() {
    _markdown.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Screen(
      children: [
        Panel(
          caption: 'Markdown',
          child: SizedBox(
            height: 220,
            child: EditableText(
              controller: _markdown,
              focusNode: _focus,
              style: palette.mono,
              cursorColor: palette.accent,
              backgroundCursorColor: palette.muted,
              selectionColor: palette.accent.withValues(alpha: 0.25),
              maxLines: null,
              keyboardType: TextInputType.multiline,
              onChanged: (_) => setState(() => _document = _parse()),
            ),
          ),
        ),
        Row(
          spacing: 12,
          children: [
            Segmented<_Output>(
              options: const {
                _Output.rendered: 'Rendered',
                _Output.json: 'JSON',
              },
              selected: _output,
              onChanged: (output) => setState(() => _output = output),
            ),
            Expanded(
              child: Hint(
                '${_document.allBlocks.length} blocks, '
                'one TagflowDocument',
              ),
            ),
          ],
        ),
        switch (_output) {
          _Output.rendered => Panel(
            child: TagflowView(
              document: _document,
              onLink: widget.onLink,
              selectable: true,
            ),
          ),
          _Output.json => Source(
            const JsonEncoder.withIndent('  ')
                .convert(TagflowJson.encodeDocument(_document)),
          ),
        },
      ],
    );
  }
}
