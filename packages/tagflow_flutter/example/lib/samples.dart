/// The content the example screens show.
library;

/// The Markdown the Write screen starts with.
const playgroundMarkdown = r'''
# Markdown in, widgets out

Edit this text and the page follows **as you type**. It is all plain Flutter widgets, so it takes your fonts, your colors and your own components, such as this mention of [@ada](user:ada).

Math is typeset natively, inline like $e^{i\pi} + 1 = 0$ or on a line of its own:

$$
\int_{-\infty}^{\infty} e^{-x^2}\,dx = \sqrt{\pi}
$$

- [x] Lists, tables, callouts and code
- [x] Selectable, themed and accessible
- [ ] Check this task and the Markdown follows

```dart
final document = const MarkdownAdapter().parse(text);

TagflowView(document: document, onLink: launchUrl)
```

> [!TIP]
> Switch to **JSON** to see the same document as data, which any server can send.

| Format | In | Out |
| --- | :---: | :---: |
| Markdown | yes | yes |
| HTML | yes | yes |
| JSON | yes | yes |
''';

/// The question asked on the Stream screen.
const streamQuestion = 'What angle throws a ball the farthest?';

/// The answer streamed on the Stream screen.
const streamAnswer = r'''
**45 degrees**, if you ignore the air. Here is why.

A ball thrown at speed $v$ and angle $\theta$ lands at a distance of

$$
R = \frac{v^2 \sin 2\theta}{g}
$$

The sine is never more than 1, and it gets there when $2\theta = 90^\circ$, so $\theta = 45^\circ$.

### Try it at 20 m/s

| Angle | $\sin 2\theta$ | Distance |
| --: | --: | --: |
| 15° | 0.50 | 20.4 m |
| 30° | 0.87 | 35.3 m |
| **45°** | **1.00** | **40.8 m** |
| 60° | 0.87 | 35.3 m |

Or in code:

```dart
import 'dart:math';

/// How far a ball flies, in meters.
double range(double speed, double degrees) {
  final angle = degrees * pi / 180;
  return speed * speed * sin(2 * angle) / 9.81;
}
```

> [!NOTE]
> Air slows the ball most when it flies high and long, so a real throw goes farthest somewhat **below** 45°.

The [full derivation](https://en.wikipedia.org/wiki/Projectile_motion) also covers throws that start above the ground.
''';

/// A CMS article with a script and a `javascript:` link that the content
/// policy removes.
const htmlArticle = '''
<article>
  <h1>Field notes: building a reading app</h1>
  <p class="byline">
    By <strong>Ada Writer</strong>, <em>December 2026</em>
  </p>
  <script>
    document.cookie = "stolen=" + document.cookie;
  </script>
  <p>
    Most CMS output is <b>perfectly fine</b> HTML wrapped
    in noise: inline styles, tracking pixels, and the
    occasional <a href="javascript:alert('gotcha')">clever
    link</a>. Tagflow keeps the meaning and drops the rest.
  </p>
  <h2 id="what-stays">What stays</h2>
  <ul>
    <li>Headings, text and <code>inline code</code></li>
    <li>Lists, including
      <ol><li>nested</li><li>ordered ones</li></ol>
    </li>
    <li>
      Links to <a href="https://www.w3.org/">safe places</a>
    </li>
  </ul>
  <blockquote>
    Content is data. Render it like data.
  </blockquote>
  <h2>What goes</h2>
  <table>
    <thead><tr><th>Input</th><th>Result</th></tr></thead>
    <tbody>
      <tr>
        <td><code>&lt;script&gt;</code></td>
        <td>removed with its text</td>
      </tr>
      <tr>
        <td><code>javascript:</code> link</td>
        <td>text kept, link dropped</td>
      </tr>
      <tr>
        <td><code>class="..."</code></td>
        <td>ignored</td>
      </tr>
    </tbody>
  </table>
  <details>
    <summary>Show the code</summary>
    <pre><code class="language-dart">
const HtmlAdapter().parse(html);</code></pre>
  </details>
  <hr>
  <p style="color: red">Thanks for reading.</p>
</article>
''';

/// The document on the Keys screen.
const readerMarkdown = '''
# Read it from the keyboard

Press the down arrow. The cursor moves block by block, and a screen reader
hears each one.

- [x] Move with the arrow keys
- [ ] Press right, then Enter, to check this task
- [ ] Open [the repository](https://github.com/karyalabs/tagflow) the same way

```dart
final reader = DocumentReader(document);

TagflowReaderView(reader: reader, onAction: act)
```

<details>
<summary>Is it only for keyboards?</summary>

No. The cursor takes typed intents, so a gamepad, a test or an agent can
drive it too.

</details>
''';
