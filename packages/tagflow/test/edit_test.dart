import 'package:tagflow/build.dart';
import 'package:tagflow/tagflow.dart';
import 'package:test/test.dart';

final _document = doc(revision: 3, [
  heading(1, 'Plan'),
  bullets([task('Write'), task('Ship', done: true)]),
  paragraph('Notes'),
]);

TagflowDocument _edit(void Function(DocumentEditor e) changes) {
  final result = _document.apply(_document.edit(changes));
  expect(result.code, ResultCode.changed);
  return result.value!;
}

List<String> _ids(TagflowDocument document) =>
    document.allBlocks.map((b) => b.id).toList();

void main() {
  test('should base the patch on the current revision', () {
    final patch = _document.edit((e) => e.remove('b2'));

    expect(patch.baseRevision, 3);
    expect(patch.ops, hasLength(1));
    expect(_document.edit((e) {}).ops, isEmpty);
  });

  test('should toggle and set tasks', () {
    final edited = _edit(
      (e) => e
        ..toggleTask('b1.0')
        ..toggleTask('b1.1')
        ..setTask('b1.0', checked: true),
    );

    expect(edited.tasks.map((t) => t.checked), [true, false]);
    expect(edited.revision, 4);
  });

  test('should give inserted blocks fresh ids from their place', () {
    late String top;
    late String nested;
    final edited = _edit((e) {
      e.remove('b2');
      top = e.insertAfter('b0', paragraph('Intro'));
      nested = e.append(task('Celebrate'), to: 'b1');
      e.prepend(divider());
    });

    // b2 was removed in this edit, so it is not handed out again.
    expect((top, nested), ('b3', 'b1.2'));
    expect(_ids(edited), [
      'b4', 'b0', 'b3', 'b1', 'b1.0', 'b1.0.0', 'b1.1', 'b1.1.0', //
      'b1.2', 'b1.2.0',
    ]);
  });

  test('should keep the id of a replaced block and reuse its child ids', () {
    final edited = _edit(
      (e) => e
        ..replace('b1', bullets(['One', 'Two', 'Three']))
        ..setText('b0', ['New ', bold('plan')]),
    );

    expect(_ids(edited).take(6), [
      'b0',
      'b1',
      'b1.0',
      'b1.0.0',
      'b1.1',
      'b1.1.0',
    ]);
    expect(edited.outline.single.text, 'New plan');
    expect((edited.find('b0')! as HeadingBlock).level, 1);
  });

  test('should let later edits see earlier ones', () {
    final edited = _edit((e) {
      final id = e.insertBefore('b0', bullets([task('First')]));
      e
        ..toggleTask('$id.0')
        ..move(id, to: Place.end());
    });

    expect(edited.blocks.last.id, 'b3');
    expect(
      edited.tasks.last,
      const TaskEntry(id: 'b3.0', text: 'First', checked: true),
    );
  });

  test('should throw at once for an edit the document would reject', () {
    for (final edit in <void Function(DocumentEditor)>[
      (e) => e.remove('missing'),
      (e) => e.toggleTask('b0'),
      (e) => e.setText('b1', 'lists have no text'),
      (e) => e.insertAfter('b0', paragraph('clash', id: 'b2')),
      (e) => e.append(paragraph('not an item'), to: 'b1'),
    ]) {
      expect(() => _document.edit(edit), throwsArgumentError);
    }
  });
}
