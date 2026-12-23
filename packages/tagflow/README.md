# tagflow

A typed rich content document for Dart. Content is an immutable list of
blocks (paragraphs, headings, lists, quotes, callouts, disclosures, code,
math, images, tables, dividers and namespaced embeds), each with a stable id. Text
is a flat list of spans with marks and links.

`tagflow` is pure Dart, so servers, CLIs and model pipelines can build,
validate and send documents without Flutter. Render them with
[`tagflow_flutter`](../tagflow_flutter).

> This is the `1.0` rebuild, in development on the `rebuild` branch. The
> `0.0.x` HTML renderer stays on the `stable` branch. To move from `0.0.x` or
> `1.0.0-beta`, see
> [Migrating to tagflow 1.0](../../docs/migrating-to-1.0.md).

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
patches (checking a task, for example) and saved again. The output is plain
Markdown: `**bold**`, escapes only where they matter, and an HTML tag only
where Markdown has no way to say it, such as `<img width="200">` for an image
with a size. A table cell keeps its blocks as lines of text.

The whole text is written anew, not only what changed. List markers,
emphasis, table padding and line wrapping end up in one style, and what the
adapter does not read is lost: comments, HTML blocks, link titles, unused
link definitions, and URLs its policy rejects. The documentation of
`MarkdownWriter` has the full list. Take front matter off first: the adapter
reads it as content.

For a file that belongs to a person, use a `MarkdownFile` instead, which
changes only what was edited.

`MarkdownAdapter` reads what people paste from models and docs: GitHub
alerts, task lists, tables, footnotes, `<details>` blocks (with Markdown
inside) and inline HTML such as `<sup>`, `<kbd>` and `<br>`. Types such as
`Set<Object>` and `List<Button>` stay text.

Images are blocks, so an image in a line of text splits it, and a row of
badges is one `ImageBlock` each. A link around one, as in
`[![CI](https://example.com/badge.svg)](https://example.com)` or
`<a href="..."><img src="..."></a>`, is its `ImageBlock.link`. Of an
HTML block other than `<details>`, such as `<p align="center">`, only the
images are read.

`package:tagflow/html.dart` adds `HtmlAdapter` and `HtmlWriter`. The adapter
reads CMS and editor HTML, including the inline styles a Google Docs or Word
paste carries. The writer produces clean, escaped, semantic HTML that the
adapter reads back to the same blocks:

```dart
import 'package:tagflow/html.dart';

final document = const HtmlAdapter().parse(cmsHtml);
final html = const HtmlWriter(openLinksInNewTab: true).write(document);
```

Task items are written as disabled checkboxes, callouts as
`<aside class="callout callout-warning">` (with a `<p class="callout-title">`
for a custom title), disclosures as `<details>`, code as
`<pre><code class="language-dart">` and embeds as
`<div data-tagflow-embed="acme.chart@1">` around their children.

Every adapter and `HtmlWriter` run links and images through a
`ContentPolicy`. By default it allows only `http`, `https`, `mailto` and
relative links, no `data:` or relative images, and a bounded size. For a
person's own notes, allow what they use:

```dart
const notes = MarkdownAdapter(
  policy: ContentPolicy(
    allowedSchemes: {'http', 'https', 'mailto', 'tel', 'obsidian'},
    allowRelativeImages: true, // your app finds attachments/photo.png
  ),
);
```

`MarkdownWriter` applies no policy: it writes the URLs that the document has.
Pass a document that is neither your own nor from an adapter, such as decoded
JSON, through `ContentPolicy.apply` first.

`PlainTextWriter` turns a document into readable text for copy and share,
notifications, search indexes and model context: list markers and `[x]` for
tasks, `> ` for quotes, tab-separated table rows and image alt text.

```dart
final preview = const PlainTextWriter().write(document);
final withUrls = const PlainTextWriter(includeLinkUrls: true).write(document);
```

## Streaming an AI answer

`MarkdownStream` builds a document from Markdown as it arrives, token by
token.

```dart
final answer = MarkdownStream();
answer.updates.listen((update) => send(TagflowJson.encodePatch(update.patch)));
await answer.addStream(tokens); // closes the stream when the tokens end
print(answer.document.blocks.length);
```

