# tagflow_math

LaTeX math as native Flutter widgets, for AI answers and docs. No web view,
no JavaScript and no images: a parser, TeX's layout rules and the KaTeX
fonts, painted straight to the canvas.

To typeset the math in tagflow documents, register it once above your app:

```dart
import 'package:tagflow_math/tagflow_math.dart';

TagflowScope(registry: tagflowMath, child: const MyApp())
```

Every `$x^2$` and `$$...$$` (or `\(...\)` and `\[...\]`) in a Markdown
answer now renders as math. A formula on its own is a widget:

```dart
TagflowMath(r'x = \frac{-b \pm \sqrt{b^2 - 4ac}}{2a}', display: true)
```

- **Two modes.** With `display: true` a formula has a line of its own:
  larger, with limits above and below its operators, and scrolling sideways
  when it is too wide. Without it, it is as compact as in running text.
- **In sentences.** `TagflowMath.span` sits on the baseline of the text and
  lets long formulas wrap after `=`, `+` and the like, as TeX does.

  ```dart
  Text.rich(
    TextSpan(
      style: style,
      children: [
        const TextSpan(text: 'The mean '),
        TagflowMath.span(r'\bar{x} = \frac{1}{n} \sum_i x_i', style: style),
        const TextSpan(text: ' is unbiased.'),
      ],
    ),
  )
  ```

- **Looks like the text.** Size and color come from `style`, or from the
  `DefaultTextStyle`. Text scale applies. Math stays left to right in apps
  that read from the right.
- **Accessible.** Screen readers hear "x squared plus y squared" or "sum from
  i equals 1 to n of x sub i". The words are English; pass `semanticsLabel`
  for your own.
- **Copies as TeX.** In a selection, a formula is `$x^2$` or `$$x^2$$` on
  the clipboard.
- **Never throws.** What cannot be read is shown as it was written, next to
  the parts that can. Half a formula from a streamed answer renders as far as
  it goes. Reading time grows with the length of the source, and nesting
  stops at 100 levels.

## What it supports

| | |
| --- | --- |
| Symbols | Greek, operators, relations, arrows and the AMS symbols that KaTeX has, by command or as Unicode; `\not` |
| Fractions, roots | `\frac` `\dfrac` `\tfrac` `\cfrac` `\binom` `\dbinom` `\tbinom` `\over` `\atop` `\choose` `\sqrt[n]{}` |
| Scripts | `^` `_` `'` `\substack` |
| Operators | `\sum` `\prod` `\int` … `\oiiint` with `\limits` and `\nolimits`; `\sin` `\lim` `\argmax` …; `\operatorname` and `\operatorname*`; `\bmod` `\pmod` |
| Delimiters | `\left` `\middle` `\right`, `\big` to `\Bigg`, `\bra` `\ket` `\braket` |
| Accents | `\hat` `\bar` `\vec` `\dot` `\ddot` `\tilde` …, `\widehat` `\widetilde` `\overrightarrow` |
| Lines, boxes | `\overline` `\underline` `\overbrace` `\underbrace` `\boxed` `\cancel` `\bcancel` `\xcancel` `\sout` |
| Stacks | `\overset` `\underset` `\stackrel`, `\xrightarrow[below]{above}` and its relatives |
| Fonts | `\mathbb` `\mathbf` `\mathcal` `\mathfrak` `\mathit` `\mathrm` `\mathscr` `\mathsf` `\mathtt` `\boldsymbol` |
| Words | `\text` with `$math$` inside, `\textbf` `\textit` `\texttt` … |
| Tables | `matrix` and `pmatrix` to `Vmatrix`, `smallmatrix`, `cases` `dcases` `rcases`, `array` with column specs and `\hline`, `aligned` `align` `alignat` `split` `gather` `gathered` `multline` `eqnarray` |
| Color | `\color` `\textcolor`, with names or `#rrggbb` |
| Spacing | `\,` `\:` `\;` `\!` `\quad` `\qquad` `\hspace` `\kern` `\phantom` `\smash` |
| Styles | `\displaystyle` to `\scriptscriptstyle`, `\tiny` to `\Huge`, `\tag` |

Not supported: macros (`\newcommand`, `\def`), chemistry (`\ce`), units
(`\SI`), `\colorbox`, `\genfrac`, `\sideset`, `\rule`, `\intertext`,
commutative diagrams, automatic equation numbers, and links (`\href` shows
its text). A formula is selected as a whole.

It differs from LaTeX in ways that suit text from a model:

- `%` right after a digit is a percent sign. Elsewhere it starts a comment.
- `\color{red}{x}` colors only `x`. `\color{red} x` colors the rest.
- `&` and `\\` outside an environment line up as in `aligned`.
- Groups and environments that are still open end with the source.
- A tag follows its formula rather than going to the edge of the page.

## Parser

`package:tagflow_math/parser.dart` has the syntax tree on its own, as a
sealed hierarchy with no Flutter imports:

```dart
final formula = parseMath(r'\frac{a}{b}');
print(describeMath(formula)); // fraction a over b
```

## Size

The fonts add 402 KB to an app before compression.

## Credits

The fonts are KaTeX's, under the SIL Open Font License 1.1
([`lib/fonts/OFL.txt`](lib/fonts/OFL.txt)). The metrics, symbol table and
stretchy shapes are generated from [KaTeX](https://katex.org) (MIT) by
`tool/generate.mjs`, and the layout follows its numbers. Both notices are in
[`LICENSE`](LICENSE), which Flutter adds to your app's licenses page.
