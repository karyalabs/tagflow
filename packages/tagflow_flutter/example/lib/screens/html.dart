import 'package:flutter/widgets.dart';
import 'package:tagflow/html.dart';
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_example/samples.dart';
import 'package:tagflow_example/ui.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';

/// A CMS article read through [HtmlAdapter] and its content policy.
class HtmlScreen extends StatelessWidget {
  const HtmlScreen({required this.onLink, super.key});

  final ValueChanged<Uri> onLink;

  // The default policy allows http, https and mailto links only, and the
  // default blocked tags remove scripts, styles, frames and forms.
  static final TagflowDocument _article = const HtmlAdapter().parse(
    htmlArticle,
  );

  @override
  Widget build(BuildContext context) => SplitView(
    source: const Pane(
      title: 'HTML from a CMS, script and all',
      child: Source(htmlArticle, language: 'html'),
    ),
    result: Pane(
      title: 'After the policy: no script, no javascript: link',
      child: ScrollingPage(
        child: TagflowView(document: _article, onLink: onLink),
      ),
    ),
  );
}
