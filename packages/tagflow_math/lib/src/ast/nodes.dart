/// The kind of a math atom. It decides the space between neighbours, as in
/// chapter 18 of The TeXbook.
enum MathAtom {
  /// An ordinary symbol, such as `x` or `2`.
  ord,

  /// A large operator or a named function, such as a sum or `sin`.
  op,

  /// A binary operation, such as `+`.
  bin,

  /// A relation, such as `=`.
  rel,

  /// An opening delimiter.
  open,

  /// A closing delimiter.
  close,

  /// Punctuation.
  punct,

  /// A subformula in delimiters, such as `\left( x \right)`.
  inner,
}

/// The font family a symbol comes from when no variant is set.
enum MathFace {
  /// Slanted math letters.
  italic,

  /// The upright main font.
  main,

  /// The AMS symbol font.
  ams,
}

/// An alphabet chosen by a command such as `\mathbf`.
enum MathVariant {
  /// `\mathnormal`: the default math italic.
  normal,

  /// `\mathrm` and `\text`.
  roman,

  /// `\mathbf` and `\textbf`.
  bold,

  /// `\mathit` and `\textit`.
  italic,

  /// `\boldsymbol` and `\bm`.
  boldSymbol,

  /// `\mathbb`.
  blackboard,

  /// `\mathcal`.
  calligraphic,

  /// `\mathfrak`.
  fraktur,

  /// `\mathscr`.
  script,

  /// `\mathsf`.
  sansSerif,

  /// `\mathtt`.
  monospace,
}

/// The four TeX styles, from largest to smallest.
enum MathStyle {
  /// A formula on its own line.
  display,

  /// A formula in running text.
  text,

  /// Superscripts and subscripts.
  script,

  /// Scripts of scripts.
  scriptScript,
}

/// Where an operator puts its scripts.
enum MathLimits {
  /// Above and below in display style, beside it otherwise.
  auto,

  /// Always above and below, as after `\limits`.
  always,

  /// Always beside, as after `\nolimits`.
  never,
}

/// An accent over one symbol or a short formula.
enum MathAccentKind {
  /// `\hat`
  hat,

  /// `\widehat`
  wideHat,

  /// `\tilde`
  tilde,

  /// `\widetilde`
  wideTilde,

  /// `\check`
  check,

  /// `\widecheck`
  wideCheck,

  /// `\bar`
  bar,

  /// `\vec`
  vec,

  /// `\dot`
  dot,

  /// `\ddot`
  doubleDot,

  /// `\dddot`
  tripleDot,

  /// `\breve`
  breve,

  /// `\acute`
  acute,

  /// `\grave`
  grave,

  /// `\mathring`
  ring,

  /// `\overrightarrow`
  rightArrow,

  /// `\overleftarrow`
  leftArrow,

  /// `\overleftrightarrow`
  leftRightArrow,
}

/// Something drawn over, under, around or through a formula.
enum MathDecorationKind {
  /// `\overline`
  overline,

  /// `\underline`
  underline,

  /// `\cancel`: a rising stroke.
  cancel,

  /// `\bcancel`: a falling stroke.
  backCancel,

  /// `\xcancel`: both strokes.
  crossCancel,

  /// `\sout`: a horizontal stroke.
  strikeOut,

  /// `\boxed`
  box,
}

/// A stretchy brace or bracket over or under a formula.
enum MathBraceKind {
  /// `\overbrace`
  overbrace,

  /// `\underbrace`
  underbrace,

  /// `\overbracket`
  overbracket,

  /// `\underbracket`
  underbracket;

  /// Whether it goes above the formula.
  bool get isOver => this == overbrace || this == overbracket;
}

/// A stretchy arrow that grows with its labels.
enum MathArrowKind {
  /// `\xrightarrow`
  right,

  /// `\xleftarrow`
  left,

  /// `\xleftrightarrow`
  leftRight,

  /// `\xRightarrow`
  doubleRight,

  /// `\xLeftarrow`
  doubleLeft,

