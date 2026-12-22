part of 'highlighter.dart';

/// How to scan one language. Most languages share the [_Lexical] scanner
/// and differ only in their tables; markup, CSS, Markdown and diffs have
/// scanners of their own.
sealed class _Grammar {
  const _Grammar(this.aliases);

  /// The names the language is known by, canonical name first.
  final List<String> aliases;
}

/// A string literal from [open] to [close].
final class _Quote {
  const _Quote(
    this.open, {
    String? close,
    this.escapes = true,
    this.multiline = false,
  }) : close = close ?? open;

  final String open;
  final String close;

  /// Whether a backslash escapes the next character.
  final bool escapes;

  /// Whether the string can span lines. A single-line string that is not
  /// closed ends at the line break.
  final bool multiline;
}

/// What a colon after a word or string makes of it.
enum _Keys {
  /// Nothing.
  none,

  /// A key, as in JSON objects.
  anyColon,

  /// A key when the colon is followed by a space or a line break, as in
  /// YAML, so `http://` in a value stays a value.
  spacedColon,
}

/// A language read as words, numbers, strings, comments and symbols.
final class _Lexical extends _Grammar {
  _Lexical(
    super.aliases, {
    this.lineComments = const [],
    this.blockComments = const [],
    this.quotes = const [],
    String keywords = '',
    String types = '',
    String constants = '',
    String builtins = '',
    String stringPrefixes = '',
    this.caseInsensitive = false,
    this.identifierStart = '',
    this.identifierPart = '',
    this.hashCommentsNeedSpace = false,
    this.annotations = false,
    this.variables = false,
    this.lineMeta,
    this.calls = true,
    this.capitalizedTypes = true,
    this.macros = false,
    this.lifetimes = false,
    this.keys = _Keys.none,
  }) : keywords = _words(keywords),
       types = _words(types),
       constants = _words(constants),
       builtins = _words(builtins),
       stringPrefixes = _words(stringPrefixes);

  final List<String> lineComments;

  /// Pairs of opening and closing comment delimiters.
  final List<(String, String)> blockComments;

  /// String literals, longest opening first.
  final List<_Quote> quotes;
  final Set<String> keywords;
  final Set<String> types;
  final Set<String> constants;

  /// Names of built-in functions and commands.
  final Set<String> builtins;

  /// Prefixes that can open a string, such as Python's `f` and `rb`.
  final Set<String> stringPrefixes;
  final bool caseInsensitive;

  /// Characters besides letters and `_` that can start or continue a name.
  final String identifierStart;

  /// Characters besides letters, digits and `_` that can continue a name.
  final String identifierPart;

  /// Whether a `#` comment needs a space or line start before it, as in
  /// shell scripts, where `$#` is not a comment.
  final bool hashCommentsNeedSpace;

  /// Whether `@name` is an annotation.
  final bool annotations;

  /// Whether `$name` and `${...}` are variables.
  final bool variables;

  /// A prefix that makes a whole line metadata when it starts it, such as
  /// `#` for the C preprocessor.
  final String? lineMeta;

  /// Whether a name followed by `(` is a function.
  final bool calls;

  /// Whether a capitalized name is a type, and an all-caps one a constant.
  final bool capitalizedTypes;

  /// Whether a name followed by `!` is a macro, as in Rust.
  final bool macros;

  /// Whether `'a` is a lifetime rather than an unclosed character, as in
  /// Rust.
  final bool lifetimes;
  final _Keys keys;
}

/// HTML, or XML when [html] is false.
final class _Markup extends _Grammar {
  const _Markup(super.aliases, {required this.html});

  /// Whether `script` and `style` elements hold JavaScript and CSS.
  final bool html;
}

final class _Css extends _Grammar {
  const _Css(super.aliases);
}

final class _Markdown extends _Grammar {
  const _Markdown(super.aliases);
}

final class _Diff extends _Grammar {
  const _Diff(super.aliases);
}

Set<String> _words(String words) =>
    words.split(' ').where((word) => word.isNotEmpty).toSet();

const _cComments = ['//'];
const _cBlock = [('/*', '*/')];
const _cQuotes = [_Quote('"'), _Quote("'")];

final _javascript = _Lexical(
  ['javascript', 'js', 'jsx', 'mjs', 'cjs', 'typescript', 'ts', 'tsx'],
  lineComments: _cComments,
  blockComments: _cBlock,
  quotes: const [..._cQuotes, _Quote('`', multiline: true)],
  identifierStart: r'$',
  annotations: true,
  keywords:
      'async await break case catch class const continue debugger default '
      'delete do else export extends finally for from function get if '
      'import in instanceof let new of return set static switch throw try '
      'typeof var void while with yield abstract as declare enum implements '
      'interface keyof namespace private protected public readonly type '
      'satisfies infer is module override',
  types: 'string number boolean any unknown never object bigint symbol',
  constants: 'true false null undefined NaN Infinity this super',
);

