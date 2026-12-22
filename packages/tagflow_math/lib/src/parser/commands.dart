import 'package:tagflow_math/src/ast/nodes.dart';

/// Commands that mean exactly the same as another command or character.
const aliases = <String, String>{
  r'\lnot': r'\neg',
  r'\ne': r'\neq',
  '\u2260': r'\neq',
  '\u2209': r'\notin',
  r'\dag': r'\dagger',
  r'\ddag': r'\ddagger',
  r'\N': 'ℕ',
  r'\Z': 'ℤ',
  r'\Q': 'ℚ',
  r'\R': 'ℝ',
  r'\C': 'ℂ',
  r'\Reals': 'ℝ',
  r'\Complex': 'ℂ',
  r'\exist': r'\exists',
  r'\infin': r'\infty',
  r'\sub': r'\subset',
  r'\sube': r'\subseteq',
  r'\supe': r'\supseteq',
  r'\isin': r'\in',
  r'\empty': r'\emptyset',
  r'\larr': r'\leftarrow',
  r'\rarr': r'\rightarrow',
  r'\harr': r'\leftrightarrow',
  r'\lArr': r'\Leftarrow',
  r'\rArr': r'\Rightarrow',
  r'\hArr': r'\Leftrightarrow',
  r'\bold': r'\mathbf',
  r'\bm': r'\boldsymbol',
  r'\pmb': r'\boldsymbol',
  r'\Bbb': r'\mathbb',
  r'\mathds': r'\mathbb',
  r'\frak': r'\mathfrak',
  r'\widebar': r'\overline',
  r'\mathstrut': r'\relax',
  r'\allowbreak': r'\relax',
  r'\nobreak': r'\relax',
  r'\hfill': r'\relax',
  r'\centering': r'\relax',
  r'\nonumber': r'\relax',
  r'\notag': r'\relax',
  r'\noindent': r'\relax',
  r'\displaylimits': r'\relax',
};

/// Commands for an alphabet that take an argument.
const variants = <String, MathVariant>{
  r'\mathnormal': MathVariant.normal,
  r'\mathrm': MathVariant.roman,
  r'\mathup': MathVariant.roman,
  r'\mathbf': MathVariant.bold,
  r'\mathit': MathVariant.italic,
  r'\boldsymbol': MathVariant.boldSymbol,
  r'\mathbb': MathVariant.blackboard,
  r'\mathcal': MathVariant.calligraphic,
  r'\mathfrak': MathVariant.fraktur,
  r'\mathscr': MathVariant.script,
  r'\mathsf': MathVariant.sansSerif,
  r'\mathtt': MathVariant.monospace,
};

/// Commands for an alphabet that apply to the rest of the group.
const variantSwitches = <String, MathVariant>{
  r'\rm': MathVariant.roman,
  r'\bf': MathVariant.bold,
  r'\it': MathVariant.italic,
  r'\cal': MathVariant.calligraphic,
  r'\sf': MathVariant.sansSerif,
  r'\tt': MathVariant.monospace,
};

/// Commands that set words.
const textVariants = <String, MathVariant>{
  r'\text': MathVariant.roman,
  r'\textrm': MathVariant.roman,
  r'\textnormal': MathVariant.roman,
  r'\textup': MathVariant.roman,
  r'\mbox': MathVariant.roman,
  r'\hbox': MathVariant.roman,
  r'\textbf': MathVariant.bold,
  r'\textmd': MathVariant.roman,
  r'\textit': MathVariant.italic,
  r'\textsl': MathVariant.italic,
  r'\emph': MathVariant.italic,
  r'\textsf': MathVariant.sansSerif,
  r'\texttt': MathVariant.monospace,
};

/// Commands that put an accent on the next letter in words.
const textAccents = <String, MathAccentKind>{
  r"\'": MathAccentKind.acute,
  r'\`': MathAccentKind.grave,
  r'\^': MathAccentKind.hat,
  r'\~': MathAccentKind.tilde,
  r'\"': MathAccentKind.doubleDot,
  r'\=': MathAccentKind.bar,
  r'\.': MathAccentKind.dot,
  r'\u': MathAccentKind.breve,
  r'\v': MathAccentKind.check,
  r'\r': MathAccentKind.ring,
};

