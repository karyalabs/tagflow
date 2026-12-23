# Changelog

## Unreleased

- `package:tagflow/editing.dart` is what a Markdown editor needs, in pure
  Dart. `MarkdownSelection` has the edits: `toggle` a mark, `link`, `paste`,
  headings, lists, tasks and quotes, `newLine`, `indent` and `outdent`.
  `markdownRuns` tells how each piece of the source looks. The field that uses
  them is `TagflowMarkdownField` in tagflow_flutter.
- `MarkdownFile` edits a Markdown file without rewriting it. It holds the text
  together with its document: `MarkdownFile.parse(text).text` is `text`, byte
  for byte, checking a task changes one character, and any other edit
  rewrites the smallest block that changed. Bullets, wrapping, blank lines,
  comments and reference definitions elsewhere stay, and YAML front matter is
  kept out of the document, as `frontMatter`. `update` takes the edits of
  `document.edit`, and `apply` a patch.
- `MarkdownAdapter` no longer adds empty items to a list of footnotes when a
  footnote ends with a list, nor puts the footnotes into a `<details>` that is
  never closed. `MarkdownWriter` keeps two lists apart that have only an
  empty list between them.
- `BuiltInHighlighter` no longer crashes AOT-compiled programs (release
  builds, `dart compile exe`) on long Markdown with bold text or code spans.
  The compiler gets one loop wrong, which is now written another way.
- Security: `ContentPolicy` returns only URLs that read back as themselves.
  A link to `/.//evil.com/login` was stored as `//evil.com/login`, which
  leads to another site.
- Security: `MarkdownWriter` no longer turns plain text such as
  `https://x.io<img src="...">` into a live tag.
- `ContentPolicy.allowRelativeImages`, off by default, keeps images with a
  relative URL, for apps that open a person's own files. Every adapter,
  `ContentPolicy.apply` and `HtmlWriter` honor it. Other link schemes, such as
  `tel`, are allowed with `allowedSchemes`, as before.
- `\(...\)` and `\[...\]` are math only with a sign of TeX in them, as they are
  also how Markdown writes plain brackets. `\[BREAKING CHANGE\]`,
  `\(see below\)` and `\[default: 5\]` stay text; `\(x\)`, `\(n-1\)` and
  `\[ x^2 \]` are math. The documentation of `MarkdownAdapter` has the rule.
- `$10 (10$)`, `5$-10$ a day`, `5$/10$` and `$(pwd)/$(id)` stay text.
- Types that share a name with an HTML element, as in `List<Button>`,
  `Set<Object>` and `<Form>`, stay text in Markdown. `<br>`, `<BR>` and
  `<IMG SRC="...">` are still HTML.
- `MarkdownWriter` keeps more of what it saves:
  - A bare URL right before a line break no longer takes in the backslash.
  - No-break and wide spaces at the edges of a paragraph, heading or cell
    stay.
  - A task that starts with a code block, heading or list has it on the line
    after the box, where GitHub reads both.
- `MarkdownWriter` takes linear time for a paragraph with thousands of marks,
  and `HtmlAdapter` for any unclosed element, such as `<pre>` and `<hgroup>`,
  markup inside `<svg>` and `<math>`, and endless tag names.