  /// `\xLeftrightarrow`
  doubleLeftRight,

  /// `\xmapsto`
  mapsTo,

  /// `\xhookrightarrow`
  hookRight,

  /// `\xhookleftarrow`
  hookLeft,

  /// `\xrightharpoonup`
  rightHarpoonUp,

  /// `\xrightharpoondown`
  rightHarpoonDown,

  /// `\xleftharpoonup`
  leftHarpoonUp,

  /// `\xleftharpoondown`
  leftHarpoonDown,

  /// `\xrightleftharpoons`
  rightLeftHarpoons,

  /// `\xtwoheadrightarrow`
  twoHeadRight,

  /// `\xlongequal`
  longEqual,
}

/// Which sides of an invisible formula still take up space.
enum MathPhantomKind {
  /// `\phantom`
  both,

  /// `\hphantom`
  horizontal,

  /// `\vphantom`
  vertical,
}

/// How a table column lines up.
enum MathColumnAlignment {
  /// `l`
  left,

  /// `c`
  center,

  /// `r`
  right,
}

/// The unit of a [MathLength].
enum MathUnit {
  /// The current font size.
  em(1),

  /// The height of an `x`.
  ex(0.431),

  /// One eighteenth of an em, scaled with the style.
  mu(1 / 18),

  /// TeX points, ten to the em.
  pt(0.1);

  const MathUnit(this.ems);

  /// The unit in ems at text size.
  final double ems;
}

/// A length in TeX units.
final class MathLength {
  /// A length of [value] units.
  const MathLength(this.value, this.unit);

  /// How many units.
  final double value;

  /// The unit.
  final MathUnit unit;

  /// The length in ems at text size.
  double get ems => value * unit.ems;

  @override
  String toString() => '$value${unit.name}';
}

/// A node of a parsed formula.
///
/// The hierarchy is sealed, so a `switch` over it is checked for
/// completeness. Nodes are immutable, and [toString] gives a compact form for
/// debugging and tests.
sealed class MathNode {
  const MathNode();
}

/// A sequence of nodes, such as a `{...}` group.
final class MathRow extends MathNode {
  /// A row of [children].
  const MathRow(this.children);

  /// The nodes from left to right.
  final List<MathNode> children;

  @override
  String toString() => '{${children.join(' ')}}';
}

/// One symbol, such as `x`, `+` or `\alpha`.
final class MathSymbol extends MathNode {
  /// A symbol drawn as [glyph].
  const MathSymbol(this.glyph, this.atom, this.face, {String? name})
    : name = name ?? glyph;

  /// The character to draw.
  final String glyph;

  /// The class of the symbol.
  final MathAtom atom;

  /// The font family it comes from.
  final MathFace face;

  /// The TeX command or character it was written as.
  final String name;

  @override
  String toString() => name;
}

/// Words in a formula, such as `\text{if }`.
final class MathText extends MathNode {
  /// Shows [text] in [variant].
  const MathText(this.text, [this.variant = MathVariant.roman]);

  /// The words.
  final String text;

  /// The alphabet.
  final MathVariant variant;

  @override
  String toString() => variant == MathVariant.roman
      ? 'text($text)'
      : 'text.${variant.name}($text)';
}

/// Horizontal space, such as `\quad` or `\!`.
final class MathSpace extends MathNode {
  /// Space as wide as [width], which may be negative.
  const MathSpace(this.width, {this.displayWidth});

  /// The width.
  final MathLength width;

  /// The width in display style, when it differs from [width].
  final MathLength? displayWidth;

  @override
  String toString() => 'space($width)';
}

/// A fraction, a binomial, or anything else stacked on a line.
final class MathFraction extends MathNode {
  /// [numerator] over [denominator].
  const MathFraction(
    this.numerator,
    this.denominator, {
    this.hasBar = true,
    this.left,
    this.right,
    this.style,
    this.isContinued = false,
  });

  /// The top.
  final MathNode numerator;

  /// The bottom.
  final MathNode denominator;

