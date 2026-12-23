# Changelog

## Unreleased

- `TagflowMarkdownField`, a text field that shows Markdown the way it will
  read while a person writes it. Enter goes on with lists and quotes, Tab
  moves items in, a URL pasted over text makes a link, and the usual
  shortcuts and undo work. `TagflowMarkdownController` holds the text, and its
  `edit` makes the changes of a toolbar.
- A [migration guide](../../docs/migrating-to-1.0.md) for apps on `0.0.x` and
  `1.0.0-beta`.
- **Breaking:** no design system dependency. tagflow_flutter now uses only
  `package:flutter/widgets.dart`, so apps built without Material no longer
  pull it in.
  - `TagflowTheme` is a plain class, not a `ThemeExtension`.
    `TagflowTheme.from` replaces `fromTheme`: it derives every token from a
    body style, a heading style, a code style and a `TagflowPalette`.
  - `selectable` uses a `SelectableRegion` with no toolbar; wrap the view
    in your own selection area for one.
- `TagflowScope` sets the theme, registry, code highlighter, image resolver
  and strings for every view below it. Scopes nest, and a view's own
  `registry` (now nullable) and `theme` win.
- `TagflowStrings` holds the words tagflow shows or tells a screen reader,
  so apps can translate them.
- `TagflowRegistry.overrideSpans` replaces inline content, such as mentions
  or math, and `TagflowRegistry.decorate` wraps every block's widget.
- Code blocks are syntax highlighted and have a header with their language
  and a Copy button. `TagflowTheme.codeTheme` colors each `TokenKind`,
  `TagflowScope.highlighter` picks the highlighter, `onCopyCode` on the
  views replaces the clipboard copy, and `TagflowCodeBlock` is public for
  registry overrides.
- Math shows as its TeX source, or typeset with `tagflow_math`.
- `TagflowSliver` renders a document lazily in a `CustomScrollView`, so
  long documents scroll smoothly.
- `TagflowView.onTask` makes task items tappable, with a screen reader tap
  action on the checkbox. The view reports the item; the app changes the
  document.
- Images scale down to the available width, keep their aspect ratio, and
  show a muted box with their alt text while they load or if they fail.
  `onImage` on the views reports taps, and `TagflowScope.imageResolver`
  loads them through an app's own cache, assets or files. An image with an
  `ImageBlock.link` opens it, and one with a size takes that size.
- Wide tables scroll sideways instead of squeezing their cells, header
  cells are bold and have the column header role, and cell text follows
  its column's alignment.
- `TagflowStreamView.markdown` shows a `MarkdownStream`, with what it has
  read before the view was built. `TagflowStreamView` fades in blocks that
  an update adds, unless the platform asks for reduced motion.
- Links, tasks, summaries, images and Copy buttons take the keyboard focus
  and show an outline. Focusing a link in a long paragraph scrolls to the
  link.
- `TagflowHighlight` puts that outline on one link or control, for a cursor
  that moves without the focus.
- Selected text is copied with a line break between blocks and a tab between
  table cells, and list markers and checkboxes come with it.
  `TagflowSelectable` gives any widget the text it copies as.
- Without a theme, a view is dark or light as the text around it is, not as
  the platform is.
- Text is bold when the platform asks for bold text.
- A block rebuilds only when it or the view's settings change, so an update
  to a long or streaming document costs only the blocks it touches.
- Headings have more space above them (`TagflowTheme.headingSpacing`),
  nested lists sit as close as their items, and superscript and subscript
  are raised and lowered in every font.
- `TagflowDisclosure` is public and can be controlled with `expanded` and
  `onExpandedChanged`, so an override can drive disclosures from outside.
- A line that holds only code, math or a widget is as tall as a line of
  text, so table cells and list items line up.
- The check mark of a task is dark when the link color is light, as on most
  dark themes.
- An example app in `example/`, built on the widgets library alone: six
  screens in three switchable looks, with math, a mention chip, a chart
  embed, a document built in Dart and a whole book in a `TagflowSliver`.

## 1.0.0-dev.0

- First release: `TagflowView`, `TagflowRegistry`, `TagflowTheme` and
  semantics for every block.
- `TagflowStreamView` renders a stream of `DocumentUpdate`s.
