# Tagflow example

A tour of tagflow built on the Flutter widgets library alone, with no
Material or Cupertino:

- **Playground.** Type Markdown and watch it render, or show the JSON wire
  format.
- **Stream.** A model answer streamed token by token through
  `MarkdownStream` into `TagflowStreamView`.
- **HTML.** A CMS article read by `HtmlAdapter`, with the content policy
  dropping a script and a `javascript:` link.
- **Reader.** The document in `TagflowReaderView`: arrow keys move, Enter
  activates, and task toggles write back through `MarkdownWriter`.

```bash
flutter run -d chrome   # or macos, linux, an emulator
```
