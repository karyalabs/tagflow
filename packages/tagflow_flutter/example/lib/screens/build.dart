import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:tagflow/build.dart';
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_example/launch_plan.dart';
import 'package:tagflow_example/ui.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';

/// A document built and edited in Dart, next to the code that makes it.
class BuildScreen extends StatefulWidget {
  const BuildScreen({required this.onLink, super.key});

  final ValueChanged<Uri> onLink;

  @override
  State<BuildScreen> createState() => _BuildScreenState();
}

enum _File {
  document('lib/launch_plan.dart'),
  registry('lib/registry.dart');

  const _File(this.path);

  final String path;
}

class _BuildScreenState extends State<BuildScreen> {
  TagflowDocument _plan = launchPlan();
  _File _file = _File.document;
  final _sources = <_File, String>{};

  @override
  void initState() {
    super.initState();
    unawaited(_loadSources());
  }

  Future<void> _loadSources() async {
    for (final file in _File.values) {
      _sources[file] = await rootBundle.loadString(file.path);
    }
    if (mounted) setState(() {});
  }

  void _edit(void Function(DocumentEditor e) changes) =>
      setState(() => _plan = _plan.apply(_plan.edit(changes)).value ?? _plan);

  @override
  Widget build(BuildContext context) {
    final tasks = _plan.tasks;
    return SplitView(
      source: Pane(
        title: _file.path,
        trailing: Segmented<_File>(
          options: const {
            _File.document: 'Document',
            _File.registry: 'Registry',
          },
          selected: _file,
          onChanged: (file) => setState(() => _file = file),
        ),
        child: Source(
          key: ValueKey(_file),
          _sources[_file] ?? '',
          language: 'dart',
          wrap: false,
        ),
      ),
      result: Pane(
        title: '${tasks.done} of ${tasks.length} tasks done',
        trailing: Button(
          label: 'Add a task',
          onTap: () =>
              _edit((e) => e.append(task('Added just now'), to: 'tasks')),
        ),
        child: ScrollingPage(
          child: TagflowView(
            document: _plan,
            onLink: widget.onLink,
            onTask: (item) => _edit((e) => e.toggleTask(item.id)),
          ),
        ),
      ),
    );
  }
}
