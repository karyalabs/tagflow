/// The content the example screens show.
library;

/// The Markdown the playground starts with.
const playgroundMarkdown = '''
# Hello, tagflow

Edit this text and the document below follows **as you type**. Everything
renders with plain Flutter widgets: no Material, no WebView.

- *Emphasis*, **strong**, ~~struck~~ and `inline code`
- [Links](https://github.com/karyalabs/tagflow) go through the content policy
- [x] Task lists
- [ ] Tables, callouts and code blocks

> [!TIP]
> Turn on **JSON** above to see the wire format, the same document any
> server can send.

| Block | Kind |
| --- | --- |
| Paragraph | text |
| Table | container |
''';

/// The question asked on the stream screen.
const streamQuestion = 'How do I render an AI answer while it streams?';

/// The answer streamed on the stream screen and read on the reader screen.
const streamAnswer = '''
## Streaming an answer

Feed the model's tokens to a `MarkdownStream` and hand its updates to a
`TagflowStreamView`. Finished blocks keep their ids, so only the **tail**
rebuilds while the answer grows.

### Steps

1. Create a `MarkdownStream`.
2. Call `add` with every chunk the model sends.
3. Call `close` when the answer is done.

```dart
final answer = MarkdownStream();
model.tokens.listen(answer.add, onDone: answer.close);

TagflowStreamView(updates: answer.updates)
```

> [!NOTE]
> A half-typed fence, list marker or table row is held back until it is
> complete, so the view never flashes the wrong kind of block.

### What you get

| Feature | Where |
| --- | --- |
| Block model and JSON | `tagflow` |
| Widgets and theme | `tagflow_flutter` |
| Keyboard reader | `tagflow_kata` |

### Checklist

- [x] Parse Markdown into typed blocks
- [x] Patch the document as tokens arrive
- [ ] Ship it in your app

Read more in the [tagflow repository](https://github.com/karyalabs/tagflow)
or the [Markdown spec](https://spec.commonmark.org/).
''';

/// A CMS article with a script and a `javascript:` link that the content
/// policy removes.
const htmlArticle = '''
<article>
  <h1>Field notes: building a reading app</h1>
  <p class="byline">By <strong>Ada Writer</strong>, <em>December 2026</em></p>
  <script>document.cookie = "stolen=" + document.cookie;</script>
  <p>Most CMS output is <b>perfectly fine</b> HTML wrapped in noise:
  inline styles, tracking pixels, and the occasional
  <a href="javascript:alert('gotcha')">clever link</a>. Tagflow keeps the
  meaning and drops the rest.</p>
  <h2 id="what-stays">What stays</h2>
  <ul>
    <li>Headings, paragraphs and <code>inline code</code></li>
    <li>Lists, including
      <ol><li>nested</li><li>ordered ones</li></ol>
    </li>
    <li>Links to <a href="https://www.w3.org/TR/html/">safe places</a></li>
  </ul>
  <blockquote><p>Content is data. Render it like data.</p></blockquote>
  <h2>What goes</h2>
  <table>
    <thead><tr><th>Input</th><th>Result</th></tr></thead>
    <tbody>
      <tr><td><code>&lt;script&gt;</code></td><td>removed with its text</td></tr>
      <tr><td><code>javascript:</code> link</td><td>text kept, link dropped</td></tr>
      <tr><td><code>style="..."</code></td><td>ignored</td></tr>
    </tbody>
  </table>
  <details><summary>Show the code</summary>
    <pre><code class="language-dart">const HtmlAdapter().parse(html);</code></pre>
  </details>
  <hr>
  <p style="color: red">Thanks for reading.</p>
</article>
''';
