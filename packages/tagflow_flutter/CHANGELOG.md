# Changelog

## Unreleased

- Math shows as its TeX source: a `MathBlock` as centered code that
  scrolls sideways, and `Mark.math` in the inline code style. Override
  `MathBlock` in the registry to typeset it.
- Code blocks are syntax highlighted and have a header with their
  language and a Copy button (a screen reader button labelled "Copy
  code"). `TagflowView.highlighter` picks the highlighter (the built-in
  one by default, null for none), `TagflowView.onCopyCode` replaces the
  clipboard copy, and `TagflowTheme.codeTheme` (a `TagflowCodeTheme`)
  colors each `TokenKind`, with light and dark GitHub palettes.
  `TagflowCodeBlock` is public for registry overrides, and
  `TagflowBlockContext` exposes `highlighter` and `onCopyCode`.
- An example app in `example/`, built on the widgets library alone: a
  Markdown playground with the JSON wire format, a streamed answer, an HTML
  article under the content policy, and the keyboard reader.
- **Breaking:** no design system dependency. tagflow_flutter now uses only
  `package:flutter/widgets.dart`, so apps built without Material (such as
  Canvas) no longer pull it in.
  - `TagflowTheme` is a plain class, not a `ThemeExtension`, and
    `TagflowTheme.fromTheme` is gone. Use `TagflowThemeScope` to theme
    many views, or `TagflowTheme.fallback(brightness: ...)`, which a view
    uses on its own for the platform's brightness.
  - `selectable` uses a `SelectableRegion` with no toolbar; wrap the view
    in your own selection area for one.
- `TagflowView.onTask` makes task items tappable, with a screen reader
  tap action on the checkbox. The view reports the item; the app changes
  the document.
- `TagflowSliver` renders a document lazily in a `CustomScrollView`, so
  long documents scroll smoothly: only blocks near the viewport are built,
  through the same registry, keys and block spacing as `TagflowView`.
- Images fit phones: they scale down to the available width, keep their
  aspect ratio when the block gives a width and height, have rounded
  corners, and show a muted box with their alt text while they load or if
  they fail.
- `onImage` on the views reports image taps, with a screen reader tap
  action on images that have alt text.
- `imageResolver` on the views turns image URLs into `ImageProvider`s, so
  apps can load images through their own cache or from assets and files.
  `TagflowBlockContext.imageFor` and `onImage` give overrides the same.
- Wide tables scroll horizontally instead of squeezing their cells.
  Columns size to their content between 48 and 280 logical pixels, and
  header cells are bold and carry the column header semantics role.
- `TagflowStreamView` fades in blocks that an update adds, unless the
  platform asks for reduced motion, and takes `onTask`, `onImage` and
  `imageResolver` like `TagflowView`.
- `TagflowDisclosure` is public and can be controlled with `expanded` and
  `onExpandedChanged`, so an override can drive disclosures from outside.

## 1.0.0-dev.0

- First release: `TagflowView`, `TagflowRegistry`, `TagflowTheme` and
  semantics for every block.
- `TagflowStreamView` renders a stream of `DocumentUpdate`s.
