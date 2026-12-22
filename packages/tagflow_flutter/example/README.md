# Tagflow example

A tour of tagflow built on the Flutter widgets library alone, with no
Material or Cupertino. Most screens put what goes in beside what comes out:

- **Write.** Type Markdown and watch it render, with math and a mention
  chip. Check a task and the Markdown follows, or switch to the JSON wire
  format.
- **Stream.** A model answer with math, a table and code, streamed token by
  token through `MarkdownStream` into `TagflowStreamView`.
- **Build.** A page made with `package:tagflow/build.dart` next to its own
  source. Tasks are checked and added with `document.edit`.
- **HTML.** A CMS article read by `HtmlAdapter`, with the content policy
  dropping a script and a `javascript:` link.
- **Read.** A whole book, parsed from HTML and built lazily by
  `TagflowSliver`.
- **Keys.** A document in `TagflowReaderView`: arrow keys move, Enter
  activates, and checked tasks are written back by `MarkdownWriter`.

The switch at the top changes the look of everything at once.

```bash
flutter run -d chrome   # or macos, linux, an emulator
```

## Copy from here

| File | What it shows |
| --- | --- |
| [`lib/look.dart`](lib/look.dart) | Three themes, light and dark, from `TagflowTheme.from` and `TagflowPalette` |
| [`lib/registry.dart`](lib/registry.dart) | A mention chip, a chart embed and typeset math in one `TagflowRegistry` |
| [`lib/launch_plan.dart`](lib/launch_plan.dart) | A document written with the builders |
| [`lib/screens/stream.dart`](lib/screens/stream.dart) | Streaming an answer, with a scroll view that follows it |

## Content and fonts

`assets/alice.html` is *Alice's Adventures in Wonderland* by Lewis Carroll,
in the public domain, from the
[Standard Ebooks](https://standardebooks.org) edition (CC0 1.0), without its
illustrations. Inter, Literata and JetBrains Mono are Latin subsets under the
SIL Open Font License; each license is next to its font in `fonts/`.
