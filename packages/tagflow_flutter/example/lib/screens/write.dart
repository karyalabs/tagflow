import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:tagflow/editing.dart';
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_example/samples.dart';
import 'package:tagflow_example/ui.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';

/// Markdown in, document out: edit the text and the view follows, check a
/// task and the text follows.
class WriteScreen extends StatefulWidget {
  const WriteScreen({required this.onLink, super.key});

  final ValueChanged<Uri> onLink;

  @override
  State<WriteScreen> createState() => _WriteScreenState();
}

enum _Output { page, json }

// What the buttons above the text show and do.
final _edits = <String, MarkdownSelection Function(MarkdownSelection)>{
  'Bold': (it) => it.toggle(Mark.strong),
  'Italic': (it) => it.toggle(Mark.emphasis),
  'Code': (it) => it.toggle(Mark.code),
  'Link': (it) => it.link(),
  'Heading': (it) => it.toggleHeading(2),
  'List': (it) => it.toggleBullets(),
  'Tasks': (it) => it.toggleTasks(),
  'Quote': (it) => it.toggleQuote(),
};

class _WriteScreenState extends State<WriteScreen> {
  // Mentions are links to `user:`, which the default policy drops.
  static const _adapter = MarkdownAdapter(
    policy: ContentPolicy(allowedSchemes: {'http', 'https', 'mailto', 'user'}),
  );

  final _markdown = TagflowMarkdownController(text: playgroundMarkdown);
  late var _file = MarkdownFile.parse(_markdown.text, adapter: _adapter);
  _Output _output = _Output.page;

  // Every change comes by here: typing, the buttons, and undo.
  void _read() {
    if (_markdown.text == _file.text) return;
    setState(
      () => _file = MarkdownFile.parse(_markdown.text, adapter: _adapter),
    );
  }

  @override
  void initState() {
    super.initState();
    _markdown.addListener(_read);
  }

  // Only the box in the text changes, so the cursor stays where it is.
  void _toggle(ListItem task) => setState(() {
    _file = _file.update((e) => e.toggleTask(task.id));
    _markdown.value = _markdown.value.copyWith(text: _file.text);
  });

  @override
  void dispose() {
    _markdown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final document = _file.document;
    return SplitView(
      source: Pane(
        title: 'Markdown, yours to edit',
        child: Column(
          children: [
            _Toolbar(onEdit: _markdown.edit),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TagflowMarkdownField(
                  controller: _markdown,
                  placeholder: 'Write something',
                  expands: true,
                ),
              ),
            ),
          ],
        ),
      ),
      result: Pane(
        title: 'One TagflowDocument, blocks: ${document.allBlocks.length}',
        trailing: Segmented<_Output>(
          options: const {_Output.page: 'Page', _Output.json: 'JSON'},
          selected: _output,
          onChanged: (output) => setState(() => _output = output),
        ),
        child: switch (_output) {
          _Output.page => ScrollingPage(
            child: TagflowView(
              document: document,
              onLink: widget.onLink,
              onTask: _toggle,
              selectable: true,
            ),
          ),
          _Output.json => Source(
            const JsonEncoder.withIndent('  ')
                .convert(TagflowJson.encodeDocument(document)),
            language: 'json',
          ),
        },
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({required this.onEdit});

  final ValueChanged<MarkdownSelection Function(MarkdownSelection)> onEdit;

  @override
  Widget build(BuildContext context) => TextFieldTapRegion(
    child: ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Row(
          spacing: 8,
          children: [
            for (final MapEntry(key: label, value: edit) in _edits.entries)
              Button(label: label, onTap: () => onEdit(edit)),
          ],
        ),
      ),
    ),
  );
}