  /// Whether there is a line between them.
  final bool hasBar;

  /// The delimiter on the left, such as `(` in a binomial.
  final String? left;

  /// The delimiter on the right.
  final String? right;

  /// The style to set it in, or null to follow the formula around it.
  final MathStyle? style;

  /// Whether it is a `\cfrac`, which keeps its numerator tall.
  final bool isContinued;

  @override
  String toString() {
    final name = hasBar ? 'frac' : (left == null ? 'atop' : 'binom');
    final suffix = style == null ? '' : '.${style!.name}';
    return '$name$suffix($numerator, $denominator)';
  }
}

/// A root.
final class MathRadical extends MathNode {
  /// The root of [body].
  const MathRadical(this.body, {this.index});

  /// What is under the sign.
  final MathNode body;

  /// The degree, such as 3 for a cube root.
  final MathNode? index;

  @override
  String toString() => index == null ? 'sqrt($body)' : 'sqrt[$index]($body)';
}

/// Superscripts and subscripts on a base.
final class MathScripts extends MathNode {
  /// Puts [superscript] and [subscript] on [base].
  const MathScripts(this.base, {this.superscript, this.subscript});

  /// What the scripts belong to. An empty row when there is none.
  final MathNode base;

  /// The raised part, including primes.
  final MathNode? superscript;

  /// The lowered part.
  final MathNode? subscript;

  @override
  String toString() {
    final sub = subscript == null ? '' : '_$subscript';
    final sup = superscript == null ? '' : '^$superscript';
    return '$base$sub$sup';
  }
}

/// An operator whose scripts may go above and below it.
sealed class MathOperator extends MathNode {
  const MathOperator(this.limits);

  /// Where the scripts go.
  final MathLimits limits;

  /// This operator with other [limits].
  MathOperator withLimits(MathLimits limits);
}

/// A large symbol, such as a sum or an integral.
final class MathBigOperator extends MathOperator {
  /// The operator drawn as [glyph].
  const MathBigOperator(
    this.glyph, {
    required this.name,
    required MathLimits limits,
  }) : super(limits);

  /// The character to draw.
  final String glyph;

  /// The TeX command it was written as.
  final String name;

  @override
  MathBigOperator withLimits(MathLimits limits) =>
      MathBigOperator(glyph, name: name, limits: limits);

  @override
  String toString() =>
      limits == MathLimits.auto ? name : '$name.${limits.name}';
}

/// A named function, such as `\sin`, `\lim` or `\operatorname{softmax}`.
final class MathFunction extends MathOperator {
  /// A function written as [body].
  const MathFunction(this.body, {MathLimits limits = MathLimits.never})
    : super(limits);

  /// The name.
  final MathNode body;

  @override
  MathFunction withLimits(MathLimits limits) =>
      MathFunction(body, limits: limits);

  @override
  String toString() =>
      limits == MathLimits.never ? 'fn($body)' : 'fn.${limits.name}($body)';
}

/// An accent over [body].
final class MathAccent extends MathNode {
  /// Puts [kind] over [body].
  const MathAccent(this.kind, this.body);

  /// The accent.
  final MathAccentKind kind;

  /// What it sits on.
  final MathNode body;

  @override
  String toString() => '${kind.name}($body)';
}

/// A line, stroke or frame on [body].
final class MathDecoration extends MathNode {
  /// Draws [kind] on [body].
  const MathDecoration(this.kind, this.body);

  /// What to draw.
  final MathDecorationKind kind;

  /// What it is drawn on.
  final MathNode body;

  @override
  String toString() => '${kind.name}($body)';
}

/// A stretchy brace over or under [body]. Its label is the script of the
/// [MathScripts] around it.
final class MathBrace extends MathNode {
  /// Puts [kind] on [body].
  const MathBrace(this.kind, this.body);

  /// The brace.
  final MathBraceKind kind;

  /// What it spans.
  final MathNode body;

  @override
  String toString() => '${kind.name}($body)';
}