/// Commands for a character in words.
const textSymbols = <String, String>{
  r'\ ': '\u00a0',
  r'\%': '%',
  r'\_': '_',
  r'\$': r'$',
  r'\&': '&',
  r'\#': '#',
  r'\{': '{',
  r'\}': '}',
  r'\ldots': '…',
  r'\dots': '…',
  r'\textellipsis': '…',
  r'\textbackslash': r'\',
  r'\textasciitilde': '~',
  r'\textasciicircum': '^',
  r'\textunderscore': '_',
  r'\textdollar': r'$',
  r'\textless': '<',
  r'\textgreater': '>',
  r'\textbar': '|',
  r'\textendash': '–',
  r'\textemdash': '—',
  r'\textquoteleft': '‘',
  r'\textquoteright': '’',
  r'\textdegree': '°',
  r'\degree': '°',
  r'\S': '§',
  r'\P': '¶',
  r'\ss': 'ß',
  r'\ae': 'æ',
  r'\oe': 'œ',
  r'\o': 'ø',
  r'\i': 'ı',
  r'\pounds': '£',
  r'\copyright': '©',
};

/// Commands for a style that apply to the rest of the group.
const styles = <String, MathStyle>{
  r'\displaystyle': MathStyle.display,
  r'\textstyle': MathStyle.text,
  r'\scriptstyle': MathStyle.script,
  r'\scriptscriptstyle': MathStyle.scriptScript,
};

/// Commands for a size that apply to the rest of the group.
const scales = <String, double>{
  r'\tiny': 0.5,
  r'\scriptsize': 0.7,
  r'\footnotesize': 0.8,
  r'\small': 0.9,
  r'\normalsize': 1,
  r'\large': 1.2,
  r'\Large': 1.44,
  r'\LARGE': 1.728,
  r'\huge': 2.074,
  r'\Huge': 2.488,
};

/// Commands for a fixed space.
const spaces = <String, MathLength>{
  r'\,': MathLength(3, MathUnit.mu),
  r'\thinspace': MathLength(3, MathUnit.mu),
  r'\:': MathLength(4, MathUnit.mu),
  r'\>': MathLength(4, MathUnit.mu),
  r'\medspace': MathLength(4, MathUnit.mu),
  r'\;': MathLength(5, MathUnit.mu),
  r'\thickspace': MathLength(5, MathUnit.mu),
  r'\!': MathLength(-3, MathUnit.mu),
  r'\negthinspace': MathLength(-3, MathUnit.mu),
  r'\negmedspace': MathLength(-4, MathUnit.mu),
  r'\negthickspace': MathLength(-5, MathUnit.mu),
  r'\enspace': MathLength(0.5, MathUnit.em),
  r'\enskip': MathLength(0.5, MathUnit.em),
  r'\quad': MathLength(1, MathUnit.em),
  r'\qquad': MathLength(2, MathUnit.em),
  r'\ ': MathLength(0.25, MathUnit.em),
  r'\space': MathLength(0.25, MathUnit.em),
  r'\nobreakspace': MathLength(0.25, MathUnit.em),
  '~': MathLength(0.25, MathUnit.em),
};

/// Commands for a space whose width follows.
const spaceCommands = <String>{
  r'\hspace',
  r'\hspace*',
  r'\kern',
  r'\mkern',
  r'\hskip',
  r'\mskip',
  r'\mspace',
};

/// Commands for an accent on their argument.
const accents = <String, MathAccentKind>{
  r'\hat': MathAccentKind.hat,
  r'\widehat': MathAccentKind.wideHat,
  r'\tilde': MathAccentKind.tilde,
  r'\widetilde': MathAccentKind.wideTilde,
  r'\check': MathAccentKind.check,
  r'\widecheck': MathAccentKind.wideCheck,
  r'\bar': MathAccentKind.bar,
  r'\vec': MathAccentKind.vec,
  r'\dot': MathAccentKind.dot,
  r'\ddot': MathAccentKind.doubleDot,
  r'\dddot': MathAccentKind.tripleDot,
  r'\breve': MathAccentKind.breve,
  r'\acute': MathAccentKind.acute,
  r'\grave': MathAccentKind.grave,
  r'\mathring': MathAccentKind.ring,
  r'\overrightarrow': MathAccentKind.rightArrow,
  r'\overleftarrow': MathAccentKind.leftArrow,
  r'\overleftrightarrow': MathAccentKind.leftRightArrow,
};

