import 'package:tagflow/code.dart';
import 'package:tagflow/editing.dart';
import 'package:tagflow/tagflow.dart';
import 'package:test/test.dart';

/// Reads `one ‹two› three` as a selection, and `one ‹› two` as a cursor.
MarkdownSelection _read(String marked) {
  final start = marked.indexOf('‹');
  final end = marked.indexOf('›') - 1;
  return MarkdownSelection(marked.replaceAll(RegExp('[‹›]'), ''), start, end);
}

String _write(MarkdownSelection it) =>
    it.text.replaceRange(it.start, it.end, '‹${it.selected}›');

typedef _Command = MarkdownSelection Function(MarkdownSelection it);

void _table(String description, _Command command, Map<String, String> cases) =>
    test(description, () {
      for (final MapEntry(key: before, value: after) in cases.entries) {
        expect(_write(command(_read(before))), after, reason: before);
      }
    });

void main() {
  group('toggle', () {
    _table(
      'should make text bold and plain again',
      (it) {
        return it.toggle(Mark.strong);
      },
      {
        'a ‹b› c': 'a **‹b›** c',
        'a **‹b›** c': 'a ‹b› c',
        'a ‹**b**› c': 'a ‹b› c',
        // The spaces around a word stay outside.
        'a‹ b ›c': 'a‹ **b** ›c',
        // What is partly bold is bold as a whole first.
        '‹a **b** c›': '**‹a b c›**',
        '**a ‹b** c›': '**a ‹b c›**',
        // Italic around it stays italic, and is not split.
        '*‹a›*': '***‹a›***',
        '*a ‹b* c›': '***a ‹b* c›**',
        'x `a‹b` c›': 'x **`a‹b` c›**',
        // Each line has its own, and markers are not text.
        '- ‹a\n- [x] b\n\n## c›': '- **‹a**\n- [x] **b**\n\n## **c›**',
        '- **‹a**\n- **b›**': '- ‹a\n- b›',
        '```\n‹a›\n```': '```\n‹a›\n```',
        '> ```\n> ‹a›\n> ```': '> ```\n> ‹a›\n> ```',
        '```a``` b\n‹c›': '```a``` b\n**‹c›**',
        // A link is not split, and its target is no text.
        'a [‹b c](u) d›': 'a **[‹b c](u) d›**',
        '[‹b› c](u)': '[**‹b›** c](u)',
        '[a](x‹›y)': '**[a](x‹›y)**',
        '| ‹a | b› |\n| - | - |': '| ‹a | b› |\n| - | - |',
      },
    );

    _table('should follow the cursor', (it) => it.toggle(Mark.strong), {
      'some wo‹›rd': 'some **wo‹›rd**',
      'some **wo‹›rd**': 'some wo‹›rd',
      'a ‹›': 'a **‹›**',
      'a **‹›**': 'a ‹›',
      // From the end of the bold text on, as one types.
      'a **b‹›**': 'a **b**‹›',
      '**a** ‹›': '**a** **‹›**',
    });

    _table('should know italic from bold', (it) => it.toggle(Mark.emphasis), {
      '**‹a›**': '***‹a›***',
      '***‹a›***': '**‹a›**',
      '_‹a›_': '‹a›',
      '**‹›**': '***‹›***',
    });

    test('should write every mark so that it reads back', () {
      for (final mark in Mark.values) {
        final it = _read('one ‹two› three').toggle(mark);
        final document = const MarkdownAdapter().parse(it.text);
        final spans = (document.blocks.single as ParagraphBlock).spans;
        expect(spans[1], Span('two', marks: {mark}), reason: it.text);
        expect(_write(it.toggle(mark)), 'one ‹two› three');
      }
      expect(_write(_read('‹a`b›').toggle(Mark.code)), '`` ‹a`b› ``');
    });
  });

  _table('should make a link', (it) => it.link(), {
    'see ‹this›': 'see [this](‹›)',
    'see ‹›': 'see [‹›]()',
    'see ‹https://a.com›': 'see [‹›](https://a.com)',
    'see [th‹›is](https://a.com) and': 'see [this](‹https://a.com›) and',
  });

  test('should paste a URL as the link of the selected text', () {
    MarkdownSelection paste(String marked) =>
        _read(marked).paste('https://a.com');
    expect(_write(paste('see ‹this›')), 'see [this](https://a.com)‹›');
    expect(_write(paste('see ‹›')), 'see https://a.com‹›');
    expect(_write(paste('`see ‹this›`')), '`see https://a.com‹›`');
    expect(_write(paste('‹see [this](u)›')), 'https://a.com‹›');
    expect(_write(paste('‹https://b.com›')), 'https://a.com‹›');
    expect(_write(_read('a ‹b›').paste('c')), 'a c‹›');
  });

  _table('should go on with a list or quote', (it) => it.newLine(), {
    'a‹›b': 'a\n‹›b',
    '- a‹›': '- a\n- ‹›',
    '- a ‹›b': '- a \n- ‹›b',
    '- [x] a‹›': '- [x] a\n- [ ] ‹›',
    '> - a‹›': '> - a\n> - ‹›',
    '> a‹›': '> a\n> ‹›',
    '9. a‹›\n10. b\n\n    1. c': '9. a\n10. ‹›\n11. b\n\n    1. c',
    '1. a‹›\n1. b': '1. a\n1. ‹›\n1. b',
    '‹›- a': '\n‹›- a',
    // An empty item ends the list, or its level.
    '- a\n- ‹›': '- a\n\n‹›',
    '> - a\n> - ‹›': '> - a\n>\n> ‹›',
    '> a\n> ‹›': '> a\n\n‹›',
    '1. a\n   - ‹›\n2. b': '1. a\n- ‹›\n2. b',
    '> ‹›': '‹›',
    '***‹›': '***\n‹›',
    '```\n  a‹›\n```': '```\n  a\n  ‹›\n```',
    '```‹›': '```\n‹›',
    '- ```‹›': '- ```\n  ‹›',
    '> ```\n> a‹›': '> ```\n> a\n> ‹›',
    // A wider number moves what its item holds.
    '8. a‹›\n9. b\n   - c': '8. a\n9. ‹›\n10. b\n    - c',
  });

  _table('should move an item in with what it holds', (it) => it.indent(), {
    '- a\n- b‹›\n  - c\n- d': '- a\n  - b‹›\n    - c\n- d',
    '1. a\n2. b‹›\n3. c': '1. a\n   1. b‹›\n2. c',
    '1. a\n   1. x\n2. b‹›': '1. a\n   1. x\n   2. b‹›',
    '- a\n- ‹b\n- c›': '- a\n  - ‹b\n  - c›',
    '> - a\n> - ‹›': '> - a\n>   - ‹›',
    '> - a\n> - ‹b\nc›': '> - a\n>   - ‹b\nc›',
    // There is nothing to put it under.
    '- a‹›': '- a‹›',
    '- a\n  - b‹›': '- a\n  - b‹›',
    'a‹›': 'a‹›',
    '```\na‹›\n```': '```\n  a‹›\n```',
  });

  _table('should move an item out with what it holds', (it) => it.outdent(), {
    '- a\n  - b‹›\n    - c\n- d': '- a\n- b‹›\n  - c\n- d',
    '1. a\n   1. b‹›\n2. c': '1. a\n2. b‹›\n3. c',
    '9. a\n   1. b‹›\n      - c': '9. a\n10. b‹›\n    - c',
    '- a\n‹  - b\n- c›\n\n  d': '- a\n‹- b\n- c›\n\n  d',
    '- a‹›': '- a‹›',
    '```\n  a‹›\n```': '```\na‹›\n```',
  });

  test('should change what a line is', () {
    const text = '‹one\n\n- two›';
    String run(_Command command, [String marked = text]) =>
        _write(command(_read(marked)));

    expect(run((it) => it.toggleBullets()), '- ‹one\n\n- two›');
    expect(run((it) => it.toggleNumbers()), '1. ‹one\n\n2. two›');
    expect(run((it) => it.toggleTasks()), '- [ ] ‹one\n\n- [ ] two›');
    expect(run((it) => it.toggleHeading(2)), '## ‹one\n\n## two›');
    expect(run((it) => it.toggleQuote()), '> ‹one\n> \n> - two›');
    for (final command in <_Command>[
      (it) => it.toggleBullets(),
      (it) => it.toggleNumbers(),
      (it) => it.toggleTasks(),
      (it) => it.toggleHeading(2),
      (it) => it.toggleQuote(),
    ]) {
      expect(run((it) => command(command(it)), '‹one\n\ntwo›'), '‹one\n\ntwo›');
      expect(run((it) => command(command(it)), '‹›'), '‹›');
    }
    expect(run((it) => it.toggleTask(), '- [ ] a‹›'), '- [x] a‹›');
    expect(run((it) => it.toggleTask(), '- a‹›'), '- a‹›');
  });

  _table('should keep apart what a line was in', (it) => it.toggleBullets(), {
    '- a\n- ‹b›\n- c': '- a\n\n‹b›\n- c',
    'a\n‹b›\nc': 'a\n- ‹b›\n\nc',
    'a\n‹›': 'a\n\n- ‹›',
    '1. ‹a\n   1. b›': '- ‹a\n  - b›',
    '‹a\r\n\r\nb›': '- ‹a\r\n\r\n- b›',
  });

  _table('should quote whole blocks', (it) => it.toggleQuote(), {
    '> a\n> ‹b›': '> a\n\n‹b›',
    'a\n‹b›\nc': 'a\n> ‹b›\n\nc',
    '```\n‹a›\n```': '> ```\n> ‹a›\n> ```',
  });

  test('should tell how the source looks', () {
    const source =
        '## A *b*\n- [ ] **c `d`** [e](https://a.com)\n'
        '```dart\nfinal x;\n```\nhttps://b.com';
    final runs = markdownRuns(source);
    expect(runs.map((run) => run.text).join(), source);
    expect(
      runs,
      containsAllInOrder(const [
        MarkdownRun('## ', heading: 2, isSyntax: true),
        MarkdownRun('A ', heading: 2),
        MarkdownRun('b', heading: 2, marks: {Mark.emphasis}),
        MarkdownRun('c ', marks: {Mark.strong}),
        MarkdownRun('d', marks: {Mark.strong, Mark.code}),
        MarkdownRun('e', isLink: true),
        MarkdownRun('final', code: TokenKind.keyword),
        MarkdownRun('https://b.com', isLink: true),
      ]),
    );
  });
}