/// Small formulas above and below a base, as in `\overset` and `\stackrel`.
final class MathStack extends MathNode {
  /// Puts [above] and [below] on [base].
  const MathStack(this.base, {required this.atom, this.above, this.below});

  /// The formula in the middle.
  final MathNode base;

  /// The class of the whole.
  final MathAtom atom;

  /// What goes on top.
  final MathNode? above;

  /// What goes underneath.
  final MathNode? below;

  @override
  String toString() {
    final parts = [
      '$base',
      if (above != null) 'above: $above',
      if (below != null) 'below: $below',
    ];
    return 'stack(${parts.join(', ')})';
  }
}

/// A stretchy arrow with labels, such as `\xrightarrow[below]{above}`.
final class MathArrow extends MathNode {
  /// An arrow with labels.
  const MathArrow(this.kind, {required this.above, this.below});

  /// The arrow.
  final MathArrowKind kind;

  /// The label over it.
  final MathNode above;

  /// The label under it.
  final MathNode? below;

  @override
  String toString() =>
      'arrow.${kind.name}($above${below == null ? '' : ', $below'})';
}

/// A formula in delimiters that grow with it: `\left( ... \right)`.
final class MathDelimited extends MathNode {
  /// Puts [body] between [left] and [right].
  const MathDelimited(this.body, {required this.left, required this.right});

  /// The formula. It may hold [MathMiddle] nodes.
  final MathNode body;

  /// The delimiter on the left, or null for none.
  final String? left;

  /// The delimiter on the right, or null for none.
  final String? right;

  @override
  String toString() => 'delimited(${left ?? '.'} $body ${right ?? '.'})';
}

/// A `\middle` delimiter, which grows with the [MathDelimited] around it.
final class MathMiddle extends MathNode {
  /// The delimiter drawn as [delimiter].
  const MathMiddle(this.delimiter);

  /// The character, or null for none.
  final String? delimiter;

  @override
  String toString() => 'middle(${delimiter ?? '.'})';
}

/// A delimiter in a fixed size, such as `\bigl(`.
final class MathSizedDelimiter extends MathNode {
  /// The [delimiter] in one of four sizes.
  const MathSizedDelimiter(
    this.delimiter, {
    required this.size,
    required this.atom,
  });

  /// The character, or null for none.
  final String? delimiter;

  /// From 1 (`\big`) to 4 (`\Bigg`).
  final int size;

  /// The class.
  final MathAtom atom;

  @override
  String toString() => 'big$size.${atom.name}(${delimiter ?? '.'})';
}

/// A column of a [MathTable].
final class MathColumn {
  /// A column.
  const MathColumn({
    this.alignment = MathColumnAlignment.center,
    this.gapBefore = 0.5,
    this.gapAfter = 0.5,
    this.linesBefore = 0,
  });

  /// How the cells line up.
  final MathColumnAlignment alignment;

  /// Space on the left, in ems.
  final double gapBefore;

  /// Space on the right, in ems.
  final double gapAfter;

  /// The number of vertical lines on the left.
  final int linesBefore;

  @override
  String toString() => '${'|' * linesBefore}${alignment.name[0]}';
}

/// A row of a [MathTable].
final class MathTableRow {
  /// A row of [cells].
  const MathTableRow(
    this.cells, {
    this.gapAfter,
    this.linesBefore = 0,
    this.tag,
  });

  /// The cells from left to right.
  final List<MathNode> cells;

  /// Extra space below, from `\\[4pt]`.
  final MathLength? gapAfter;

  /// The number of `\hline`s above.
  final int linesBefore;

  /// The equation tag, or null for none.
  final MathNode? tag;

  @override
  String toString() =>
      '${'- ' * linesBefore}${cells.join(' & ')}'
      '${tag == null ? '' : ' tag($tag)'}';
}