- **No flicker.** Readers never see raw Markdown that later turns into
  formatting. `**bo` shows as bold and `` `cod `` as code, a link shows its
  text until its target is complete, and what is still undecided, such as a
  lone `- [` or a table header without its delimiter row, waits a moment.
- **Finished blocks stay put.** Each update is one small patch. Blocks that
  are done keep their ids and instances, so a renderer skips them.
- **Steady cost.** Only the open block is parsed again, only the last item of
  an open list, and nothing of an open code block, however long the answer
  gets.
- **Exact in the end.** After `close`, the document equals what
  `MarkdownAdapter` makes of the full text. Footnotes and reference link
  targets appear then, since their definitions usually come last.

In Flutter, `TagflowStreamView` renders `answer.updates`. To measure on your
machine, run `dart run benchmark/tagflow_benchmark.dart` in this package.

## Math

Math is TeX source in the model: a span with `Mark.math` inside text, and a
`MathBlock` on its own line.

```dart
doc([
  paragraph(['Mass is energy: ', math('E = mc^2'), '.']),
  mathBlock(r'\int_0^1 x^2 \, dx = \frac{1}{3}'),
]);
```

`MarkdownAdapter` reads every form that models and docs use, and keeps the
TeX as written (a line break inside inline math becomes a space):

| Markdown | Becomes |
| --- | --- |
| `$x^2$`, `` $`x^2`$ ``, `\(x^2\)` | a span with `Mark.math` |
| `$$x^2$$`, `\[x^2\]` (on one line or several), a ```` ```math ```` fence | a `MathBlock` |

Dollars follow pandoc's rules, may not be followed by a letter and need an
amount or brackets to be whole, so `$5 and $10`, `$HOME/bin:$PATH`,
`5$-10$ a day` and `$10 (10$)` stay text, while `$x$-axis` and `$n$th` are math.
`\$` is always a dollar.

`\(` and `\[` are also escaped brackets, so math in them needs a sign of TeX: a
command, a `^` or `_`, or, without words, an operator or brackets.
`\(x = 5\)`, `\(f(x)\)` and a single `\(x\)` are math, while `\(see below\)`,
`\[default: 5\]` and `\[BREAKING CHANGE\]` stay text. After `\[note 1\]` in the
same text, a single `\(b\)` is text too.

For text that never holds math, use `MarkdownAdapter(math: false)`. In HTML,
math is written as
`<span class="math math-inline">\(...\)</span>` and
`<div class="math math-display">\[...\]</div>` for MathJax (load its
`ui/safe` extension, as TeX can hold any link) or KaTeX to
typeset, and KaTeX output is read back as its TeX.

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

## Edit a file without rewriting it

Writing a whole document back changes bullets, wrapping and escapes the
person chose, and drops comments and link titles. A `MarkdownFile` holds a
Markdown text together with its document and changes only the source of what
was edited:

```dart
final file = MarkdownFile.parse(await disk.readAsString());
file.document; // to show, find tasks in and so on
file.frontMatter; // the YAML at the very top, as a string

final next = file.update((edit) => edit.toggleTask('b2.1'));
await disk.writeAsString(next.text); // one character is different
```

`file.apply(patch)` does the same with a `DocumentPatch` and returns a result
like `document.apply`.

- `MarkdownFile.parse(text).text` is always `text`, byte for byte.
- Checking a task changes the one character in its box, at any depth.
- Any other edit rewrites the smallest block that changed, such as one list
  item or one paragraph of a quote. Inserted blocks get the blank lines and
  the list marker that fit their place, a removed block takes the blank lines
  on one side with it, and a moved block keeps its source.
- Every edit is checked by reading the result. Where it would make something
  else read differently, more is rewritten, up to the whole text in the
  worst case.
- What the document does not hold, such as a comment, a link title or a
  reference link, is lost in the paragraph that was edited, and only there.

The document keeps its ids from edit to edit, so keep the file while it is
open. Ids of a text that is parsed again come from positions once more.

## Edit Markdown as text

For a text field with Markdown in it, `package:tagflow/editing.dart` has the
edits as functions of a text and what is selected in it:

```dart
const text = MarkdownSelection('a word', 2, 6);

text.toggle(Mark.strong).text; // a **word**
text.link('https://dart.dev').text; // a [word](https://dart.dev)
text.toggleTasks().text; // - [ ] a word
const MarkdownSelection('- one', 5).newLine().text; // "- one", then "- "
```

An edit returns the new text with its new selection, and changes nothing where
Markdown would not read the result. `markdownRuns` splits a source into pieces
that look the same, to style it. In Flutter, `TagflowMarkdownField` does all of
it.

## Syntax highlighting

`package:tagflow/code.dart` splits code into typed tokens, in pure Dart, so
a renderer can color it. `tagflow_flutter` uses it for every code block.

```dart
import 'package:tagflow/code.dart';

const highlighter = BuiltInHighlighter();
for (final token in highlighter.highlight(source, language: 'dart')) {
  print('${token.kind.name}: ${token.text}');
}
```

`BuiltInHighlighter` reads Dart, JavaScript and TypeScript, Python, JSON,
YAML, shell, Swift, Kotlin, Java, C and C++, C#, Go, Rust, HTML and XML,
CSS, SQL, Markdown and diffs. Names and aliases (`ts`, `sh`, `yml`,
`language-py`) match case-insensitively. It runs in linear time, never
throws, and its tokens always join back to the input; code in a language
it does not know comes back as one plain token. Implement `Highlighter` to
plug in your own.
