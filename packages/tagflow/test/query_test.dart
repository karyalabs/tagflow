import 'package:tagflow/build.dart';
import 'package:tagflow/tagflow.dart';
import 'package:test/test.dart';

final _document = doc([
  heading(1, ['Release ', italic('notes')]),
  paragraph([
    'See the ',
    link(['user ', bold('guide')], 'https://example.com/guide'),
    ' and ',
    link('API', 'https://example.com/api'),
    '.',
  ]),
  heading(2, 'Tasks'),
  bullets([
    task('Ship it', done: true),
    task(
      'Tell people',
      children: [
        bullets([task('Blog post')]),
      ],
    ),
    'Not a task',
  ]),
  callout(CalloutTone.note, [heading(3, 'Nested')], title: 'Heads up'),
  codeBlock('not counted at all'),
  image('https://example.com/i.png', alt: 'CI', link: 'https://example.com'),
]);

void main() {
  test('should list headings at every depth as an outline', () {
    expect(_document.outline, const [
      OutlineEntry(id: 'b0', level: 1, text: 'Release notes'),
      OutlineEntry(id: 'b2', level: 2, text: 'Tasks'),
      OutlineEntry(id: 'b4.0', level: 3, text: 'Nested'),
    ]);
  });

  test('should list tasks with how many are done', () {
    final tasks = _document.tasks;

    expect(tasks.map((t) => t.text), ['Ship it', 'Tell people', 'Blog post']);
    expect((tasks.length, tasks.done, tasks.remaining), (3, 1, 2));
  });

  test('should list links of text, joined across marks, and of images', () {
    expect(_document.links, [
      LinkEntry(
        blockId: 'b1',
        text: 'user guide',
        url: Uri.parse('https://example.com/guide'),
      ),
      LinkEntry(
        blockId: 'b1',
        text: 'API',
        url: Uri.parse('https://example.com/api'),
      ),
      LinkEntry(
        blockId: 'b6',
        text: 'CI',
        url: Uri.parse('https://example.com'),
      ),
    ]);
  });

  test('should count words in text but not in code', () {
    // Headings 2 + 1 + 1, paragraph 6, items 2 + 2 + 2 + 3, callout title 2.
    expect(_document.wordCount, 21);
  });

  test('should not count math, or what touches it, as words', () {
    final document = doc([
      paragraph(['The ', math('x + 1'), ', then ', math('n'), 'th value.']),
      mathBlock('a + b'),
    ]);

    expect(document.wordCount, 3);
  });

  test('should find nothing in an empty document', () {
    final empty = TagflowDocument.empty();

    expect(empty.outline, isEmpty);
    expect((empty.tasks.length, empty.tasks.done), (0, 0));
    expect(empty.links, isEmpty);
    expect(empty.wordCount, 0);
  });
}
