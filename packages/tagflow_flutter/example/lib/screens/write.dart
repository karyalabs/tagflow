import 'dart:convert';

import 'package:flutter/widgets.dart';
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

class _WriteScreenState extends State<WriteScreen> {
  // Mentions are links to `user:`, which the default policy drops.
  static const _adapter = MarkdownAdapter(
    policy: ContentPolicy(allowedSchemes: {'http', 'https', 'mailto', 'user'}),
  );

  final _markdown = _MarkdownController(text: playgroundMarkdown);
  final _focus = FocusNode();
  late TagflowDocument _document = _adapter.parse(_markdown.text);
  _Output _output = _Output.page;

  void _toggle(ListItem task) => setState(() {
    final patch = _document.edit((e) => e.toggleTask(task.id));
    _document = _document.apply(patch).value ?? _document;
    _markdown.text = const MarkdownWriter().write(_document);
  });

  @override
  void dispose() {
    _markdown.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return SplitView(
      source: Pane(
        title: 'Markdown, yours to edit',
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: EditableText(
            controller: _markdown,
            focusNode: _focus,
            style: sourceStyle(context),
            cursorColor: colors.accent,
            backgroundCursorColor: colors.muted,
            selectionColor: colors.accent.withValues(alpha: 0.25),
            expands: true,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            onChanged: (text) =>
                setState(() => _document = _adapter.parse(text)),
          ),
        ),
      ),
      result: Pane(
        title: '${_document.allBlocks.length} blocks, one TagflowDocument',
        trailing: Segmented<_Output>(
          options: const {_Output.page: 'Page', _Output.json: 'JSON'},
          selected: _output,
          onChanged: (output) => setState(() => _output = output),
        ),
        child: switch (_output) {
          _Output.page => ScrollingPage(
            child: TagflowView(
              document: _document,
              onLink: widget.onLink,
              onTask: _toggle,
              selectable: true,
            ),
          ),
          _Output.json => Source(
            const JsonEncoder.withIndent('  ')
                .convert(TagflowJson.encodeDocument(_document)),
            language: 'json',
          ),
        },
      ),
    );
  }
}

/// Highlights the Markdown while it is edited.
class _MarkdownController extends TextEditingController {
  _MarkdownController({super.text});

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    required bool withComposing,
    TextStyle? style,
  }) => highlight(context, text, 'markdown');
}