final _shell = _Lexical(
  ['bash', 'sh', 'shell', 'zsh', 'shellscript', 'console', 'terminal'],
  lineComments: const ['#'],
  hashCommentsNeedSpace: true,
  quotes: const [_Quote('"', multiline: true), _Quote("'", escapes: false)],
  identifierPart: '-',
  variables: true,
  calls: false,
  capitalizedTypes: false,
  keywords:
      'if then else elif fi for while until do done case esac in function '
      'select return break continue local export readonly declare unset '
      'shift source exit time',
  constants: 'true false',
  builtins:
      'echo printf cd ls pwd cat grep sed awk find mkdir rm cp mv chmod '
      'chown curl wget git npm npx yarn pnpm pip pip3 python python3 dart '
      'flutter fvm docker kubectl sudo brew apt apt-get make test read eval '
      'exec set trap alias touch tar ssh export node cargo go',
);

final _c = _Lexical(
  ['cpp', 'c++', 'cc', 'cxx', 'hpp', 'c', 'h', 'objc', 'objective-c'],
  lineComments: _cComments,
  blockComments: _cBlock,
  quotes: _cQuotes,
  lineMeta: '#',
  keywords:
      'break case const continue default do else enum extern for goto if '
      'inline register restrict return sizeof static struct switch typedef '
      'union volatile while alignas alignof asm catch class concept '
      'consteval constexpr constinit const_cast co_await co_return co_yield '
      'decltype delete dynamic_cast explicit export friend mutable '
      'namespace new noexcept operator private protected public '
      'reinterpret_cast requires static_assert static_cast template '
      'thread_local throw try typeid typename using virtual override final',
  types:
      'void int char short long float double bool signed unsigned auto '
      'size_t ssize_t int8_t int16_t int32_t int64_t uint8_t uint16_t '
      'uint32_t uint64_t wchar_t',
  constants: 'true false NULL nullptr this',
);

