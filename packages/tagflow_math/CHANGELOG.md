# Changelog

## Unreleased

- First release: `TagflowMath` renders LaTeX math natively, on its own line
  or in a sentence, with the KaTeX fonts and TeX's layout rules.
- `tagflowMath` is a registry extension that typesets the math of tagflow
  documents.
- `TagflowMath.span` puts math in a `Text.rich`, on the baseline, and lets
  long formulas wrap.
- A selected formula is copied as its TeX, in dollars.
- Screen readers get a spoken form of each formula, which `semanticsLabel`
  replaces.
- `package:tagflow_math/parser.dart` exports the parser, its sealed syntax
  tree and the spoken form, without Flutter.
