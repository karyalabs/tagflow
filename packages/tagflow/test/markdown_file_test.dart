import 'package:tagflow/build.dart';
import 'package:tagflow/html.dart';
import 'package:tagflow/tagflow.dart';
import 'package:test/test.dart';

void main() {
  group('MarkdownFile', () {
    const texts = {
      'nothing': '',
      'only blank lines': '\n \n\t\n',
      'line breaks of every kind': '# A\r\n\r\n* b\r* c\n',
      'no line break at the end': 'one\n\ntwo',
      'a byte order mark': '\uFEFF# Title\n',
      'tabs and form feeds': '-\ttab\n\n\f\n\n\t- [ ] code\n',
      'what the document leaves out':
          '<!-- note -->\n\n[r]: https://x.io "T"\n\n<b>raw</b>\n\n\n\nend  \n',
      'front matter': '---\ntitle: "A"\n---\n\n# A\n',
    };
    texts.forEach((name, text) {
      test('should keep $name', () {
        expect(MarkdownFile.parse(text).text, text);
      });
    });

    test('should change one character for each task it checks', () {
      const text =
          '---\ntasks: "- [ ] no"\n---\n'
          '- [ ] dash\n  goes on\n\n'
          '    - [ ] code\n'
          '  * [x] nested\n'
          '    1. [X] deeper\n\n'
          '+   [ ] plus\r\n'
          '3) [ ]\ttab\n'
          '> - [ ] in a quote\n> > * [x] and another\nlazy\n\n'
          '> [!NOTE]\n> - [ ] in a callout\n\n'
          '<details>\n<summary>S [ ]</summary>\n\n'
          '- [ ] in a disclosure\n\n</details>\n\n'
          '```\n- [ ] code\n```\n\n'
          '- [ ]\n- [x] \n-\n  [ ] own line\n\n'
          'See[^1]. - [ ] text\n\n[^1]: Note\n\n    - [ ] in a note\n';
      final file = MarkdownFile.parse(text);
      final tasks = [
        for (final block in file.document.allBlocks)
          if (block case ListItem(checked: _?)) block.id,
      ];

      expect(tasks, hasLength(14));
      final offsets = <int>{};
      for (final id in tasks) {
        final next = file.update((edit) => edit.toggleTask(id));
        final changed = [
          for (var i = 0; i < text.length; i++)
            if (next.text[i] != text[i]) i,
        ];
        expect(next.text, hasLength(text.length), reason: id);
        expect(changed, hasLength(1), reason: id);
        expect(text.substring(changed.single - 1), startsWith('['));
        offsets.add(changed.single);
        _expectReadsBack(next);
      }
      expect(offsets, hasLength(tasks.length));
    });

    // Every edit is made to `before`, and gives exactly `after`.
    final edits =
        <
          String,
          ({
            String before,
            void Function(DocumentEditor edit) edit,
            String after,
          })
        >{
          'only the paragraph that got new text': (
            before:
                'One\nwrapped  \nline.\n\n\n'
                'Two *old* <!-- c --> [r][r].\n\n'
                'Three <!-- d --> [r][r] __bold__.\n\n[r]: https://x.io "T"\n',
            edit: (edit) => edit.setText('b1', ['Two ', bold('new')]),
            after:
                'One\nwrapped  \nline.\n\n\n'
                'Two **new**\n\n'
                'Three <!-- d --> [r][r] __bold__.\n\n[r]: https://x.io "T"\n',
          ),
          'only one item of a list': (
            before: '* a\n* __b__\n\n  more\n*   c\n',
            edit: (edit) => edit.setText('b0.0.0', 'A'),
            after: '* A\n* __b__\n\n  more\n*   c\n',
          ),
          'only one paragraph of a quote': (
            before: '> a\nlazy\n>\n>  __b__\n> - [ ] t\n',
            edit: (edit) => edit.setText('b0.0', 'A'),
            after: '> A\n>\n>  __b__\n> - [ ] t\n',
          ),
          'the code between the fences': (
            before: '~~~~js  title=x\na\n~~~~\n',
            edit: (edit) =>
                edit.replace('b0', codeBlock('b\n~~~', language: 'js')),
            after: '~~~~js  title=x\nb\n~~~\n~~~~\n',
          ),
          'an inserted block and the blank lines around it': (
            before: 'a\r\n***\r\nb',
            edit: (edit) => edit.insertAfter('b1', paragraph('new')),
            after: 'a\r\n***\r\n\r\nnew\r\n\r\nb',
          ),
          'an inserted item with the marker of the others': (
            before: '+   a\n+   b\n\ntext\n',
            edit: (edit) => edit.insertAfter('b0.0', task('new')),
            after: '+   a\n+   [ ] new\n+   b\n\ntext\n',
          ),
          'a removed block and the blank lines after it': (
            before: 'a\n\n<!-- c -->\n\n\nb\n\nc\n',
            edit: (edit) => edit.remove('b2'),
            after: 'a\n\n<!-- c -->\n\n\nc\n',
          ),
          'a removed item': (
            before: '1. a\n2. b\n   - c\n3. d\n',
            edit: (edit) => edit.remove('b0.1'),
            after: '1. a\n3. d\n',
          ),
          'the place of a moved block': (
            before: '# A #\n\n* __b__\n* c\n\nd\n',
            edit: (edit) => edit.move('b1', to: Place.start()),
            after: '* __b__\n* c\n\n# A #\n\nd\n',
          ),
          'the marker of a list that comes next to another': (
            before: '- a\n\ntext\n\n- __b__\n- c\n',
            edit: (edit) => edit.remove('b1'),
            after: '- a\n\n* __b__\n* c\n',
          ),
          'a code block that was never closed, before a new one': (
            before: '__a__\n\n```\ncode',
            edit: (edit) => edit.append(paragraph('new')),
            after: '__a__\n\n```\ncode\n```\n\nnew',
          ),
          'a bracket that a definition would make a link of': (
            before: 'a\n\n[x]: https://x.io\n',
            edit: (edit) => edit.setText('b0', 'array[x]'),
            after: 'array\\[x]\n\n[x]: https://x.io\n',
          ),
          'dashes at the top that would start front matter': (
            before: 'a\n\n---\nb: 1\n\n---\n',
            edit: (edit) => edit.remove('b0'),
            after: '\n---\nb: 1\n\n---\n',
          ),
          'the paragraph that refers to a footnote': (
            before: 'a[^1] b\n\n[^1]: __Note__\n\nc[^1]\n',
            edit: (edit) => edit.setText('b0', 'A'),
            after: 'A\n\n[^1]: __Note__\n\nc[^1]\n',
          ),
          'a text that was empty': (
            before: '---\na: 1\n---\n',
            edit: (edit) => edit.append(heading(1, 'A')),
            after: '---\na: 1\n---\n# A\n',
          ),
        };
    for (final MapEntry(key: name, value: example) in edits.entries) {
      test('should rewrite $name', () {
        final next = MarkdownFile.parse(example.before).update(example.edit);
        expect(next.text, example.after);
        _expectReadsBack(next);
      });
    }

    const frontMatters = {
      '---\na: 1\n---\n# T': 'a: 1\n',
      '\uFEFF---\r\na: 1\r\n\r\nb: 2\r\n...\r\n# T': 'a: 1\r\n\r\nb: 2\r\n',
      '---\n---\n# T': '',
      '---\n\na: 1\n---\n# T': null,
      '---\na: 1\n\n# T': null,
      '\n---\na: 1\n---\n# T': null,
      '# T': null,
    };
    frontMatters.forEach((text, expected) {
      test('should find the front matter of ${text.split('\n')}', () {
        final file = MarkdownFile.parse(text);
        expect(file.frontMatter, expected);
        expect(const PlainTextWriter().write(file.document), endsWith('T'));
        if (expected != null) expect(file.document.blocks, hasLength(1));
      });
    });

    test('should keep the ids of the document from edit to edit', () {
      final file = MarkdownFile.parse('- [ ] a\n- [ ] b\n- [ ] c\n\nd\n');
      final next = file
          .update((edit) => edit.remove('b0.0'))
          .update((edit) => edit.move('b1', to: Place.start()))
          .update((edit) => edit.toggleTask('b0.2'))
          .update((edit) => edit.setText('b0.1.0', 'B'))
          .update((edit) => edit.toggleTask('b0.1'));

      expect(next.text, 'd\n\n- [x] B\n- [x] c\n');
      expect(next.document.revision, 5);
      expect(next.document.find('b0.1'), isA<ListItem>());
      expect(file.text, startsWith('- [ ] a'));
    });

    test('should return what the document has for a patch', () {
      final file = MarkdownFile.parse('__a__\n');
      final patch = file.document.edit((edit) => edit.setText('b0', 'b'));
      final next = file.apply(patch).value!;

      expect(next.text, 'b\n');
      expect(next.document, file.document.apply(patch).value);
      expect(next.apply(patch).code, ResultCode.stale);
      expect(
        file
            .apply(DocumentPatch(baseRevision: 0, ops: [BlockOp.remove('b9')]))
            .code,
        ResultCode.unknown,
      );
      expect(
        () => file.update((edit) => edit.remove('b9')),
        throwsArgumentError,
      );
    });

    test('should leave the text past the limits of the policy', () {
      const adapter = MarkdownAdapter(policy: ContentPolicy(maxBlocks: 2));
      final file = MarkdownFile.parse('a\n\n__b__\n\n__c__', adapter: adapter);
      expect(file.document.blocks, hasLength(2));
      expect(
        file.update((edit) => edit.setText('b0', 'A')).text,
        'A\n\n__b__\n\n__c__',
      );
    });

    final hostile = {
      'nested quotes': '${'>' * 2000} a',
      'nested lists': [for (var i = 0; i < 200; i++) '${'  ' * i}- [ ] a']
          .join('\n'),
      'unclosed disclosures': '- [ ] <details>\n' * 500,
      'many definitions': '[a]: b\n' * 2000,
      'broken characters': '\u0000\uD800\r' * 500,
    };
    for (final MapEntry(key: name, value: text) in hostile.entries) {
      test('should edit $name', () {
        final file = MarkdownFile.parse(text);
        final next = file.update((edit) => edit.append(paragraph('[a]')));
        expect(file.text, text);
        expect(next.text, contains('[a]'));
      });
    }
  });
}

/// Expects the text of [file] to read as its document, apart from ids.
void _expectReadsBack(MarkdownFile file) {
  final read = MarkdownFile.parse(file.text, adapter: file.adapter);
  expect(
    _withoutIds(read.document.blocks),
    _withoutIds(file.document.blocks),
    reason: file.text,
  );
}

String _withoutIds(List<Block> blocks) =>
    const HtmlWriter().writeBlocks(blocks);