/// Every built-in language.
final _grammars = <_Grammar>[
  _Lexical(
    ['dart'],
    lineComments: _cComments,
    blockComments: _cBlock,
    quotes: const [
      _Quote("'''", multiline: true),
      _Quote('"""', multiline: true),
      ..._cQuotes,
    ],
    stringPrefixes: 'r',
    identifierStart: r'$',
    annotations: true,
    keywords:
        'abstract as assert async await base break case catch class const '
        'continue covariant default deferred do else enum export extends '
        'extension external factory final finally for get hide if '
        'implements import in interface is late library mixin new on '
        'operator part required rethrow return sealed set show static '
        'switch sync throw try typedef var when with while yield',
    types: 'int double num bool void dynamic',
    constants: 'true false null this super',
  ),
  _javascript,
  _Lexical(
    ['python', 'py', 'python3', 'py3', 'gyp'],
    lineComments: const ['#'],
    quotes: const [
      _Quote("'''", multiline: true),
      _Quote('"""', multiline: true),
      ..._cQuotes,
    ],
    stringPrefixes: 'r b f u rb br fr rf',
    annotations: true,
    keywords:
        'and as assert async await break class continue def del elif else '
        'except finally for from global if import in is lambda match case '
        'nonlocal not or pass raise return try while with yield',
    types:
        'int float str bool list dict set tuple bytes object type complex '
        'frozenset',
    constants: 'True False None self cls',
    builtins:
        'print len range open enumerate zip map filter sorted isinstance '
        'super',
  ),
  _Lexical(
    ['json', 'jsonc', 'json5', 'jsonl'],
    lineComments: _cComments,
    blockComments: _cBlock,
    quotes: const [_Quote('"')],
    calls: false,
    capitalizedTypes: false,
    keys: _Keys.anyColon,
    constants: 'true false null',
  ),
  _Lexical(
    ['yaml', 'yml'],
    lineComments: const ['#'],
    hashCommentsNeedSpace: true,
    quotes: const [_Quote('"'), _Quote("'", escapes: false)],
    identifierPart: '-./',
    calls: false,
    capitalizedTypes: false,
    keys: _Keys.spacedColon,
    constants: 'true false null yes no on off True False Null',
  ),
  _shell,
  _Lexical(
    ['swift'],
    lineComments: _cComments,
    blockComments: _cBlock,
    quotes: const [_Quote('"""', multiline: true), _Quote('"')],
    annotations: true,
    lineMeta: '#',
    keywords:
        'associatedtype class deinit enum extension fileprivate func import '
        'init inout internal let open operator private precedencegroup '
        'protocol public rethrows static struct subscript typealias var '
        'break case catch continue default defer do else fallthrough for '
        'guard if in repeat return throw switch where while as async await '
        'is throws try some any actor nonisolated mutating override final '
        'lazy weak unowned convenience required get set willSet didSet',
    constants: 'true false nil self Self super',
  ),
  _Lexical(
    ['kotlin', 'kt', 'kts'],
    lineComments: _cComments,
    blockComments: _cBlock,
    quotes: const [_Quote('"""', multiline: true), ..._cQuotes],
    annotations: true,
    keywords:
        'as break class continue do else for fun if in interface is object '
        'package return throw try typealias typeof val var when while by '
        'catch constructor finally get import init set where actual '
        'abstract annotation companion const crossinline data enum expect '
        'external final infix inline inner internal lateinit noinline open '
        'operator out override private protected public reified sealed '
        'suspend tailrec vararg',
    constants: 'true false null this super it',
  ),
  _Lexical(
    ['java'],
    lineComments: _cComments,
    blockComments: _cBlock,
    quotes: const [_Quote('"""', multiline: true), ..._cQuotes],
    annotations: true,
    keywords:
        'abstract assert break case catch class const continue default do '
        'else enum extends final finally for goto if implements import '
        'instanceof interface native new package private protected public '
        'return static strictfp switch synchronized throw throws transient '
        'try volatile while var record sealed permits yield',
    types: 'int long short byte char boolean float double void',
    constants: 'true false null this super',
  ),
  _c,
  _Lexical(
    ['csharp', 'c#', 'cs'],
    lineComments: _cComments,
    blockComments: _cBlock,
    quotes: _cQuotes,
    lineMeta: '#',
    keywords:
        'abstract as break case catch checked class const continue default '
        'delegate do else enum event explicit extern finally fixed for '
        'foreach goto if implicit in interface internal is lock namespace '
        'new operator out override params private protected public readonly '
        'ref return sealed sizeof stackalloc static struct switch throw try '
        'typeof unchecked unsafe using virtual volatile while async await '
        'var get set init record yield where nameof',
    types:
        'bool byte char decimal double float int long object sbyte short '
        'string uint ulong ushort void dynamic',
    constants: 'true false null this base',
  ),
  _Lexical(
    ['go', 'golang'],
    lineComments: _cComments,
    blockComments: _cBlock,
    quotes: const [..._cQuotes, _Quote('`', escapes: false, multiline: true)],
    capitalizedTypes: false,
    keywords:
        'break case chan const continue default defer else fallthrough for '
        'func go goto if import interface map package range return select '
        'struct switch type var',
    types:
        'bool byte complex64 complex128 error float32 float64 int int8 '
        'int16 int32 int64 rune string uint uint8 uint16 uint32 uint64 '
        'uintptr any',
    constants: 'true false nil iota',
    builtins:
        'append cap close copy delete len make new panic print println '
        'recover',
  ),
  _Lexical(
    ['rust', 'rs'],
    lineComments: _cComments,
    blockComments: _cBlock,
    quotes: const [_Quote('"', multiline: true), _Quote("'")],
    stringPrefixes: 'b r br',
    lineMeta: '#',
    macros: true,
    lifetimes: true,
    keywords:
        'as async await break const continue crate dyn else enum extern fn '
        'for if impl in let loop match mod move mut pub ref return static '
        'struct super trait type unsafe use where while',
    types:
        'i8 i16 i32 i64 i128 isize u8 u16 u32 u64 u128 usize f32 f64 bool '
        'char str',
    constants: 'true false self Self',
  ),
  _Lexical(
    ['sql', 'mysql', 'postgresql', 'postgres', 'psql', 'sqlite', 'plsql'],
    lineComments: const ['--'],
    blockComments: _cBlock,
    quotes: const [_Quote("'", escapes: false), _Quote('"')],
    caseInsensitive: true,
    capitalizedTypes: false,
    keywords:
        'select from where and or not insert into values update set delete '
        'create table drop alter add column index view join inner left '
        'right outer full cross on as group by order having limit offset '
        'union all distinct case when then else end is like ilike in '
        'between exists primary key foreign references default unique '
        'constraint if begin commit rollback transaction with returning asc '
        'desc',
    types:
        'int integer bigint smallint text varchar char boolean bool date '
        'time timestamp timestamptz numeric decimal float real double serial '
        'bigserial uuid json jsonb blob',
    constants: 'true false null',
  ),
  const _Markup(['html', 'htm', 'xhtml', 'vue', 'svelte'], html: true),
  const _Markup(['xml', 'svg', 'plist', 'xaml', 'xsl', 'rss'], html: false),
  const _Css(['css', 'scss', 'less', 'sass']),
  const _Markdown(['markdown', 'md', 'mdx']),
  const _Diff(['diff', 'patch', 'udiff']),
];

/// The grammars by every name they are known by.
final _byAlias = {
  for (final grammar in _grammars)
    for (final alias in grammar.aliases) alias: grammar,
};
