import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:tagflow/html.dart';
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_example/ui.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';

/// A whole book in one document. [TagflowSliver] builds only the blocks in
/// view.
class ReadScreen extends StatefulWidget {
  const ReadScreen({required this.onLink, super.key});

  final ValueChanged<Uri> onLink;

  @override
  State<ReadScreen> createState() => _ReadScreenState();
}

class _ReadScreenState extends State<ReadScreen> {
  TagflowDocument? _book;
  String _summary = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final html = await rootBundle.loadString('assets/alice.html');
    final watch = Stopwatch()..start();
    final book = const HtmlAdapter().parse(html);
    final time = watch.elapsedMilliseconds;
    if (!mounted) return;
    setState(() {
      _book = book;
      _summary =
          '${(book.wordCount / 1000).round()}k words of HTML, '
          '${book.allBlocks.length} blocks, parsed in $time ms';
    });
  }

  @override
  Widget build(BuildContext context) => Pane(
    title: _summary,
    child: LayoutBuilder(
      builder: (context, constraints) => CustomScrollView(
        slivers: [
          if (_book case final book?)
            SliverPadding(
              padding: pagePadding(constraints.maxWidth),
              sliver: TagflowSliver(document: book, onLink: widget.onLink),
            ),
        ],
      ),
    ),
  );
}
