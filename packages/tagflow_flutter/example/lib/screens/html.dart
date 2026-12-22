import 'package:flutter/widgets.dart';
import 'package:tagflow/html.dart';
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_example/samples.dart';
import 'package:tagflow_example/ui.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';

/// A CMS article read through [HtmlAdapter] and its content policy.
class HtmlScreen extends StatefulWidget {
  const HtmlScreen({required this.onLink, super.key});

  final ValueChanged<Uri> onLink;

  @override
  State<HtmlScreen> createState() => _HtmlScreenState();
}

enum _View { rendered, source }

class _HtmlScreenState extends State<HtmlScreen> {
  // The default policy allows http, https and mailto links only, and the
  // default blocked tags remove scripts, styles, frames and forms.
  static final _document = const HtmlAdapter().parse(htmlArticle);

  _View _view = _View.rendered;

  @override
  Widget build(BuildContext context) => Screen(
    children: [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Segmented<_View>(
          options: const {_View.rendered: 'Rendered', _View.source: 'Source'},
          selected: _view,
          onChanged: (view) => setState(() => _view = view),
        ),
      ),
      Panel(caption: 'Content policy', child: _PolicyReport(_document)),
      switch (_view) {
        _View.rendered => Panel(
          child: TagflowView(document: _document, onLink: widget.onLink),
        ),
        _View.source => const Source(htmlArticle),
      },
    ],
  );
}

/// What the policy did to the article, read back from the document.
class _PolicyReport extends StatelessWidget {
  const _PolicyReport(this.document);

  final TagflowDocument document;

  @override
  Widget build(BuildContext context) {
    final spans = [
      for (final block in document.allBlocks)
        ...switch (block) {
          ParagraphBlock(:final spans) || HeadingBlock(:final spans) => spans,
          _ => const <Span>[],
        },
    ];
    final text = spans.map((span) => span.text).join();
    final links = {for (final span in spans) ?span.link};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        _Check(
          ok: !text.contains('document.cookie'),
          label: '<script> removed with its text',
        ),
        _Check(
          ok:
              text.contains('clever link') &&
              links.every((url) => url.scheme != 'javascript'),
          label: 'javascript: link dropped, its text kept',
        ),
        Hint('Links kept: ${links.join(', ')}'),
      ],
    );
  }
}

class _Check extends StatelessWidget {
  const _Check({required this.ok, required this.label});

  final bool ok;
  final String label;

  @override
  Widget build(BuildContext context) => Text('${ok ? '✓' : '✗'}  $label');
}
