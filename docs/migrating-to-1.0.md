# Migrating to tagflow 1.0

This guide is for apps on `tagflow` 0.0.x and on the `1.0.0-beta` line. 1.0
is a rewrite with a new API, so neither move is a version bump: you change
the code that renders content, and you check how your content looks after.

- [Should you move, and when](#should-you-move-and-when)
- [Install it from git](#install-it-from-git)
- [What is different](#what-is-different)
- [From 0.0.x](#from-00x)
- [From 1.0.0-beta](#from-100-beta)
- [What changes without an error](#what-changes-without-an-error)
- [What has no replacement](#what-has-no-replacement)

## Should you move, and when

**1.0 is not released.** It lives on the `rebuild` branch, and its API can
still change. pub.dev has a `1.0.0-dev.0` of `tagflow` and
`tagflow_flutter`, but that is an early snapshot and does not match this
guide.

| You are on | Do this |
| --- | --- |
| 0.0.x, in production | Stay. `^0.0.8` never picks up 1.0, and the `stable` branch still takes fixes. Try 1.0 on a branch, and move once it is on pub.dev. |
| 0.0.x, and your content needs its CSS, classes or merged table cells | Read [What has no replacement](#what-has-no-replacement) first. 1.0 may not suit that content. |
| 1.0.0-beta | **Pin the exact version today** (see below). 1.0 replaces this line, so plan to move. |
| 1.0.0-beta, and a server sends you native JSON | Pin, and plan the server change with the app change. The JSON format is new. |

### Pin the beta now

`tagflow: ^1.0.0-beta.2`, which the beta README suggests, no longer gives you
the beta. Pub sorts `1.0.0-dev.0` after `1.0.0-beta.2`, so with Dart 3.14 the
next `pub upgrade` installs the rewrite and your app stops compiling. Pin both
packages without the caret:

```yaml
dependencies:
  tagflow: 1.0.0-beta.2
  tagflow_table: 1.0.0-beta.1 # beta.2 of this package was never published
```

The beta docs said that `package:tagflow/legacy.dart`, `converters:` and
`TagflowOptions` would keep working until 2.0. That no longer holds. 1.0 does
not have them, and `dart fix` has no fixes for this move.

### Requirements

1.0 needs **Flutter 3.50 and Dart 3.14** or later. The old lines need only
Dart 3.9.

Flutter 3.50 deprecates `package:flutter/material.dart` in favor of
`package:material_ui`. The snippets below that use Material compile with
either one.

## Install it from git

Remove `tagflow_table`, then point every tagflow package at the same branch:

```yaml
dependencies:
  tagflow: any
  tagflow_flutter: any

dependency_overrides:
  tagflow:
    git:
      url: https://github.com/karyalabs/tagflow.git
      ref: rebuild
      path: packages/tagflow
  tagflow_flutter:
    git:
      url: https://github.com/karyalabs/tagflow.git
      ref: rebuild
      path: packages/tagflow_flutter
```

The overrides are required. `tagflow_flutter` asks for `tagflow` by version,
so with plain git dependencies pub either refuses to resolve them or quietly
takes the old `tagflow` snapshot from pub.dev.

- `ref: rebuild` moves. Use a commit hash as the `ref` to stay on one version.
- For LaTeX math, add `tagflow_math` in both places, with
  `path: packages/tagflow_math`.
- For the keyboard reader, add `tagflow_kata` in both places, with
  `path: packages/tagflow_kata`.
- A server or CLI that only needs the document model can depend on `tagflow`
  by git directly, with no override. It no longer needs Flutter.

When 1.0 is on pub.dev, replace all of this with two version constraints.

## What is different

Before, one widget took HTML and did everything. Now there are two steps, in
two packages:

1. `tagflow` turns HTML, Markdown or JSON into a `TagflowDocument`. It is pure
   Dart.
2. `tagflow_flutter` shows a document with `TagflowView`.

A document is a list of typed blocks, such as `HeadingBlock`, `ListBlock` and
`TableBlock`. Text inside a block is a flat list of `Span`s with marks (bold,
code and so on) and an optional link. HTML tags, classes and styles are gone
once the HTML is parsed.

```dart
import 'package:tagflow/html.dart'; // HtmlAdapter, HtmlWriter
import 'package:tagflow/tagflow.dart'; // the document, MarkdownAdapter, JSON
import 'package:tagflow_flutter/tagflow_flutter.dart'; // TagflowView
```

Three class names stayed but mean something new, so read the errors around
them with care:

| Name | Before | Now |
| --- | --- | --- |
| `TagflowTheme` | styles by HTML tag and CSS selector | fixed fields: `paragraphStyle`, `linkStyle`, `blockSpacing` and so on |
| `TagflowScope` | carried `TagflowOptions` | sets the theme, registry, image loading and words for all views below it |
| `TagflowDocument` | (beta) `id`, `children`, `metadata` | `blocks` and an integer `revision` |

`tagflow` also exports a `TableCell`. If you use it in a file that imports
Flutter's widgets, add `hide TableCell` to the Flutter import.

## From 0.0.x

### Show HTML

Before:

```dart
Tagflow(
  html: html,
  options: TagflowOptions(
    linkTapCallback: (url, attributes) => launchUrl(Uri.parse(url)),
    selectable: const TagflowSelectableOptions(enabled: true),
  ),
)
```

After, parse once and keep the document. `TagflowView` does not parse or cache
for you, so do not call `parse` in `build`:

```dart
class ArticleBody extends StatefulWidget {
  const ArticleBody({required this.html, super.key});

  final String html;

  @override
  State<ArticleBody> createState() => _ArticleBodyState();
}

class _ArticleBodyState extends State<ArticleBody> {
  static const _adapter = HtmlAdapter();

  late TagflowDocument _document = _adapter.parse(widget.html);

  @override
  void didUpdateWidget(ArticleBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.html != widget.html) {
      _document = _adapter.parse(widget.html);
    }
  }

  @override
  Widget build(BuildContext context) =>
      TagflowView(document: _document, onLink: launchUrl);
}
```

`onLink` gets a `Uri` and not the attributes of the `<a>` tag.

For selection with handles and a copy menu, as before, wrap the view:

```dart
SelectionArea(child: TagflowView(document: document, onLink: launchUrl))
```

`TagflowView(selectable: true)` also exists, but it has no handles and no
menu, so on a phone it is of little use on its own.

### Allow your link schemes and relative URLs

0.0.x passed every `href` to your callback. 1.0 keeps only `http`, `https` and
`mailto` links, and drops images with a relative URL. If your content has
phone links, links into your app or relative URLs, say so:

```dart
final adapter = HtmlAdapter(
  policy: ContentPolicy(
    allowedSchemes: const {'http', 'https', 'mailto', 'tel', 'myapp'},
    baseUrl: Uri.parse('https://example.com/articles/'),
  ),
);
```

Without a `baseUrl`, relative links stay as they are, and
`allowRelativeImages: true` does the same for images. Your app then has to
find them.

### Theme

0.0.x read the Material theme by itself. 1.0 does not depend on Material, so
you map your theme once and put it above your app.

Before:

```dart
Tagflow(
  html: html,
  theme: TagflowTheme.fromTheme(Theme.of(context)),
)
```

After, a mapping you can copy:

```dart
TagflowTheme tagflowThemeFrom(ThemeData theme) {
  final colors = theme.colorScheme;
  final palette = theme.brightness == Brightness.dark
      ? TagflowPalette.dark
      : TagflowPalette.light;
  return TagflowTheme.from(
    body: theme.textTheme.bodyMedium!,
    palette: palette.copyWith(
      ink: colors.onSurface,
      muted: colors.onSurfaceVariant,
      line: colors.outlineVariant,
      wash: colors.surfaceContainerHighest,
      accent: colors.primary,
    ),
  );
}
```

```dart
MaterialApp(
  builder: (context, child) => TagflowScope(
    theme: tagflowThemeFrom(Theme.of(context)),
    child: child!,
  ),
  home: home,
)
```

Do not skip this step. Without a theme, a view picks light or dark from the
*platform*, not from your app's `ThemeMode`. A light app on a phone in dark
mode then gets light text on a light page.

Headings are smaller than before: 1.75 times the body size for `h1`, where
0.0.x used Material's `displayLarge`. Pass `headingScale` to
`TagflowTheme.from`, or set `headingStyles` with `copyWith`.

### Custom converters

A converter matched a tag. A registry builder matches a block type.

Before:

```dart
class QuoteConverter extends ElementConverter<TagflowElement> {
  const QuoteConverter();

  @override
  Set<String> get supportedTags => {'blockquote'};

  @override
  Widget convert(
    TagflowElement element,
    BuildContext context,
    TagflowConverter converter,
  ) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: converter.convertChildren(element.children, context),
      ),
    ),
  );
}
```

```dart
Tagflow(html: html, converters: const [QuoteConverter()])
```

After:

```dart
final registry = const TagflowRegistry().override<QuoteBlock>(
  (context, block) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: context.renderAll(block.children),
    ),
  ),
);
```

Pass it as `TagflowView(registry: registry)`, or to `TagflowScope` for the
whole app. Make it once, in a top-level `final` or a state field, and not in
`build`, where new closures make every block build again each time.

- `context.renderAll(blocks)` and `context.render(block)` show child blocks.
- `context.text(spans)` shows the text of a block with its marks and links.
- `context.builtIn(block)` gives the default widget, to wrap it.
- `context.buildContext` is the Flutter `BuildContext`.

If two builders match, the one added **last** wins. In 0.0.x the first
converter in the list won.

### Custom tags, classes and selectors

Tags, attributes and classes do not survive parsing, so change the HTML before
you parse it. `package:html`, which tagflow already uses, gives you real CSS
selectors. Add `html: ^0.15.5` to your dependencies.

Before, for `<my-card data-id="7">`:

```dart
class CardConverter extends ElementConverter<TagflowElement> {
  const CardConverter();

  @override
  Set<String> get supportedTags => {'my-card'};

  @override
  Widget convert(
    TagflowElement element,
    BuildContext context,
    TagflowConverter converter,
  ) => MyCard(
    id: element['data-id'],
    child: Column(
      children: converter.convertChildren(element.children, context),
    ),
  );
}
```

After, turn the tag into an embed, and give the embed a builder. An embed type
must contain a dot:

```dart
import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:tagflow/html.dart';
import 'package:tagflow/tagflow.dart';

TagflowDocument parseCmsHtml(String source) {
  final body = html_parser.parse(source).body!;
  for (final card in body.querySelectorAll('my-card')) {
    final embed = dom.Element.tag('div')
      ..attributes['data-tagflow-embed'] = 'acme.card'
      ..attributes['data-tagflow-attributes'] = jsonEncode({
        'id': card.attributes['data-id'],
      });
    card
      ..reparentChildren(embed)
      ..replaceWith(embed);
  }
  for (final note in body.querySelectorAll('div.note')) {
    note.classes.addAll(['callout', 'callout-note']);
  }
  return const HtmlAdapter(
    policy: ContentPolicy(allowedEmbedTypes: {'acme.card'}),
  ).parse(body.innerHtml);
}
```

```dart
final registry = const TagflowRegistry().withEmbeds({
  'acme.card': (context, block) => MyCard(
    id: block.attributes['id'],
    child: context.renderAll(block.children),
  ),
});
```

The second loop shows the shortcut for callouts: a `div` or `aside` with the
classes `callout callout-note` (or `tip`, `important`, `warning`, `caution`)
becomes a `CalloutBlock`, which has a built-in look.

`allowedEmbedTypes` matters for content you do not control. Without it, any
author can write the `data-tagflow-embed` attribute and reach your builders.

### Videos and frames

`iframe`, `video` and `audio` are dropped, unless you ask for placeholders.
A placeholder carries the URL, so you can show your own player:

```dart
final document = const HtmlAdapter(
  policy: ContentPolicy(keepPlaceholders: true),
).parse(html);

final registry = const TagflowRegistry().withEmbeds({
  EmbedBlock.unsupported: (context, block) => switch (block.attributes) {
    {'source': 'iframe' || 'video', 'url': final String url} => MyPlayer(
      Uri.parse(url),
    ),
    _ => const SizedBox.shrink(),
  },
});
```

### Tables

Before:

```dart
Tagflow(html: html, converters: const [TagflowTableConverter()])
```

After: nothing. Tables are built in, scroll sideways when they are too wide,
and take their look from `tableBorder` and `codeBlockBackground` (the header
row) on the theme. Remove `tagflow_table`.

Merged cells are the exception. 1.0 has none: a cell with a `colspan` or
`rowspan` shows in its first slot, and the other slots it covered are empty.
Every cell stays in its column. If your tables need merged cells, stay on
0.0.x or change the tables.

### Render only part of the HTML

Before:

```dart
Tagflow(
  html: html,
  options: const TagflowOptions(
    renderBoundary: TagflowRenderBoundary.comment(end: 'end-of-mobile'),
  ),
)
```

After, cut the string. The HTML parser closes the tags left open:

```dart
final visible = html
    .split(RegExp(r'<!--\s*end-of-mobile\s*-->', caseSensitive: false))
    .first;
```

### Limit the size of images

`maxImageWidth` becomes a builder around the default image:

```dart
final registry = const TagflowRegistry().override<ImageBlock>(
  (context, block) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: context.builtIn(block),
    ),
  ),
);
```

### Old name to new name (0.0.x)

| 0.0.x | 1.0 |
| --- | --- |
| `Tagflow(html: ...)` | `HtmlAdapter().parse(html)`, then `TagflowView(document: ...)` |
| `TagflowParser` | `HtmlAdapter` |
| `TagflowNode`, `TagflowElement`, `TagflowImgElement`, `TagflowTableElement` | `Block` and its subclasses, and `Span` for text |
| `TagflowOptions` | arguments of `TagflowView`; app-wide settings on `TagflowScope` |
| `linkTapCallback` | `onLink`, with a `Uri` and no attributes |
| `selectable: TagflowSelectableOptions(enabled: true)` | `SelectionArea` around the view |
| `imageLoadingBuilder`, `imageErrorBuilder` | none needed: 0.0.x never called them, and 1.0 shows a box with the alt text. Use `override<ImageBlock>` for your own |
| `maxImageWidth`, `maxImageHeight` | `override<ImageBlock>` |
| `enableImageCache` | `TagflowScope(imageResolver: ...)`, for example `(image) => CachedNetworkImageProvider('${image.url}')` in a function that stays the same between builds |
| `renderBoundary` | cut the string before you parse it |
| `errorBuilder`, `loadingBuilder` | none: parsing HTML is synchronous and does not fail |
| `debug` | none: print `TagflowJson.encodeDocument(document)` |
| `converters:`, `ElementConverter`, `TagflowConverter` | `TagflowRegistry` |
| `supportedTags` | the block type of `override<...>()`, or `package:html` for selectors |
| `converter.convertChildren(...)` | `context.renderAll(block.children)` |
| `resolveStyle(...)` | `context.theme` |
| `TagflowTheme.fromTheme(...)` | `TagflowTheme.from(...)` with your own mapping |
| `TagflowTheme.article(...)` | `TagflowTheme.from(body: ..., heading: ..., code: ...)` |
| `TagflowTheme.raw(...)`, `additionalStyles`, `TagflowStyle` | the fields of `TagflowTheme`; no selectors |
| `TagflowThemeProvider` | `TagflowScope(theme: ...)` |
| `TagflowTableConverter`, `TagflowTableCellConverter` | built in |
| `StyleParser`, `StyledContainer`, `TagflowSelectableAdapter` | none |

## From 1.0.0-beta

The idea is the one you know: an adapter makes a document, and a registry
renders it. The document model, the JSON and most names are new. If you still
use `converters:` or `legacy.dart`, the [0.0.x section](#from-00x) covers
those.

### Show content

Before:

```dart
Tagflow.html(html: html)
Tagflow.markdown(markdown: answer)
Tagflow.document(document)
```

After, there is one view, and you parse:

```dart
TagflowView(document: const HtmlAdapter().parse(html))
TagflowView(document: const MarkdownAdapter().parse(answer))
TagflowView(document: document)
```

In an app, parse in a state object and not in `build`, as `ArticleBody`
[above](#show-html) does. The beta widget parsed only when its input changed;
`TagflowView` leaves that to you.

### Build documents

Text is no longer a node with an id of its own, and links and bold are not
nodes at all. `package:tagflow/build.dart` assigns the ids you leave out.

Before:

```dart
final document = TagflowDocument.validated(
  id: 'checklist',
  children: [
    TagflowDocumentNode.heading(
      id: 'title',
      level: 1,
      children: [
        TagflowDocumentNode.text(id: 'title.text', text: 'Release checklist'),
      ],
    ),
    TagflowDocumentNode.paragraph(
      id: 'status',
      children: [
        TagflowDocumentNode.text(id: 'status.text', text: 'Revision 1'),
      ],
    ),
  ],
);
```

After:

```dart
final document = doc([
  heading(1, 'Release checklist', id: 'title'),
  paragraph(['Revision ', bold('1')], id: 'status'),
  bullets([task('Run validate', id: 'task-1')], id: 'tasks'),
]);
```

A document has no `id`, `metadata` or `source`. Keep those next to it.

### Registry

Before:

```dart
final registry = TagflowComponentRegistry(
  overrides: {
    TagflowNodeKind.heading: (context, node) => MyHeading(
      level: node.level!,
      child: context.renderBlockContent(node),
    ),
  },
  customComponents: {
    'card': (context, node) => MyCard(
      id: node.metadata['id'],
      child: context.renderBlockContent(node),
    ),
  },
  extensions: [tagflowTableComponents()],
);
```

After:

```dart
final registry = const TagflowRegistry()
    .override<HeadingBlock>(
      (context, block) => MyHeading(
        level: block.level,
        child: context.text(
          block.spans,
          style: context.theme.headingStyle(block.level),
        ),
      ),
    )
    .withEmbeds({
      'acme.card': (context, block) => MyCard(
        id: block.attributes['id'],
        child: context.renderAll(block.children),
      ),
    })
    .extend(chartComponents);
```

- Each builder gets the typed block, so `block.level` is never null.
- `context.renderAll` takes blocks and `context.text` takes spans. Together
  they replace `renderBlockContent` and `renderChildren`.
- Custom types need a dot: `card` becomes `acme.card`. An embed without a
  builder shows nothing, its children included. Use `withFallback` to change
  that.
- When two extensions build the same block, the **first** one wins. In the
  beta the last one won.

For HTML, `htmlTag` and `htmlAttributes` are gone. Turn your tags into embeds
before you parse, as in [Custom tags](#custom-tags-classes-and-selectors).

### Theme

Before:

```dart
Tagflow.html(
  html: html,
  renderTheme: const TagflowRenderTheme(
    h1Style: TextStyle(fontSize: 28),
    linkStyle: TextStyle(color: Colors.teal),
    paragraphSpacing: 12,
  ),
)
```

After, start from a whole theme, such as the one from `tagflowThemeFrom` in
the [0.0.x section](#theme), and change what you need. You need that function
here too, since 1.0 does not read the Material theme either:

```dart
tagflowTheme.copyWith(
  headingStyles: [
    for (final size in const [28.0, 24.0, 20.0, 18.0, 16.0, 14.0])
      TextStyle(fontSize: size, fontWeight: FontWeight.w700),
  ],
  linkStyle: const TextStyle(color: Colors.teal),
)
```

A `TagflowRenderTheme` was merged over the defaults. A `TagflowTheme` is
complete: each style you set replaces the old one, color included.

### Taps on blocks

Before:

```dart
Tagflow.document(
  document,
  viewOptions: TagflowViewOptions(
    nodeTapCallback: (details) => openDetails(details.node.id),
    tapTargetKinds: const {TagflowNodeKind.callout},
  ),
)
```

After, wrap the blocks you want to tap. `InkWell` keeps them reachable by
keyboard and screen reader; it needs a `Material` above it:

```dart
final registry = const TagflowRegistry().decorate(
  (context, block, child) => block is CalloutBlock
      ? InkWell(onTap: () => openDetails(block.id), child: child)
      : child,
);
```

For links, tasks and images use `onLink`, `onTask` and `onImage` on the view.

### Stream an answer

Before:

```dart
final stream = TagflowMarkdownStream();

@override
void initState() {
  super.initState();
  stream.addStream(widget.tokens);
}
```

```dart
TagflowMarkdownStreamView(stream: stream)
```

After, `initState` stays the same:

```dart
final stream = MarkdownStream();
```

```dart
TagflowStreamView.markdown(stream)
```

It shows what the stream has read so far, so a view that is built late, or
scrolled back into a list after the answer ended, has all of it. Pass another
stream to show another answer. For any other stream of updates, use
`TagflowStreamView(updates: ..., initial: ...)`.

`MarkdownStream` is not a `ChangeNotifier`. Where you used `ListenableBuilder`,
use a `StreamBuilder` on `stream.updates`.

### Patches

Before:

```dart
final next = document.applyPatches([
  TagflowDocumentPatch.replaceNode(nodeId: 'status', node: newStatus),
  TagflowDocumentPatch.insertBefore(siblingNodeId: 'tasks', nodes: [notice]),
  TagflowDocumentPatch.removeNode(nodeId: 'task-1'),
]);
```

After:

```dart
final patch = document.edit(
  (e) => e
    ..replace('status', paragraph('Revision 2'))
    ..insertBefore('tasks', paragraph('Freeze starts today.'))
    ..append(task('Tag the release'), to: 'tasks')
    ..remove('task-1'),
);
final result = document.apply(patch);
if (result.isChanged) document = result.value!;
```

`edit` throws when it names a missing block, as `applyPatch` did. `apply` does
not throw. It returns a result, and a patch made for another revision comes
back as `stale`. The beta left that check to you.

To save an edit in the Markdown file it came from, use a `MarkdownFile`: it
changes the lines you edited and leaves the rest of the file as it is.

### Native JSON

The two formats do not mix, and there is no converter. Old JSON fails to
decode with a `DecodeException`, so nothing renders wrong by accident. If you
stored beta JSON, convert it with the table below, or parse the original HTML
or Markdown again.

Before:

```json
{
  "id": "announcement-42",
  "schemaVersion": 1,
  "revision": "cms-7",
  "blocks": [
    {"id": "title", "kind": "heading", "attributes": {"level": 1}, "children": [
      {"id": "title.text", "kind": "text", "text": "Structured update"}
    ]},
    {"id": "intro", "kind": "paragraph", "children": [
      {"id": "intro.0", "kind": "text", "text": "Read the "},
      {"id": "intro.1", "kind": "link",
        "attributes": {"url": "https://example.com"},
        "children": [
          {"id": "intro.1.0", "kind": "text", "text": "notes",
            "attributes": {"semantics": ["strong"]}}
        ]}
    ]}
  ]
}
```

```dart
final document = const TagflowNativeBlockAdapter().adapt(
  const TagflowNativeBlockCodec().decodeDocument(json),
);
```

After:

```json
{
  "format": "tagflow.document",
  "version": 1,
  "revision": 7,
  "body": {
    "blocks": [
      {"type": "heading", "id": "title", "level": 1,
        "spans": ["Structured update"]},
      {"type": "paragraph", "id": "intro", "spans": [
        "Read the ",
        {"text": "notes", "marks": ["strong"], "link": "https://example.com"}
      ]}
    ]
  }
}
```

```dart
final document = const ContentPolicy().apply(TagflowJson.decodeDocument(json));
```

Decoding does **not** apply a content policy, which `TagflowNativeBlockAdapter`
did. Call `ContentPolicy.apply` yourself for anything you did not write.

| Beta JSON | 1.0 JSON |
| --- | --- |
| `kind`, with fields under `attributes` | `type`, with fields next to it |
| string `revision` | integer `revision`, which patches are checked against |
| `text`, `inlineCode` and `link` blocks | entries of `spans`, with `marks` and `link` |
| `semantics`: `strong`, `emphasis`, `underline`, `deleted`, `code`, `superscript`, `subscript` | `marks`: the same names, but `deleted` is `strikethrough` |
| `semantics`: `highlight`, `small` | none |
| `list` with `startIndex`, `listItem` | `list` with `start` and `items`, `item` |
| `blockquote`, `codeBlock`, `horizontalRule` | `quote`, `code`, `divider` |
| `callout` tones `info`, `success`, `warning`, `danger`, `neutral` | `note`, `tip`, `warning`, `caution`; use `note` for `neutral` |
| `disclosure` with a `disclosureSummary` child | `disclosure` with `summary` spans |
| `table`, `tableRow`, `tableCell` | `table` with `columns`, `headerRows` and `rows` of cells; no spans |
| `tableCaption`, `descriptionList` and its parts | paragraphs |
| `container` | none: put its children in its place |
| `custom` with `attributes.type` | the type itself, such as `"type": "acme.card"` |

Patches are new as well: see `TagflowJson.encodePatch` and `decodePatch`. For
JSON from a model, `TagflowJson.decodeBlocks(json, assignIds: true)` accepts
blocks without ids.

### Old name to new name (beta)

| 1.0.0-beta | 1.0 |
| --- | --- |
| `Tagflow.html`, `Tagflow.markdown`, `Tagflow.document` | `TagflowView(document: ...)` |
| `TagflowHtmlAdapter`, `TagflowMarkdownAdapter` | `HtmlAdapter` (in `package:tagflow/html.dart`), `MarkdownAdapter` |
| `TagflowHtmlNodeIdStrategy`, `data-tagflow-id` | the `id` attribute of the element, always read |
| `TagflowMarkdownRawHtmlBehavior` | none |
| `TagflowDocumentNode`, `TagflowNodeKind` | `Block` and its subclasses |
| `TagflowInlineSemantic` | `Mark` |
| `TagflowPresentation`, `TagflowMetadata`, `TagflowSourceInfo` | none |
| `document.nodeById`, `containsNodeId` | `document.find`, `contains` |
| `TagflowDocument.validated`, `validateUniqueNodeIds` | the plain constructor, which always checks |
| `TagflowDocumentPatch`, `applyPatch`, `applyPatches` | `DocumentPatch`, `document.edit`, `document.apply` |
| `TagflowNativeBlockCodec`, `TagflowNativeBlockAdapter` | `TagflowJson`, then `ContentPolicy.apply` |
| `TagflowMarkdownStream`, `TagflowMarkdownStreamView` | `MarkdownStream`, `TagflowStreamView` |
| `TagflowMarkdownStreamUpdate.patches` | `DocumentUpdate.patch` |
| `TagflowComponentRegistry` | `TagflowRegistry` |
| `overrides:`, `customComponents:`, `fallbackBuilder:` | `.override<...>()`, `.withEmbeds()`, `.withFallback()` |
| `TagflowComponentContext.renderBlockContent`, `renderChildren` | `TagflowBlockContext.renderAll`, `text` |
| `TagflowRenderTheme`, `TagflowRenderThemeScope` | `TagflowTheme`, `TagflowScope(theme: ...)` |
| `TagflowContentPolicy` | `ContentPolicy` |
| `unsupportedBehavior: preservePlaceholder` | `keepPlaceholders: true` |
| `maxNodes` | `maxBlocks` |
| `blockedTags` | `HtmlAdapter(blockedTags: ...)` |
| `allowedTags`, `allowRelativeUrls`, `allowInlineStyles` | none |
| `decideUrl` | `policy.link(url)`, `policy.image(url)`, null when rejected |
| `TagflowViewOptions` | arguments of `TagflowView` |
| `linkTapCallback` | `onLink` |
| `nodeTapCallback`, `tapTargetKinds` | `TagflowRegistry.decorate` |
| `imageLoadingBuilder`, `imageErrorBuilder`, `maxImageWidth`, `maxImageHeight` | `override<ImageBlock>` |
| `errorBuilder` | none: catch `DecodeException` where you decode JSON |
| `renderBoundary` | [cut the string](#render-only-part-of-the-html) |
| `TagflowCodeBlockOptions.highlighter` | built in; `TagflowScope(highlighter: ...)` for your own, which returns tokens, not `TextSpan`s |
| `TagflowCodeBlockOptions.showCopyButton` | always on |
| `TagflowCodeBlockOptions.onCopy` | `onCopyCode`, which now does the copying |
| `tagflowTableComponents(...)`, `TagflowTableBorder` | built in; `tableBorder` on the theme |

## What changes without an error

These compile and run, so look for them.

**From both lines**

- **Dark mode follows the platform** unless you set a theme. Set one.
- **Text outside a `Material`** picks up Flutter's fallback style: large and
  underlined in yellow. Put the view in a `Scaffold` or set a theme.
- **Styles are ignored.** Text and background colors, `text-align` (outside
  table cells), font sizes, `<mark>`, `<small>` and `<font>` have no effect.
  Bold, italic, underline, strikethrough, superscript and subscript still
  work, also from a `style` attribute.
- **An image in a paragraph or heading splits it.** Images are blocks, so text
  before and after one becomes two paragraphs. A link around an image is its
  `ImageBlock.link`.
- **Empty paragraphs disappear**, including `<p>&nbsp;</p>` used as a spacer.
- **Code blocks are highlighted** and have a header with a Copy button. To turn
  the colors off, use `TagflowScope(highlighter: const PlainHighlighter())`,
  from `package:tagflow/code.dart`.
- **URLs are normalized.** `onLink` gets a parsed `Uri`, so
  `HTTPS://Example.com/a b` arrives as `https://example.com/a%20b`. Compare
  parsed URLs, not strings. Links such as `#section` and `/page` arrive as
  relative `Uri`s when the policy has no `baseUrl`.
- **There is no space around the content.** Add a `Padding`.
- **Golden tests** of rendered content all change.

**From 0.0.x**

- **Links with other schemes** (`tel:`, `sms:`, your own) become plain text
  until you [allow them](#allow-your-link-schemes-and-relative-urls).
- **Content that was hidden can appear.** 0.0.x showed nothing for tags it did
  not know, such as `<figure>`, `<center>`, `<details>` and custom tags. 1.0
  shows what is inside them. Forms, scripts, styles and frames stay hidden.
- **Ordered lists** honor `start`. 0.0.x always counted from 1.
- **Very large content is cut.** Blocks nested deeper than 64 levels, and those
  after the first 50,000, are dropped. Change `maxDepth` and `maxBlocks` on
  the policy.

**From 1.0.0-beta**

- **HTML blocks in Markdown are dropped**, except `<details>` and images. Of a
  `<table>` or `<p align="center">` in a README only the images stay, with
  their links and sizes. Tags inside a line of text, such as `<b>`, `<sup>`,
  `<br>`, `<a>` and `<img>`, still work.
- **Markdown math is read as math.** `$x$` becomes a formula, shown as TeX
  source without `tagflow_math`, and so do `\(x\)` and `\[ x^2 \]`. Prices such
  as `$5 and $10` and escaped brackets such as `\[note\]` stay text. Turn it off
  with `MarkdownAdapter(math: false)`.
- **`> [!NOTE]` and footnotes** now render as callouts and footnotes.
- **Ids are different.** Generated ids were paths such as `0.1`; now they are
  `b0`, `b1` and `b1.0`. The HTML `id` of a paragraph, heading, list or other
  block is used; the `id` of a `<div>` or `<section>` around blocks is lost.
  `data-tagflow-id` is not read. A duplicate id quietly becomes a generated one,
  where the beta threw. Check anything that stored an id.
- **Selected text is copied line by line**, with list markers, and an image
  adds nothing to it. Wrap one in a `TagflowSelectable` from
  `override<ImageBlock>` to have its alt text copied.
- **Without a theme, a view follows the text around it** to be dark or light,
  not the platform's brightness.
- **`onCopyCode` replaces the copy.** The beta called `onCopy` after it wrote
  to the clipboard. Now your callback has to write to it.
- **The depth limit is 64 blocks**, where it was 128 elements.

## What has no replacement

If you depend on one of these, stay on your current version or open an issue
that says what you use it for.

- Merged table cells (`colspan`, `rowspan`), row separators, and cell padding
  and spacing for tables.
- CSS: colors, sizes, margins, flex layout, classes and selectors in themes.
- Highlighted (`<mark>`) and small text.
- Reading the original tag, attributes or classes of a block.
- Metadata on blocks or documents. Only an `EmbedBlock` carries your data.
- Raw HTML blocks inside Markdown, whether adapted or shown as text, except
  for their images.
- A widget-level `errorBuilder`.
- Old JSON: there is no converter for the beta format.
- `package:tagflow/legacy.dart`, and running old converters next to the new
  registry. You move all converters at once.
