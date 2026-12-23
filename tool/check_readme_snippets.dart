// Checks that the Dart snippets in the READMEs compile.
//
// Usage, from the repository root: dart run tool/check_readme_snippets.dart
//
// Each ```dart block becomes a file in a temporary folder inside the example
// app, which depends on every package, and `dart analyze` checks it. A block
// can hold imports, declarations, statements and bare widgets such as
// `TagflowView(...)`. The names that the READMEs leave to the reader, such
// as `launchUrl` or `document`, come from [_placeholders].
import 'dart:io';

const _readmes = [
  'README.md',
  'packages/tagflow/README.md',
  'packages/tagflow_flutter/README.md',
  'packages/tagflow_kata/README.md',
  'packages/tagflow_math/README.md',
];

const _example = 'packages/tagflow_flutter/example';

const _imports = '''
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide TableCell;
import 'package:kata/kata.dart';
import 'package:tagflow/build.dart';
import 'package:tagflow/code.dart';
import 'package:tagflow/editing.dart';
import 'package:tagflow/html.dart' hide HtmlAdapter;
import 'package:tagflow/html.dart' show HtmlAdapter;
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';
import 'package:tagflow_kata/tagflow_kata.dart';
import 'package:tagflow_math/parser.dart';
import 'package:tagflow_math/tagflow_math.dart';
import 'placeholders.dart';
''';

const _placeholders = '''
import 'dart:io';
import 'package:flutter/widgets.dart' hide TableCell;
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';
import 'package:tagflow_kata/tagflow_kata.dart';

class Placeholder0 extends StatelessWidget {
  const Placeholder0([Object? a, Object? b]);
  @override
  Widget build(BuildContext context) => const SizedBox();
}

class MyApp extends Placeholder0 {
  const MyApp();
}

class MyChart extends Placeholder0 {
  const MyChart(super.a);
}

class MyButton extends Placeholder0 {
  const MyButton(super.a, {required VoidCallback onTap});
}

class MyHeading extends Placeholder0 {
  const MyHeading(super.a);
}

class UserChip extends Placeholder0 {
  const UserChip(super.a);
}

class Commentable extends Placeholder0 {
  const Commentable(super.a, {required Widget child});
}

class MyTranslations extends TagflowStrings {
  const MyTranslations();
}

class CachedNetworkImageProvider extends AssetImage {
  const CachedNetworkImageProvider(super.url);
}

final document = TagflowDocument.empty();
final reader = DocumentReader(document);
final disk = File('notes.md');
final json = <String, Object?>{};
const answer = '# Hello';
const cmsHtml = '<p>Hello</p>';
const source = 'void main() {}';
const brand = Color(0xFF3B6EF5);
const style = TextStyle();
const Stream<String> tokens = Stream.empty();
const Stream<DocumentUpdate> updates = Stream.empty();
void launchUrl(Uri url) {}
void save(String text) {}
final note = TagflowMarkdownController();
void handle(TagflowAction action) {}
void send(Object? json) {}
ImageProvider loadImage(ImageBlock image) => NetworkImage(image.url.path);
''';

Future<void> main() async {
  final output = Directory('$_example/lib/readme_snippets');
  if (output.existsSync()) output.deleteSync(recursive: true);
  output.createSync(recursive: true);

  final sources = <String, String>{};
  try {
    File('${output.path}/placeholders.dart').writeAsStringSync(_placeholders);
    for (final readme in _readmes) {
      final lines = File(readme).readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].trim() != '```dart') continue;
        final start = i + 1;
        final indent = lines[i].indexOf('`');
        final body = <String>[];
        for (i++; lines[i].trim() != '```'; i++) {
          body.add(lines[i].isEmpty ? '' : lines[i].substring(indent));
        }
        final name = 'snippet_${sources.length}.dart';
        File('${output.path}/$name').writeAsStringSync(_wrap(body));
        sources[name] = '$readme:$start';
      }
    }

    final result = await Process.run('dart', ['analyze', output.path]);
    // Only errors: a snippet is expected to leave values unused.
    final problems = [
      for (final line in '${result.stdout}'.split('\n'))
        if (line.contains('error -')) line.trim(),
    ];
    if (problems.isEmpty) {
      stdout.writeln('All ${sources.length} README snippets compile.');
      return;
    }
    for (final problem in problems) {
      final name = RegExp(r'snippet_\d+\.dart').stringMatch(problem);
      stderr.writeln('${sources[name] ?? ''}: $problem');
    }
    exitCode = 1;
  } finally {
    output.deleteSync(recursive: true);
  }
}

/// A file with the code of [body]: imports first, then what declares a
/// class or a function, and the rest in a function of its own.
String _wrap(List<String> body) {
  final imports = body.where((line) => line.startsWith('import '));
  final declarations = <String>[];
  final statements = <String>[];
  for (final part
      in body
          .where((line) => !line.startsWith('import '))
          .join('\n')
          // A part ends at a blank line that something unindented follows.
          .split(RegExp(r'\n\n(?=[^\s})\]])'))) {
    if (part.trim().isEmpty) continue;
    if (RegExp(r'^class |^\w+ \w+\(\w+ \w+\) =>').hasMatch(part)) {
      declarations.add(part);
    } else if (RegExp(r'^\w+(\.\w+)?\([^;]*\)$').hasMatch(part.trim())) {
      statements.add('use($part);');
    } else {
      statements.add(part);
    }
  }
  return [
    '// ignore_for_file: type=lint, unused_import, unused_local_variable',
    ...imports,
    _imports,
    ...declarations,
    'void use(Object? value) {}',
    'Future<void> snippet() async {',
    ...statements,
    '}',
  ].join('\n');
}