/// Commands for a line, stroke or frame on their argument.
const decorations = <String, MathDecorationKind>{
  r'\overline': MathDecorationKind.overline,
  r'\underline': MathDecorationKind.underline,
  r'\cancel': MathDecorationKind.cancel,
  r'\bcancel': MathDecorationKind.backCancel,
  r'\xcancel': MathDecorationKind.crossCancel,
  r'\sout': MathDecorationKind.strikeOut,
  r'\boxed': MathDecorationKind.box,
  r'\fbox': MathDecorationKind.box,
};

/// Commands for a stretchy brace on their argument.
const braces = <String, MathBraceKind>{
  r'\overbrace': MathBraceKind.overbrace,
  r'\underbrace': MathBraceKind.underbrace,
  r'\overbracket': MathBraceKind.overbracket,
  r'\underbracket': MathBraceKind.underbracket,
};

/// Commands for a stretchy arrow with labels.
const arrows = <String, MathArrowKind>{
  r'\xrightarrow': MathArrowKind.right,
  r'\xleftarrow': MathArrowKind.left,
  r'\xleftrightarrow': MathArrowKind.leftRight,
  r'\xRightarrow': MathArrowKind.doubleRight,
  r'\xLeftarrow': MathArrowKind.doubleLeft,
  r'\xLeftrightarrow': MathArrowKind.doubleLeftRight,
  r'\xmapsto': MathArrowKind.mapsTo,
  r'\xhookrightarrow': MathArrowKind.hookRight,
  r'\xhookleftarrow': MathArrowKind.hookLeft,
  r'\xrightharpoonup': MathArrowKind.rightHarpoonUp,
  r'\xrightharpoondown': MathArrowKind.rightHarpoonDown,
  r'\xleftharpoonup': MathArrowKind.leftHarpoonUp,
  r'\xleftharpoondown': MathArrowKind.leftHarpoonDown,
  r'\xrightleftharpoons': MathArrowKind.rightLeftHarpoons,
  r'\xtwoheadrightarrow': MathArrowKind.twoHeadRight,
  r'\xlongequal': MathArrowKind.longEqual,
};

/// Commands that hide their argument.
const phantoms = <String, MathPhantomKind>{
  r'\phantom': MathPhantomKind.both,
  r'\hphantom': MathPhantomKind.horizontal,
  r'\vphantom': MathPhantomKind.vertical,
};

/// Commands that set the class of their argument.
const classes = <String, MathAtom>{
  r'\mathord': MathAtom.ord,
  r'\mathbin': MathAtom.bin,
  r'\mathrel': MathAtom.rel,
  r'\mathopen': MathAtom.open,
  r'\mathclose': MathAtom.close,
  r'\mathpunct': MathAtom.punct,
  r'\mathinner': MathAtom.inner,
};

/// Commands with a space or word that LaTeX writes as a name. The value is
/// the name to show, and the scripts go below in display style.
const limitFunctions = <String, String>{
  r'\lim': 'lim',
  r'\limsup': 'lim sup',
  r'\liminf': 'lim inf',
  r'\max': 'max',
  r'\min': 'min',
  r'\sup': 'sup',
  r'\inf': 'inf',
  r'\det': 'det',
  r'\gcd': 'gcd',
  r'\Pr': 'Pr',
  r'\argmax': 'arg max',
  r'\argmin': 'arg min',
  r'\injlim': 'inj lim',
  r'\projlim': 'proj lim',
  r'\plim': 'plim',
};

/// Named functions with their scripts beside them.
const functions = <String>{
  'arccos', 'arcsin', 'arctan', 'arctg', 'arcctg', 'arg', 'ch', 'cos', //
  'cosec', 'cosh', 'cot', 'cotg', 'coth', 'csc', 'ctg', 'cth', 'deg', //
  'dim', 'exp', 'hom', 'ker', 'lg', 'ln', 'log', 'sec', 'sin', 'sinh', //
  'sh', 'tan', 'tanh', 'tg', 'th',
};

/// Integrals, which keep their limits beside them.
const integrals = <String>{'∫', '∬', '∭', '∮', '∯', '∰'};

/// The height steps of `\big` to `\Bigg`.
const delimiterSizes = <String, int>{
  r'\big': 1,
  r'\Big': 2,
  r'\bigg': 3,
  r'\Bigg': 4,
};