/// A matrix, a set of cases or aligned equations.
final class MathTable extends MathNode {
  /// A table of [rows].
  const MathTable(
    this.rows, {
    required this.columns,
    this.style = MathStyle.text,
    this.rowStretch = 1,
    this.isLoose = false,
    this.hasOuterGaps = false,
    this.linesAfter = 0,
    this.linesAtEnd = 0,
  });

  /// The rows from top to bottom.
  final List<MathTableRow> rows;

  /// The columns. Cells past the last one follow it.
  final List<MathColumn> columns;

  /// The style of the cells.
  final MathStyle style;

  /// Row height relative to a line of text.
  final double rowStretch;

  /// Whether rows have the extra space of aligned equations.
  final bool isLoose;

  /// Whether the first and last columns keep their outer gaps.
  final bool hasOuterGaps;

  /// The number of vertical lines after the last column.
  final int linesAfter;

  /// The number of `\hline`s after the last row.
  final int linesAtEnd;

  @override
  String toString() =>
      'table[${columns.join()}${'|' * linesAfter}]'
      '(${rows.join(r' \\ ')}${' -' * linesAtEnd})';
}

/// A formula in another alphabet, such as `\mathbf{x}`.
final class MathStyledLetters extends MathNode {
  /// Sets [body] in [variant].
  const MathStyledLetters(this.variant, this.body);

  /// The alphabet.
  final MathVariant variant;

  /// The formula.
  final MathNode body;

  @override
  String toString() => '${variant.name}($body)';
}

/// A formula in a fixed style, such as after `\displaystyle`.
final class MathStyled extends MathNode {
  /// Sets [body] in [style].
  const MathStyled(this.style, this.body);

  /// The style.
  final MathStyle style;

  /// The formula.
  final MathNode body;

  @override
  String toString() => '${style.name}($body)';
}

/// A formula in another size, such as after `\large`.
final class MathScaled extends MathNode {
  /// Scales [body] by [scale].
  const MathScaled(this.scale, this.body);

  /// The size relative to the formula's own.
  final double scale;

  /// The formula.
  final MathNode body;

  @override
  String toString() => 'scale$scale($body)';
}

/// A formula in a color.
final class MathColored extends MathNode {
  /// Paints [body] in [argb].
  const MathColored(this.argb, this.body);

  /// The color as `0xAARRGGBB`.
  final int argb;

  /// The formula.
  final MathNode body;

  @override
  String toString() =>
      'color(#${argb.toRadixString(16).padLeft(8, '0')}, $body)';
}

/// A formula with its class set, such as `\mathbin{x}`.
final class MathClassed extends MathNode {
  /// Treats [body] as an [atom].
  const MathClassed(this.atom, this.body);

  /// The class.
  final MathAtom atom;

  /// The formula.
  final MathNode body;

  @override
  String toString() => '${atom.name}($body)';
}

/// A struck-through relation, such as `\not=`.
final class MathNegated extends MathNode {
  /// Negates [body].
  const MathNegated(this.body);

  /// What is struck through.
  final MathNode body;

  @override
  String toString() => 'not($body)';
}

/// Invisible content that keeps its space.
final class MathPhantom extends MathNode {
  /// Hides [body].
  const MathPhantom(this.kind, this.body);

  /// Which sides still take up space.
  final MathPhantomKind kind;

  /// What is hidden.
  final MathNode body;

  @override
  String toString() => 'phantom.${kind.name}($body)';
}

/// A formula with an equation tag, from `\tag{1}`.
final class MathTagged extends MathNode {
  /// Shows [tag] after [body].
  const MathTagged(this.body, this.tag);

  /// The formula.
  final MathNode body;

  /// The tag, with its parentheses.
  final MathNode tag;

  @override
  String toString() => 'tagged($body, $tag)';
}

/// A part of the source that could not be read. Rendering shows [source].
final class MathError extends MathNode {
  /// Marks [source] as unreadable because of [message].
  const MathError(this.source, this.message);

  /// The TeX that could not be read.
  final String source;

  /// Why, for logs and tooltips.
  final String message;

  @override
  String toString() => 'error($source)';
}
