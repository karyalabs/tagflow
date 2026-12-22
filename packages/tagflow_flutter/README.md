# tagflow_flutter

Renders [`tagflow`](../tagflow) documents as native Flutter widgets.

```dart
TagflowView(
  document: document,
  onLink: (uri) => launchUrl(uri),
)
```

- **Registry.** `TagflowRegistry` decides which widget renders each block:
  app overrides, then extensions (such as a tables or charts package), then
  the built-ins, then a fallback. Builders render children through the same
  registry, so the order holds at every depth.

  ```dart
  final registry = const TagflowRegistry()
      .override<HeadingBlock>((context, block) => MyHeading(block))
      .withEmbeds({'acme.chart@1': (context, block) => MyChart(block)});
  ```

- **Theme.** `TagflowTheme` holds typed tokens and depends on no design
  system. Pass one to the view, put one above many views with
  `TagflowThemeScope`, or let the view use `TagflowTheme.fallback` for the
  platform's brightness. Map your own Material, Cupertino or custom tokens
  onto it.
- **Code.** Code blocks are syntax highlighted (with the
  `BuiltInHighlighter` from `package:tagflow/code.dart`), colored by
  `TagflowTheme.codeTheme`, and have a header with their language and a
  Copy button. Long lines scroll sideways.

  ```dart
  TagflowView(
    document: document,
    highlighter: myHighlighter, // or null to turn highlighting off
    onCopyCode: (block) => showCopiedToast(), // replaces the clipboard copy
    theme: TagflowTheme.fallback().copyWith(
      codeTheme: TagflowCodeTheme.light.merge({
        TokenKind.comment: const TextStyle(fontStyle: FontStyle.italic),
      }),
    ),
  )
  ```

  `TagflowCodeBlock` is public, so a registry override can reuse it.
- **Semantics.** Headings carry their level, list items their position,
  task items their checked state, images their alt text, links link
  semantics and disclosures their expanded state.
- **State.** Each block is keyed by its id, so a document update rebuilds only
  what changed and keeps state such as an open disclosure.
