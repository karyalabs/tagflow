# tagflow_kata

Reads [tagflow](../tagflow) documents with a [kata](https://github.com/karyalabs/kata)
cursor, so keyboards, screen readers, agents and tests move through content
with the same typed intents.

Each readable block (a paragraph, heading, list item, code block, display
math, image with alt text, table, callout title or disclosure summary) is one kata
group. Its stops are its text, then its targets: links, a task checkbox, a
disclosure toggle or a copy button.

```dart
final reader = DocumentReader(document);

reader.cursor.apply(const MoveGroup(by: 1));   // next block
reader.cursor.apply(const MoveActive(by: 1));  // its first target
print(reader.activeTarget?.label);             // "Link, the docs"

switch (reader.activate()) {
  case OpenLink(:final url): launchUrl(url);
  case CopyText(:final text): Clipboard.setData(ClipboardData(text: text));
  case ChangeDocument(:final patch):
    reader.update(reader.document.apply(patch).value!);
  case ToggleDisclosure() || null: break;
}
```

The reader never performs side effects: activating a task returns a
`DocumentPatch` that flips it, and the host decides whether to apply it.
Content inside a closed disclosure is unreachable until it opens.

In Flutter, `TagflowReaderView` shows the reader's document and drives it
from the keyboard: up and down move between blocks, left and right between
a block's stops, Enter or Space activates. The active block and the target
in it are outlined and scrolled into view, and each move is announced. Tab
still goes to the links and buttons themselves.

```dart
TagflowReaderView(
  reader: reader,
  autofocus: true,
  onAction: handle,
)
```

Labels come from `ReaderStrings`, in English by default. Extend it to
translate them, or to have formulas spoken with `tagflow_math`:

```dart
class SpokenMath extends ReaderStrings {
  const SpokenMath();

  @override
  String formula(String tex) => describeMath(parseMath(tex));
}

final reader = DocumentReader(document, strings: const SpokenMath());
```