/// Delimiters by the characters and commands they are written as. The empty
/// string is the invisible delimiter.
const delimiters = <String, String>{
  '.': '',
  '(': '(',
  ')': ')',
  r'\lparen': '(',
  r'\rparen': ')',
  '[': '[',
  ']': ']',
  r'\lbrack': '[',
  r'\rbrack': ']',
  r'\{': '{',
  r'\}': '}',
  r'\lbrace': '{',
  r'\rbrace': '}',
  '|': '∣',
  r'\vert': '∣',
  r'\lvert': '∣',
  r'\rvert': '∣',
  r'\|': '∥',
  '‖': '∥',
  r'\Vert': '∥',
  r'\lVert': '∥',
  r'\rVert': '∥',
  '<': '⟨',
  '>': '⟩',
  r'\lt': '⟨',
  r'\gt': '⟩',
  '⟨': '⟨',
  '⟩': '⟩',
  r'\langle': '⟨',
  r'\rangle': '⟩',
  '⌊': '⌊',
  '⌋': '⌋',
  r'\lfloor': '⌊',
  r'\rfloor': '⌋',
  '⌈': '⌈',
  '⌉': '⌉',
  r'\lceil': '⌈',
  r'\rceil': '⌉',
  r'\lgroup': '⟮',
  r'\rgroup': '⟯',
  r'\lmoustache': '⎰',
  r'\rmoustache': '⎱',
  '/': '/',
  r'\backslash': r'\',
  r'\uparrow': '↑',
  r'\downarrow': '↓',
  r'\updownarrow': '↕',
  r'\Uparrow': '⇑',
  r'\Downarrow': '⇓',
  r'\Updownarrow': '⇕',
};

/// The delimiters of the matrix environments.
const matrices = <String, (String, String)?>{
  'matrix': null,
  'pmatrix': ('(', ')'),
  'bmatrix': ('[', ']'),
  'Bmatrix': ('{', '}'),
  'vmatrix': ('∣', '∣'),
  'Vmatrix': ('∥', '∥'),
};

/// Superscript and subscript characters and what they stand for.
const superscriptCharacters = <String, String>{
  '⁰': '0', '¹': '1', '²': '2', '³': '3', '⁴': '4', '⁵': '5', '⁶': '6', //
  '⁷': '7', '⁸': '8', '⁹': '9', '⁺': '+', '⁻': '-', '⁼': '=', '⁽': '(', //
  '⁾': ')', 'ⁿ': 'n', 'ⁱ': 'i', 'ᵀ': 'T',
};

/// See [superscriptCharacters].
const subscriptCharacters = <String, String>{
  '₀': '0', '₁': '1', '₂': '2', '₃': '3', '₄': '4', '₅': '5', '₆': '6', //
  '₇': '7', '₈': '8', '₉': '9', '₊': '+', '₋': '-', '₌': '=', '₍': '(', //
  '₎': ')', 'ᵢ': 'i', 'ⱼ': 'j', 'ₙ': 'n', 'ₖ': 'k', 'ₘ': 'm', 'ₓ': 'x',
};

/// The colors that xcolor names, and the ones people expect from CSS.
const namedColors = <String, int>{
  'black': 0xFF000000,
  'blue': 0xFF0000FF,
  'brown': 0xFFBF8040,
  'cyan': 0xFF00FFFF,
  'darkblue': 0xFF00008B,
  'darkgray': 0xFF404040,
  'darkgreen': 0xFF006400,
  'darkred': 0xFF8B0000,
  'gold': 0xFFFFD700,
  'gray': 0xFF808080,
  'green': 0xFF008000,
  'grey': 0xFF808080,
  'indigo': 0xFF4B0082,
  'lightblue': 0xFFADD8E6,
  'lightgray': 0xFFBFBFBF,
  'lightgreen': 0xFF90EE90,
  'lime': 0xFFBFFF00,
  'magenta': 0xFFFF00FF,
  'maroon': 0xFF800000,
  'navy': 0xFF000080,
  'olive': 0xFF808000,
  'orange': 0xFFFF8000,
  'pink': 0xFFFFBFBF,
  'purple': 0xFF800080,
  'red': 0xFFFF0000,
  'silver': 0xFFC0C0C0,
  'teal': 0xFF008080,
  'violet': 0xFF8000FF,
  'white': 0xFFFFFFFF,
  'yellow': 0xFFFFFF00,
};