- A character reference right after a backtick, as in `` `&amp; ``, is decoded.
- A README keeps its badges, links and image sizes when it is opened as a
  document and saved again.
  - `ImageBlock.link` is where a tap on an image leads. `MarkdownAdapter` and
    `HtmlAdapter` read it from `[![CI](image)](url)` and
    `<a href><img></a>`, the writers and the JSON codec (as `"link"`) write
    it, `image(..., link: ...)` builds it, `document.links` lists it, and the
    content policy checks it: a rejected link goes, the image stays.
  - `MarkdownAdapter` reads the `width` and `height` of an `<img>`, which it
    ignored. `MarkdownWriter` writes an image that has a size as an `<img>`
    tag, and any other as `![alt](url)`.
  - An image in a Markdown heading becomes an `ImageBlock` next to the
    heading, as in `HtmlAdapter`, instead of its alt text in it.
    `MarkdownWriter` writes both on one line again.
- `- [ ]` with nothing after it, not even a space, is an empty task, as
  editors strip the space. `MarkdownWriter` still writes the space, which
  GitHub needs.
- `MarkdownWriter` no longer adds spaces to blank lines of code in a list
  item on every save.
- `BuiltInHighlighter` styles Markdown further: list and quote markers and
  the delimiters of emphasis are operators, bold text is a heading, link
  texts are strings, and task boxes and inline code are constants (code was a
  string, which the default theme barely sets off from text). Delimiters that
  close nothing, as in `2 * 3`, stay plain.
- `MarkdownAdapter` keeps the images in raw HTML blocks, such as an `<img>`
  on its own line or the `<p align="center"><img ...></p>` of a README. Tags
  of no HTML element stay text, so `List<int>` and `<think>` no longer
  disappear, and a `>` inside a quoted attribute no longer loses the link or
  image. The description of a Markdown image keeps its quotes and angle
  brackets, which were stored as `&quot;` and `&gt;`.
- A closing `$` with a letter, digit or `{` right after it is not math, so
  `$HOME/bin:$PATH` and `$AAPL/$TSLA` stay text. `$n$th`, `$x$s` and
  `$x$-axis` are still math.
- Blocks in the table cells of `MarkdownAdapter` and `MarkdownStream` have
  the ids that the builders, `HtmlAdapter` and the codec give them:
  `b0.0.0.0` rather than `b0.0.0`.
- `HtmlAdapter` fills the slots covered by a `colspan` or `rowspan` with empty
  cells, so later cells stay in their columns, and gives the `id` of a
  wrapper such as `<section id="install">` to the first block inside. A table
  ends after 262,144 cells, as Markdown tables do.
- An `ImageBlock` rejects a width or height that is not positive and finite.
  `HtmlAdapter` reads one as unknown, and the codec fails, as it does for any
  number too large to be finite.
- Security: character references in the attributes of raw HTML in Markdown
  are all decoded before the policy sees a URL, so `javascript&colon;...` is
  rejected, and the `url` of a `tagflow.unsupported` embed goes through the
  policy in `ContentPolicy.apply` and `HtmlAdapter`. `HtmlWriter` documents
  what a page needs to typeset math from others safely.
- Hostile or unlucky input no longer stalls or crashes the parsers. Table
  rows with blank padded cells, long runs of spaces or backticks, unclosed
  tags, many `<br>`, deeply nested HTML or embed attributes, and nested code
  fences in highlighted Markdown now take linear time and bounded stack.
- `diffBlocks` no longer makes an invalid patch when a nested block moves to
  the top level next to its old parent.
- A [migration guide](../../docs/migrating-to-1.0.md) for apps on `0.0.x` and
  `1.0.0-beta`.
- Math is part of the model. `Mark.math` marks a span whose text is TeX
  source, and `MathBlock(id, tex)` is display math (`{"type": "math",
  "tex": ...}` in JSON); build them with `math('x^2')` and
  `mathBlock('...')`. An exhaustive `switch` over `Block` or `Mark` needs a
  case for each.
  - `MarkdownAdapter` reads `$...$`, `` $`...`$ ``, `$$...$$`, `\(...\)`,
    `\[...\]` and ```` ```math ```` fences, keeping the TeX verbatim, and
    leaves prices such as `$5 and $10` as text. `math: false` turns it off.
  - `MarkdownWriter` writes math that reads back the same and escapes a
    literal `$` only where it would open math. It no longer escapes `]`,
    and table cells keep their images and display math, and bars in code.
  - `HtmlWriter` writes `<span class="math math-inline">\(...\)</span>` and
    `<div class="math math-display">\[...\]</div>`. `HtmlAdapter` reads
    those, pandoc's, KaTeX output, MathML with a TeX annotation and
    MathJax 2 scripts.
- `package:tagflow/build.dart` builds documents without hand-written ids:
  `doc([...])` with `paragraph`, `heading`, `bullets`, `numbered`, `item`,
  `task`, `quote`, `callout`, `disclosure`, `codeBlock`, `image`,
  `divider`, `table` and `embed`, and inline helpers `spans`, `bold`,
  `italic`, `underline`, `strike`, `code`, `superscript`, `subscript` and
  `link`. Ids follow the positional scheme of the codec; explicit ids win
  and assigned ids never collide. `BlockDraft.of` wraps an existing block.
- `document.outline`, `document.tasks` (with `done` and `remaining`),
  `document.links` and `document.wordCount`.
- `document.edit((e) => ...)` builds a `DocumentPatch` with `insert`,
  `insertAfter`, `insertBefore`, `append`, `prepend`, `replace`, `remove`,
  `move`, `toggleTask`, `setTask` and `setText`. Inserted drafts get fresh
  ids that never collide.
- `package:tagflow/code.dart`: syntax highlighting in pure Dart.
  `Highlighter` splits code into `CodeToken`s of a `TokenKind`, and
  `BuiltInHighlighter` reads about twenty common languages in linear time
  without throwing. `PlainHighlighter` turns highlighting off.
- `MarkdownWriter` writes a document as Markdown that `MarkdownAdapter`
  reads back to the same blocks.
- `HtmlWriter` (in `package:tagflow/html.dart`) writes a document as
  clean, escaped, semantic HTML that `HtmlAdapter` reads back to the same
  blocks: task lists with disabled checkboxes, callouts as
  `<aside class="callout callout-note">`, disclosures as `<details>`,
  tables with `<thead>` and alignment, and embeds as
  `<div data-tagflow-embed>`. It applies a `ContentPolicy` first, and can
  open links in a new tab and add `LinkRel` values.
- `PlainTextWriter` writes readable plain text for copy and share,
  notifications, search and model context, optionally with link URLs.
- `MarkdownAdapter` reads `<details>`/`<summary>` (with Markdown inside)
  as a `DisclosureBlock`, inline `<b>`, `<i>`, `<u>`, `<s>`, `<sup>`,
  `<sub>`, `<kbd>` as marks, `<br>` as a line break and inline `<a>` and
  `<img>` under the policy. Footnote references become superscript numbers
  without a dead anchor link, and the definitions an ordered list without
  back links. The content of inline `<script>` and `<style>` is dropped.
- `MarkdownWriter` writes disclosures as `<details>` and underline,
  superscript and subscript as `<u>`, `<sup>` and `<sub>`, so they round
  trip.
- `MarkdownStream` never shows Markdown that is about to turn into
  formatting. Unfinished bold, italics, strikethrough, code and code blocks
  show formatted from the first character, a link shows its text while its
  target arrives, a `<details>` summary shows as it arrives, and footnote
  references show their number right away. Whatever is still undecided (a
  lone `*`, a list or task marker, a table header, a bracket, a tag, `&am`,
  math without its closing delimiter) is held back until it is clear. A
  chunk may end inside a character or a `\r\n`.
- `MarkdownStream` no longer slows down with the length of the answer.
  Finished items of an open top-level list are parsed once, an open
  top-level code block is not parsed at all, and an update no longer visits
  the whole document. A 40 KB list went from 10 ms to about 0.1 ms per
  token. `benchmark/tagflow_benchmark.dart` measures this.
- `diffBlocks` moves as few blocks as possible and inserts neighbors with
  one op, and applying a patch no longer indexes the new document until a
  block is looked up.
- `MarkdownWriter` keeps lists in a row apart, and writes bold or italic
  bare URLs so that they read back.
- `MarkdownWriter` no longer changes content it saves, and its output is
  closer to what a person writes:
  - Nested and touching marks such as `*Some **bold**, and more*` read back,
    with `<strong>`, `<em>` or `<del>` where delimiters cannot work, as in
    `a<strong>"b"</strong>c`.
  - A character reference in a link or image URL, such as
    `javascript&colon;`, is escaped so that no reader decodes it.
  - Characters are escaped only where they would read as markup, so
    `snake_case`, `AT&T`, `~/bin` and `[x]` stay as they are. Bare URLs and
    email addresses stay bare.
  - A link after `!`, line breaks at the end of a paragraph and in headings
    and table cells, empty tasks, code languages with a backtick or a line
    break, quotes that start with `[!NOTE]`, and lists that are empty, start
    below 0 or start past nine digits are kept.
  - Lists, code, quotes and other blocks in a table cell become lines of it
    instead of disappearing.
  - A paragraph with images or display math is written as one again, so the
    ids after it stay the same.
  - `<summary>` holds HTML, as GitHub does not read Markdown there.
- Decoding JSON that nests more than 512 levels fails with a
  `DecodeException` instead of overflowing the stack.
- Fixed a crash of `MarkdownAdapter` on a `<details>` tag inside a
  `<summary>`, and of `HtmlAdapter` and `ContentPolicy.apply` on list items
  past the depth limit with `keepPlaceholders`. Placeholders for blocks that
  are too deep now count toward `maxBlocks`, and text with thousands of
  unclosed inline HTML tags parses in linear time.
- `HtmlAdapter` reads inline `font-weight`, `font-style`,
  `text-decoration` and `vertical-align` styles as marks (including the
  `font-weight: normal` wrapper of a Google Docs paste), GitHub alert and
  `callout` classes as callouts, `data-tagflow-embed` elements as embeds
  under the policy, table column alignment, `<br>` inside `<pre>`, and
  definition terms as bold paragraphs. It drops paragraphs of only
  `&nbsp;` or `<br>`, and the placeholder of an `iframe`, `video` or
  `audio` carries its policy-checked `url`.

## 1.0.0-dev.0

- Rebuilt as a pure Dart document model: a sealed `Block` hierarchy with
  flat `Span` text, one strict JSON wire format, a `ContentPolicy`, a
  Markdown adapter with streaming, and an HTML adapter in
  `package:tagflow/html.dart`. Rendering moved to `tagflow_flutter`.
- Tree patches (`DocumentPatch`, `BlockOp`) with a base revision, built on
  kiso. `MarkdownStream` publishes one patch per update.
- `diffBlocks` turns any rebuilt block list into patch ops, and
  `DocumentUpdate` is the update type every producer can publish.
- `TagflowJson.decodeBlocks(assignIds: true)` gives id-less model output
  positional ids.
- `MarkdownStream.addStream` closes the stream when its source fails.
- Removed the legacy converter pipeline, the CSS-like style parser,
  `TagflowOptions` and the separate native block model. The `0.0.x` line
  stays on the `stable` branch.

Earlier releases are listed on the `stable` and `main` branches.
