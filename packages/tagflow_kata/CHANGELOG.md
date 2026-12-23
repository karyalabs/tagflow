# Changelog

## Unreleased

- `ReaderStrings` holds every label the reader gives its stops, so apps can
  translate them. Targets take their `label` instead of making it.
- Display math is a reading unit with a copy target. Return
  `describeMath(parseMath(tex))` from `ReaderStrings.formula` to have
  formulas spoken with `tagflow_math`.
- `TagflowReaderView` takes `onImage`, sends a tap on a code block's Copy
  button to `onAction` as `CopyText`, uses the registry of the
  `TagflowScope` above, and rebuilds only the blocks the cursor leaves and
  enters.
- Tapping a task item, or activating its checkbox with a screen reader,
  sends the same `ChangeDocument` as Enter (`DocumentReader.toggleTask`).
- `TagflowReaderView` outlines the target the cursor is on, not only its
  block, and hides both while something inside the document has the focus.
  Keys go there then, and chords such as Alt and Left to the app.
- A linked image is a unit with a link target. `LinkTarget` says which link
  of which block it is.
- Without `onAction`, a copy target copies to the clipboard.
- `TagflowReaderView` scrolls only as far as the active block needs, instead
  of moving it to the top, and draws the outline just outside the block.

## 1.0.0-dev.0

- First version: `DocumentReader` reads a tagflow document block by block
  on kata's `GroupedCursor`, with links, task checkboxes, disclosure toggles
  and code copy buttons as targets. Activating one returns a
  `TagflowAction` (`OpenLink`, `CopyText`, `ChangeDocument`,
  `ToggleDisclosure`).
- `TagflowReaderView` shows a reader with keyboard navigation, an outline
  on the active block and screen reader announcements.
