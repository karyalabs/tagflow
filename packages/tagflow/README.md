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

## Build a document

```dart
import 'package:tagflow/tagflow.dart';

final document = TagflowDocument(
  blocks: [
    HeadingBlock(id: 'title', level: 1, spans: [Span('Release notes')]),
    ParagraphBlock(
      id: 'intro',
      spans: [
        Span('Read the '),
        Span('guide', link: Uri.parse('https://example.com/guide')),
        Span(' first.', marks: {Mark.strong}),
      ],
    ),
  ],
);
```

Every renderer, adapter and codec handles the same sealed set of blocks, so a
`switch` over a `Block` is exhaustive. Content that is not built in arrives as
an `EmbedBlock` with a namespaced type such as `acme.chart@1`.

## Adapters

```dart
final fromMarkdown = const MarkdownAdapter().parse('# Hello\n\n- [x] done');
final markdown = const MarkdownWriter().write(fromMarkdown);
```

`MarkdownWriter` writes a document back as Markdown that the adapter reads
to the same blocks, so content stored as Markdown can be edited through
patches (checking a task, for example) and saved again.

`MarkdownAdapter` reads what people paste from models and docs: GitHub
alerts, task lists, tables, footnotes, `<details>` blocks (with Markdown
inside) and inline HTML such as `<sup>`, `<kbd>` and `<br>`.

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

Every adapter and the HTML writer run links and images through a
`ContentPolicy`: only `http`, `https` and `mailto` links, no `data:` images
and bounded size by default.

`PlainTextWriter` turns a document into readable text for copy and share,
notifications, search indexes and model context: list markers and `[x]` for
tasks, `> ` for quotes, tab-separated table rows and image alt text.

```dart
final preview = const PlainTextWriter().write(document);
final withUrls = const PlainTextWriter(includeLinkUrls: true).write(document);
```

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
