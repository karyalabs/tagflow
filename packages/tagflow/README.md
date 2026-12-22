# tagflow

A typed rich content document for Dart. Content is an immutable list of
blocks (paragraphs, headings, lists, quotes, callouts, disclosures, code,
images, tables, dividers and namespaced embeds), each with a stable id. Text
is a flat list of spans with marks and links.

`tagflow` is pure Dart, so servers, CLIs and model pipelines can build,
validate and send documents without Flutter. Render them with
[`tagflow_flutter`](../tagflow_flutter).

> This is the `1.0` rebuild, in development on the `rebuild` branch. The
> `0.0.x` HTML renderer stays on the `stable` branch.

## Building documents

`package:tagflow/build.dart` reads like the content it builds. Ids are
assigned by position (`b0`, `b1`, then `b1.0` inside `b1`), the same scheme
as the Markdown adapter and `TagflowJson.decodeBlocks(assignIds: true)`.

```dart
import 'package:tagflow/build.dart';
import 'package:tagflow/tagflow.dart';

final document = doc([
  heading(1, 'Release notes'),
  paragraph([
    'Read the ',
    link('guide', 'https://example.com/guide'),
    ' first, ',
    bold('then upgrade.'),
  ]),
  bullets([
    task('Update the changelog', done: true),
    task('Tag the release'),
    item('Tell people', children: [bullets(['Blog', 'Forum'])]),
  ]),
  callout(CalloutTone.warning, 'Back up your data.', id: 'backup'),
  table([
    ['Package', 'Version'],
    ['tagflow', code('1.0.0')],
  ], headerRows: 1),
]);
```

Text is a `String`, a `Span` or a list of them; `bold`, `italic`, `code`,
`link` and friends wrap any of those and compose (`link(bold('docs'), url)`
is a bold link). An explicit `id` always wins, and an assigned id never
repeats one. `BlockDraft.of(block)` puts an existing block anywhere a draft
goes.

The same blocks can be built directly with the model's constructors, which
take an id each:

```dart
HeadingBlock(id: 'title', level: 1, spans: [Span('Release notes')]);
```

Every renderer, adapter and codec handles the same sealed set of blocks, so a
`switch` over a `Block` is exhaustive. Content that is not built in arrives as
an `EmbedBlock` with a namespaced type such as `acme.chart@1`.

## Reading documents

```dart
for (final entry in document.outline) {
  print('${'  ' * (entry.level - 1)}${entry.text} (#${entry.id})');
}
final tasks = document.tasks;
print('${tasks.done} of ${tasks.length} done');
print(document.links.map((link) => link.url));
print('${document.wordCount} words');
final images = document.allBlocks.whereType<ImageBlock>();
```

## Adapters

```dart
final fromMarkdown = const MarkdownAdapter().parse('# Hello\n\n- [x] done');
final markdown = const MarkdownWriter().write(fromMarkdown);
```

`MarkdownWriter` writes a document back as Markdown that the adapter reads
to the same blocks, so content stored as Markdown can be edited through
patches (checking a task, for example) and saved again.

`package:tagflow/html.dart` adds `HtmlAdapter`. Both run every link and image
through a `ContentPolicy`: only `http`, `https` and `mailto` links, no `data:`
images and bounded size by default.

`MarkdownStream` parses Markdown as it arrives, for example from a model. It
re-parses only the open tail, so finished blocks keep their ids and never
change.

## JSON

The JSON form is the native wire format; there is no separate transport
model.

```dart
final json = TagflowJson.encodeDocument(document);
final decoded = const ContentPolicy().apply(TagflowJson.decodeDocument(json));
```

Decoding is strict: an unknown block type, mark or version fails with a
`DecodeException` that points at the bad value. Plain spans may be
written as bare strings to keep model output short.

## Patches

A document changes only through a patch based on its revision. It applies
all or nothing and returns a result instead of throwing.

```dart
final result = document.apply(
  DocumentPatch(
    baseRevision: document.revision,
    ops: [
      BlockOp.insert([DividerBlock(id: 'rule')], at: Place.after('intro')),
      BlockOp.move('title', to: Place.end()),
    ],
  ),
);
if (result.isChanged) print(result.value!.revision);
```

A patch for an older revision comes back `stale`, an unknown id `unknown`,
and a change that would break the document, such as a duplicate id,
`invalid`. Patches travel as JSON with `TagflowJson.encodePatch` and
`decodePatch`.

## Editing

`document.edit` writes a patch in terms of what changes. Each edit sees the
ones before it, an edit naming a missing block throws at once, and inserted
blocks get fresh ids from their place (the first free `b<n>`, or
`<parent>.<n>` inside a block), never one already used.

```dart
final patch = document.edit(
  (e) => e
    ..toggleTask('b2.1')
    ..setText('b0', ['Release notes ', italic('(draft)')])
    ..insertAfter('b1', paragraph('Thanks to everyone who helped.'))
    ..append(task('Celebrate'), to: 'b2')
    ..remove('backup'),
);
final next = document.apply(patch).value!;
```

Inserts return the new id, `replace` keeps the replaced block's id, and the
result is an ordinary `DocumentPatch` to apply or send.
