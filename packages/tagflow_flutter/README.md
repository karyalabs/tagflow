# tagflow_flutter

Renders [`tagflow`](../tagflow) documents as native Flutter widgets.

> Do you use the `Tagflow` widget from `tagflow` `0.0.x` or `1.0.0-beta`? This
> package replaces it, and `tagflow_table`. See
> [Migrating to tagflow 1.0](../../docs/migrating-to-1.0.md).

```dart
TagflowView(
  document: document,
  onLink: (uri) => launchUrl(uri),
)
```

The [example app](example) is a tour built on the widgets library alone:
a live Markdown editor, a streamed AI answer with math, a page built in
Dart, an HTML article under the content policy, a whole book in a sliver,
and the keyboard reader from `tagflow_kata`. Run it with `flutter run` in
`example/`, and copy from its [themes](example/lib/look.dart) and
[registry](example/lib/registry.dart).

## Set up once

`TagflowScope` decides how every view below it renders. All of it is
optional, and scopes nest:

```dart
TagflowScope(
  theme: TagflowTheme.from(palette: TagflowPalette.dark),
  registry: tagflowMath, // typeset math, from package:tagflow_math
  imageResolver: loadImage,
  strings: const MyTranslations(),
  child: const MyApp(),
)

ImageProvider loadImage(ImageBlock image) =>
    CachedNetworkImageProvider('${image.url}');
```

What differs from view to view stays on the view: `onLink`, `onTask`,
`onImage`, `onCopyCode` and `selectable`.

## Theme

A theme needs only what makes your typography yours. Heading sizes, code,
captions and spacing follow from it:

```dart
TagflowTheme.from(
  body: const TextStyle(fontFamily: 'Literata', fontSize: 18, height: 1.6),
  heading: const TextStyle(fontFamily: 'Inter', letterSpacing: -0.4),
  palette: TagflowPalette.light.copyWith(accent: brand),
)
```

Every token is also a plain field, so `copyWith` changes any one of them.
The package depends on no design system: it uses the widgets library alone,
and without a theme it follows the ambient `DefaultTextStyle`, in dark or
light colors as the color of that text asks for.

## Change what renders

`TagflowRegistry` decides which widget renders each block: your overrides,
then extensions, then the built-ins, then a fallback. The order holds at
every depth.

```dart
final registry = const TagflowRegistry()
    .override<HeadingBlock>((context, block) => MyHeading(block))
    .withEmbeds({'acme.chart@1': (context, block) => MyChart(block)})
    .overrideSpans(
      (context, span, style) => span.link?.scheme == 'user'
          ? WidgetSpan(child: UserChip(span.text))
          : null, // everything else renders as usual
    )
    .decorate((context, block, child) => Commentable(block.id, child: child))
    .extend(tagflowMath);
```

Build on the default instead of starting over: `context.builtIn(block)`
renders it, and `TagflowCodeBlock` and `TagflowDisclosure` are public. A
link stays a link whatever an `overrideSpans` builder makes of it.

## Stream an answer

```dart
final stream = MarkdownStream();
tokens.listen(stream.add, onDone: stream.close);

TagflowStreamView.markdown(stream)
```

Text shows formatted from its first character, new blocks fade in (unless
the platform asks for reduced motion), and an update rebuilds only the
blocks it touches. Another `MarkdownStream` in the same place starts over.
For an answer that arrives as patches from a server, give the view any
stream of `DocumentUpdate`s instead: `TagflowStreamView(updates: updates)`.

## Write Markdown

`TagflowMarkdownField` is a text field that looks like the page while a person
writes it. Headings are large, bold text is bold, code is colored, and every
character of the source stays where it was typed.

```dart
final note = TagflowMarkdownController(text: '# Groceries\n\n- [ ] ');

TagflowMarkdownField(
  controller: note,
  placeholder: 'Write something',
  onChanged: save,
)
```

Enter goes on with the list or quote, Tab moves an item in, and a URL pasted
over a word makes it a link. The usual shortcuts work, such as Cmd or Ctrl
with B, I and K. For a toolbar, change the text with `edit`:

```dart
TextFieldTapRegion(
  child: MyButton(
    'Bold',
    onTap: () => note.edit((it) => it.toggle(Mark.strong)),
  ),
)
```

The edits, such as `toggleTasks`, `link` and `indent`, are plain functions in
`package:tagflow/editing.dart`. The field brings no design system, so pass
`selectionControls` and `contextMenuBuilder` from yours for handles and a menu
on touch screens.

## Long documents

`TagflowSliver` builds only the blocks in view, next to your own slivers:

```dart
CustomScrollView(
  slivers: [
    SliverPadding(
      padding: const EdgeInsets.all(16),
      sliver: TagflowSliver(document: document, onLink: launchUrl),
    ),
  ],
)
```

## What you get

- **Code** is highlighted in about twenty languages, with a language label
  and a Copy button. `TagflowTheme.codeTheme` sets the colors,
  `TagflowScope.highlighter` the highlighter (`PlainHighlighter` turns it
  off).
- **Tables** size columns to their content and scroll sideways when they
  are too wide.
- **Images** scale to fit, keep their aspect ratio, and show their alt text
  while loading.
- **Selection** copies blocks on lines of their own, and tables in a form
  that spreadsheets take. Put a `SelectionArea` around the view, or set
  `selectable`. `TagflowSelectable` gives a widget of your own, such as a
  chip or a chart, the text it copies as.
- **Keyboard** focus reaches every link, task, summary, image and Copy
  button with Tab, with a visible outline. `TagflowHighlight` shows that
  outline for a cursor of your own.
- **Tasks** can be checked: `onTask` reports the item, and
  `document.edit((e) => e.toggleTask(item.id))` makes the change.
- **State** such as an open disclosure survives updates, since every block
  is keyed by its id.
- **Semantics** cover headings and their level, list positions, checked
  tasks, links, images, tables and expanded disclosures. Translate the
  words with `TagflowStrings`.
