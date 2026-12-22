import 'package:tagflow_math/src/ast/letters.dart';
import 'package:tagflow_math/src/ast/nodes.dart';
import 'package:tagflow_math/src/ast/symbols.g.dart';
import 'package:tagflow_math/src/parser/commands.dart';
import 'package:tagflow_math/src/parser/environments.dart';
import 'package:tagflow_math/src/parser/tokenizer.dart';

/// Parses the TeX math in [source], without its `$` signs.
///
/// This never throws. What cannot be read becomes a [MathError] with its
/// source in the place where it stood, and a group, delimiter or environment
/// that is still open when the source ends is closed there, so a formula can
/// be shown while it is being typed or streamed. Nesting past [maxMathDepth]
/// is an error too, and the time taken grows with the length of the source.
///
/// Lines split with `\\` or lined up with `&` outside an environment are set
/// as aligned equations.
MathNode parseMath(String source) => _MathParser(source).parse();

/// How deep groups, arguments and environments may nest.
const maxMathDepth = 100;

/// What ends the run of nodes being read, besides the end of the source.
enum _Until { end, brace, bracket, dollar, right, environment }

final class _MathParser {
  _MathParser(String source) : _tokens = Tokenizer(source);

  final Tokenizer _tokens;

  int _depth = 0;
  int _openDelimiters = 0;
  final List<String> _environments = [];

  /// The tag of the row being read, for `\tag`.
  MathNode? _tag;

  MathNode parse() {
    final body = _body(_Until.end);
    final tag = _tag;
    return tag == null ? body : MathTagged(body, tag);
  }

  // Rows ---------------------------------------------------------------------

  /// Reads up to [until]. Rows and columns outside an environment become
  /// aligned equations.
  MathNode _body(_Until until) {
    final first = _row(until);
    if (!_isCellEnd(_tokens.peek())) return MathRow(first);
    final rows = _rows(until, firstCell: MathRow(first));
    final hasColumns = rows.any((row) => row.cells.length > 1);
    return hasColumns ? alignedTable(rows) : gatheredTable(rows);
  }

  static bool _isCellEnd(Token token) =>
      token.text == '&' ||
      token.text == r'\\' ||
      token.text == r'\cr' ||
      token.text == r'\newline';

  bool _isRowEnd(Token token, _Until until) => switch (token.text) {
    '' || '&' || r'\\' || r'\cr' || r'\newline' => true,
    // Where no brace can be open, a closing one is an error in its place.
    '}' => until != _Until.end && until != _Until.environment,
    ']' => until == _Until.bracket,
    r'$' => until == _Until.dollar,
    r'\right' => _openDelimiters > 0,
    r'\end' => _environments.isNotEmpty,
    _ => false,
  };

  List<MathNode> _row(_Until until) {
    final depth = _depth;
    var children = <MathNode>[];
    // Commands such as `\displaystyle` wrap the rest of the row.
    final switches = <(List<MathNode>, MathNode Function(MathNode))>[];
    MathNode Function(MathNode)? fraction;

    while (true) {
      final token = _tokens.peek();
      if (_isRowEnd(token, until)) break;

      final infix = _infixFraction(token.text, children);
      if (infix != null) {
        _tokens.take();
        if (fraction != null) {
          children.add(_errorFrom(token.start, 'Two infix fractions'));
        } else {
          fraction = infix;
          children = [];
        }
        continue;
      }

      final wrap = _depth < maxMathDepth ? _switch(token) : null;
      if (wrap != null) {
        _depth++;
        switches.add((children, wrap));
        children = [];
        continue;
      }

      final node = _scripted();
      if (node != null) children.add(node);
    }

    for (final (outer, wrap) in switches.reversed) {
      children = outer..add(wrap(MathRow(children)));
    }
    _depth = depth;
    return fraction == null ? children : [fraction(MathRow(children))];
  }

  static MathNode Function(MathNode)? _infixFraction(
    String command,
    List<MathNode> numerator,
  ) {
    final top = MathRow(numerator);
    return switch (command) {
      r'\over' => (bottom) => MathFraction(top, bottom),
      r'\atop' => (bottom) => MathFraction(top, bottom, hasBar: false),
      r'\choose' => (bottom) => MathFraction(
        top,
        bottom,
        hasBar: false,
        left: '(',
        right: ')',
      ),
      _ => null,
    };
  }

  MathNode Function(MathNode)? _switch(Token token) {
    if (variantSwitches[token.text] case final variant?) {
      _tokens.take();
      return (body) => MathStyledLetters(variant, body);
    }
    if (styles[token.text] case final style?) {
      _tokens.take();
      return (body) => MathStyled(style, body);
    }
    if (scales[token.text] case final scale?) {
      _tokens.take();
      return (body) => MathScaled(scale, body);
    }
    if (token.text == r'\color') {
      _tokens.take();
      final color = _color();
      // `\color{red}{x}` colors only `x`, as in MathJax, which is what
      // people who write the braces mean (a deviation from LaTeX).
      if (color == null || _tokens.peek().text == '{') {
        _tokens.position = token.start;
        return null;
      }
      return (body) => MathColored(color, body);
    }
    return null;
  }

  // Scripts ------------------------------------------------------------------

  MathNode? _scripted() {
    final first = _tokens.peek().text;
    var base = switch (first) {
      '^' || '_' || "'" || '’' => const MathRow([]),
      _ => _atom(),
    };
    MathNode? subscript;
    MathNode? superscript;
    final primes = <MathNode>[];

    loop:
    while (true) {
      final token = _tokens.peek();
      switch (token.text) {
        case "'" || '’' when superscript == null:
          _tokens.take();
          primes.add(symbolTable[r'\prime']!.toNode(r'\prime'));
        case '^' when superscript == null:
          _tokens.take();
          superscript = _argument() ?? _missing(token);
        case '_' when subscript == null:
          _tokens.take();
          subscript = _argument() ?? _missing(token);
        case r'\limits' || r'\nolimits':
          _tokens.take();
          if (base is MathOperator) {
            base = base.withLimits(
              token.text == r'\limits' ? MathLimits.always : MathLimits.never,
            );
          }
        case final character
            when superscript == null &&
                superscriptCharacters.containsKey(character):
          superscript = _characterRun(superscriptCharacters);
        case final character
            when subscript == null &&
                subscriptCharacters.containsKey(character):
          subscript = _characterRun(subscriptCharacters);
        default:
          break loop;
      }
    }

    if (primes.isNotEmpty) {
      if (superscript != null) primes.add(superscript);
      superscript = primes.length == 1 ? primes.single : MathRow(primes);
    }
    if (superscript == null && subscript == null) return base;
    return MathScripts(
      base ?? const MathRow([]),
      superscript: superscript,
      subscript: subscript,
    );
  }

  MathNode _characterRun(Map<String, String> characters) {
    final nodes = <MathNode>[];
    for (
      var character = characters[_tokens.peek().text];
      character != null;
      character = characters[_tokens.peek().text]
    ) {
      _tokens.take();
      nodes.add(symbolTable[character]!.toNode(character));
    }
    return nodes.length == 1 ? nodes.single : MathRow(nodes);
  }

  // Arguments ----------------------------------------------------------------

  /// Reads one argument, or returns null when there is none. A group of one
  /// node is that node.
  MathNode? _argument() {
    final token = _tokens.peek();
    if (token.text == '^' || token.text == '_') return null;
    if (token.text == '}' || _isRowEnd(token, _Until.end)) return null;
    final node = _atom();
    if (node is MathRow && node.children.length == 1) {
      return node.children.single;
    }
    return node ?? const MathRow([]);
  }

  MathNode? _optionalArgument() {
    if (!_tokens.takeIf('[')) return null;
    final body = _body(_Until.bracket);
    _tokens.takeIf(']');
    return body is MathRow && body.children.length == 1
        ? body.children.single
        : body;
  }

  /// Reads an argument of [command] and builds a node from it.
  MathNode _unary(Token command, MathNode Function(MathNode) build) {
    final body = _argument();
    return body == null ? _missing(command) : build(body);
  }

  /// Reads two arguments of [command] and builds a node from them.
  MathNode _binary(Token command, MathNode Function(MathNode, MathNode) build) {
    final first = _argument();
    final second = first == null ? null : _argument();
    return first == null || second == null
        ? _missing(command)
        : build(first, second);
  }

  MathError _missing(Token command) =>
      _errorFrom(command.start, 'Missing argument for ${command.text}');

  /// An error over the source from [start] to here.
  MathError _errorFrom(int start, String message) =>
      MathError(_tokens.source.substring(start, _tokens.position), message);

  // Atoms --------------------------------------------------------------------

  /// Reads one symbol, group or command with its arguments. Null when the
  /// command draws nothing.
  MathNode? _atom() {
    final token = _tokens.peek();
    if (_depth >= maxMathDepth) return _tooDeep();
    _depth++;
    final node = _atomFrom(token);
    _depth--;
    return node;
  }

  MathNode _tooDeep() {
    final start = _tokens.take();
    if (start.text == '{') {
      for (var open = 1; open > 0;) {
        final token = _tokens.take();
        if (token.isEnd) break;
        if (token.text == '{') open++;
        if (token.text == '}') open--;
      }
    }
    return _errorFrom(start.start, 'Nested too deeply');
  }

  MathNode? _atomFrom(Token token) {
    if (token.text == '{') return _group();
    _tokens.take();
    return token.isCommand
        ? _command(token, aliases[token.text] ?? token.text)
        : _character(token);
  }

  MathNode _group() {
    _tokens.take();
    // A brace group hides the delimiters and environments around it only
    // when it is closed, so a missing brace does not swallow `\right`.
    final body = _body(_Until.brace);
    _tokens.takeIf('}');
    return body is MathRow ? body : MathRow([body]);
  }

  MathNode? _character(Token token) {
    final text = aliases[token.text] ?? token.text;
    if (text.startsWith(r'\')) return _command(token, text);
    if (_symbol(text) case final symbol?) return symbol;
    if (spaces[text] case final width?) return MathSpace(width);
    return switch (text) {
      '…' => _dots(token),
      '}' => _errorFrom(token.start, 'Nothing to close here'),
      _ => _styledLetter(text) ?? MathText(text),
    };
  }

  MathNode? _symbol(String name) {
    final entry = symbolTable[name];
    if (entry == null) return null;
    if (entry.atom != MathAtom.op) return entry.toNode(name);
    return MathBigOperator(
      entry.glyph,
      name: name,
      limits: integrals.contains(entry.glyph)
          ? MathLimits.never
          : MathLimits.auto,
    );
  }

  /// Reads a character of the Unicode block of styled letters and digits.
  static MathNode? _styledLetter(String character) {
    final code = character.runes.first;
    MathNode styled(MathVariant variant, int letter) {
      final name = String.fromCharCode(letter);
      return MathStyledLetters(variant, symbolTable[name]!.toNode(name));
    }

    if (code >= 0x1D400 && code < 0x1D6A4) {
      // Each alphabet has 26 capitals, then 26 small letters.
      final offset = code - 0x1D400;
      final isCapital = (offset ~/ 26).isEven;
      return styled(switch (offset ~/ 52) {
        0 => MathVariant.bold,
        1 => MathVariant.normal,
        2 => MathVariant.boldSymbol,
        3 || 4 => MathVariant.script,
        5 || 7 => MathVariant.fraktur,
        6 => MathVariant.blackboard,
        12 => MathVariant.monospace,
        _ => MathVariant.sansSerif,
      }, (isCapital ? 0x41 : 0x61) + offset % 26);
    }
    if (code >= 0x1D7CE && code <= 0x1D7FF) {
      final offset = code - 0x1D7CE;
      return styled(switch (offset ~/ 10) {
        0 => MathVariant.bold,
        1 => MathVariant.blackboard,
        2 || 3 => MathVariant.sansSerif,
        _ => MathVariant.monospace,
      }, 0x30 + offset % 10);
    }
    return null;
  }

  // Commands -----------------------------------------------------------------

  MathNode? _command(Token token, String name) {
    if (!name.startsWith(r'\')) return _symbol(name);
    if (variants[name] case final variant?) {
      return _unary(token, (body) => MathStyledLetters(variant, body));
    }
    if (textVariants[name] case final variant?) return _words(token, variant);
    if (accents[name] case final kind?) {
      return _unary(token, (body) => MathAccent(kind, body));
    }
    if (decorations[name] case final kind?) {
      return _unary(token, (body) => MathDecoration(kind, body));
    }
    if (braces[name] case final kind?) {
      return _unary(token, (body) => MathBrace(kind, body));
    }
    if (phantoms[name] case final kind?) {
      return _unary(token, (body) => MathPhantom(kind, body));
    }
    if (classes[name] case final atom?) {
      return _unary(token, (body) => MathClassed(atom, body));
    }
    if (arrows[name] case final kind?) {
      final below = _optionalArgument();
      return _unary(
        token,
        (above) => MathArrow(kind, above: above, below: below),
      );
    }
    if (spaces[name] case final width?) return MathSpace(width);
    if (spaceCommands.contains(name)) return _space(token);
    if (limitFunctions[name] case final words?) {
      return MathFunction(_functionName(words), limits: MathLimits.auto);
    }
    if (functions.contains(name.substring(1))) {
      return MathFunction(MathText(name.substring(1)));
    }
    if (_sizedDelimiter(token, name) case final node?) return node;

    return switch (name) {
      r'\frac' => _binary(token, MathFraction.new),
      r'\dfrac' => _fraction(token, MathStyle.display),
      r'\tfrac' => _fraction(token, MathStyle.text),
      r'\cfrac' => _fraction(token, MathStyle.display, isContinued: true),
      r'\binom' => _binomial(token, null),
      r'\dbinom' => _binomial(token, MathStyle.display),
      r'\tbinom' => _binomial(token, MathStyle.text),
      r'\sqrt' => _root(token),
      r'\left' => _delimited(token),
      r'\middle' when _openDelimiters > 0 => switch (_delimiter()) {
        final glyph? => MathMiddle(glyph.orNull),
        null => _missing(token),
      },
      r'\overset' => _binary(
        token,
        (above, base) => MathStack(base, atom: _atomOf(base), above: above),
      ),
      r'\underset' => _binary(
        token,
        (below, base) => MathStack(base, atom: _atomOf(base), below: below),
      ),
      r'\stackrel' => _binary(
        token,
        (above, base) => MathStack(base, atom: MathAtom.rel, above: above),
      ),
      r'\substack' => _substack(token),
      r'\operatorname' => _operatorName(token, MathLimits.never),
      r'\operatorname*' => _operatorName(token, MathLimits.auto),
      r'\mathop' => _unary(token, _toOperator),
      r'\not' => _unary(token, MathNegated.new),
      r'\neq' => MathNegated(_symbol('=')!),
      r'\notin' => MathNegated(_symbol(r'\in')!),
      r'\iff' => _spacedArrow(r'\Longleftrightarrow'),
      r'\implies' => _spacedArrow(r'\Longrightarrow'),
      r'\impliedby' => _spacedArrow(r'\Longleftarrow'),
      r'\dots' || r'\dotso' || r'\dotsc' => _dots(token),
      r'\cdots' || r'\dotsb' || r'\dotsm' || r'\dotsi' => _symbol(r'\cdots'),
      r'\vdots' => _symbol(r'\varvdots'),
      r'\colon' => MathClassed(MathAtom.punct, _symbol(':')!),
      r'\coloneqq' => _joined([':', '=']),
      r'\eqqcolon' => _joined(['=', ':']),
      r'\bmod' => const MathClassed(MathAtom.bin, MathText('mod')),
      r'\mod' => MathRow([
        const MathSpace(
          MathLength(12, MathUnit.mu),
          displayWidth: MathLength(18, MathUnit.mu),
        ),
        const MathText('mod'),
        const MathSpace(MathLength(6, MathUnit.mu)),
        _argument() ?? const MathRow([]),
      ]),
      r'\pmod' => _unary(
        token,
        (body) => MathRow([
          const MathSpace(
            MathLength(8, MathUnit.mu),
            displayWidth: MathLength(18, MathUnit.mu),
          ),
          _symbol(r'\lparen')!,
          const MathText('mod'),
          const MathSpace(MathLength(6, MathUnit.mu)),
          body,
          _symbol(r'\rparen')!,
        ]),
      ),
      r'\bra' => _unary(token, (body) => _fenced('⟨', body, '∣')),
      r'\ket' => _unary(token, (body) => _fenced('∣', body, '⟩')),
      r'\braket' => _unary(token, (body) => _fenced('⟨', body, '⟩')),
      r'\textcolor' => _textColor(token),
      r'\color' => _textColor(token),
      r'\tag' => _readTag(token),
      r'\begin' => _environment(token),
      r'\mathstrut' => MathPhantom(MathPhantomKind.vertical, _symbol('(')!),
      r'\smash' => _argument(),
      r'\href' => _link(token),
      r'\label' => _ignored(token),
      r'\relax' || r'\limits' || r'\nolimits' || r'\hline' => null,
      r'\displaystyle' ||
      r'\textstyle' ||
      r'\scriptstyle' ||
      r'\scriptscriptstyle' => null,
      r'\\' => null,
      _ => _symbol(name) ?? _errorFrom(token.start, 'Unknown command'),
    };
  }

  MathNode _fraction(
    Token token,
    MathStyle style, {
    bool isContinued = false,
  }) => _binary(
    token,
    (top, bottom) =>
        MathFraction(top, bottom, style: style, isContinued: isContinued),
  );

  MathNode _binomial(Token token, MathStyle? style) => _binary(
    token,
    (top, bottom) => MathFraction(
      top,
      bottom,
      hasBar: false,
      left: '(',
      right: ')',
      style: style,
    ),
  );

  MathNode _root(Token token) {
    final index = _optionalArgument();
    return _unary(token, (body) => MathRadical(body, index: index));
  }

  static MathNode _fenced(String left, MathNode body, String right) =>
      MathDelimited(body, left: left, right: right);

  MathNode _joined(List<String> names) => MathClassed(
    MathAtom.rel,
    MathRow([for (final name in names) _symbol(name)!]),
  );

  MathNode _spacedArrow(String name) => MathClassed(
    MathAtom.rel,
    MathRow([
      const MathSpace(MathLength(5, MathUnit.mu)),
      _symbol(name)!,
      const MathSpace(MathLength(5, MathUnit.mu)),
    ]),
  );

  /// Dots on the axis between operators and relations, on the line otherwise.
  MathNode _dots(Token token) {
    final next = _tokens.peek().text;
    final atom = symbolTable[aliases[next] ?? next]?.atom;
    final isCentered =
        token.text != r'\dotsc' &&
        token.text != r'\dotso' &&
        (atom == MathAtom.bin || atom == MathAtom.rel || atom == MathAtom.op);
    return _symbol(isCentered ? r'\cdots' : r'\ldots')!;
  }

  static MathAtom _atomOf(MathNode node) => switch (node) {
    MathSymbol(atom: MathAtom.bin) => MathAtom.bin,
    MathSymbol(atom: MathAtom.rel) || MathNegated() => MathAtom.rel,
    MathOperator() => MathAtom.op,
    MathArrow() => MathAtom.rel,
    MathRow(children: [final only]) => _atomOf(only),
    _ => MathAtom.ord,
  };

  MathNode _space(Token token) {
    final match = _tokens.takeMatch(_length);
    if (match == null) return _missing(token);
    return MathSpace(_lengthFrom(match));
  }

  static final _length = RegExp(
    r'\{?\s*([+-]?(?:\d+\.?\d*|\.\d+))\s*'
    r'(em|ex|mu|pt|px|cm|mm|in|bp|pc)\s*\}?',
  );

  static MathLength _lengthFrom(Match match) {
    final value = (double.tryParse(match[1]!) ?? 0).clamp(-1000.0, 1000.0);
    // A point is a tenth of an em here, as at TeX's default size.
    return switch (match[2]) {
      'em' => MathLength(value, MathUnit.em),
      'ex' => MathLength(value, MathUnit.ex),
      'mu' => MathLength(value, MathUnit.mu),
      'cm' => MathLength(value * 28.45, MathUnit.pt),
      'mm' => MathLength(value * 2.845, MathUnit.pt),
      'in' => MathLength(value * 72.27, MathUnit.pt),
      'pc' => MathLength(value * 12, MathUnit.pt),
      _ => MathLength(value, MathUnit.pt),
    };
  }

  // Delimiters ---------------------------------------------------------------

  /// Reads a delimiter, empty for `.`, or returns null when there is none.
  String? _delimiter() {
    final glyph = delimiters[_tokens.peek().text];
    if (glyph != null) _tokens.take();
    return glyph;
  }

  MathNode _delimited(Token token) {
    final left = _delimiter();
    if (left == null) return _missing(token);
    _openDelimiters++;
    final body = _body(_Until.right);
    _openDelimiters--;
    String? right;
    if (_tokens.peek().text == r'\right') {
      _tokens.take();
      right = _delimiter();
    }
    return MathDelimited(body, left: left.orNull, right: right?.orNull);
  }

  MathNode? _sizedDelimiter(Token token, String name) {
    var size = delimiterSizes[name];
    var atom = MathAtom.ord;
    if (size == null) {
      size = delimiterSizes[name.substring(0, name.length - 1)];
      atom = switch (name[name.length - 1]) {
        'l' => MathAtom.open,
        'r' => MathAtom.close,
        'm' => MathAtom.rel,
        _ => MathAtom.ord,
      };
      if (size == null || atom == MathAtom.ord) return null;
    }
    final glyph = _delimiter();
    if (glyph == null) return _missing(token);
    return MathSizedDelimiter(glyph.orNull, size: size, atom: atom);
  }

  // Operators ----------------------------------------------------------------

  static MathNode _functionName(String words) {
    final [first, ...rest] = words.split(' ');
    if (rest.isEmpty) return MathText(first);
    return MathRow([
      MathText(first),
      const MathSpace(MathLength(3, MathUnit.mu)),
      MathText(rest.join(' ')),
    ]);
  }

  MathNode _operatorName(Token token, MathLimits limits) {
    final words = _tokens.takeMatch(_plainName);
    if (words != null) {
      return MathFunction(MathText(words[1]!.trim()), limits: limits);
    }
    return _unary(
      token,
      (body) => MathFunction(
        MathStyledLetters(MathVariant.roman, body),
        limits: limits,
      ),
    );
  }

  static final _plainName = RegExp(r'\{([A-Za-z0-9 -]+)\}');

  static MathNode _toOperator(MathNode body) => switch (body) {
    MathOperator() => body,
    MathSymbol(:final glyph, :final name)
        when symbolTable[name]?.atom == MathAtom.op =>
      MathBigOperator(glyph, name: name, limits: MathLimits.auto),
    _ => MathFunction(body, limits: MathLimits.auto),
  };

  // Words --------------------------------------------------------------------

  MathNode _words(Token token, MathVariant variant) {
    if (_tokens.peek().text != '{') {
      final body = _argument();
      return body == null ? _missing(token) : MathStyledLetters(variant, body);
    }
    _tokens.take();
    return _wordGroup(variant);
  }

  /// Reads words up to the closing brace, which is taken.
  MathNode _wordGroup(MathVariant variant) {
    final nodes = <MathNode>[];
    final words = StringBuffer();
    void flush() {
      if (words.isEmpty) return;
      nodes.add(MathText('$words', variant));
      words.clear();
    }

    _depth++;
    loop:
    while (true) {
      final token = _tokens.takeRaw();
      final text = token.text;
      switch (text) {
        case '' || '}':
          break loop;
        case '{' when _depth < maxMathDepth:
          flush();
          nodes.add(_wordGroup(variant));
        case r'$' when _depth < maxMathDepth:
          flush();
          nodes.add(_body(_Until.dollar));
          _tokens.takeIf(r'$');
        case '~':
          words.write('\u00a0');
        case '`':
          words.write('‘');
        case "'":
          words.write('’');
        case ' ' || '\n' || '\t' || '\r':
          // TeX reads a run of white space as one space.
          _tokens.takeMatch(_whitespace, skipSpace: false);
          words.write(' ');
        case _ when textSymbols.containsKey(text):
          words.write(textSymbols[text]);
        case _ when textAccents.containsKey(text):
          final accent = textAccents[text]!;
          final isGroup = _tokens.takeIf('{');
          if (_tokens.peek().text case '' || '}') {
            if (isGroup) _tokens.takeIf('}');
            continue;
          }
          final base = _tokens.takeRaw().text;
          if (isGroup) _tokens.takeIf('}');
          words.write(accentedLetter(base, accent) ?? base);
        case _ when token.isCommand:
          flush();
          if (textVariants[text] case final inner?
              when _depth < maxMathDepth && _tokens.peek().text == '{') {
            _tokens.take();
            nodes.add(_wordGroup(inner));
          } else if (spaces[text] case final width?) {
            nodes.add(MathSpace(width));
          } else {
            nodes.add(MathError(text, 'Unknown command in text'));
          }
        default:
          words.write(text);
      }
    }
    _depth--;
    flush();
    return nodes.length == 1 ? nodes.single : MathRow(nodes);
  }

  static final _whitespace = RegExp(r'\s+');

  // Colors, tags and links ---------------------------------------------------

  MathNode _textColor(Token token) {
    final color = _color();
    if (color == null) {
      _ignoredArgument();
      return _errorFrom(token.start, 'Unknown color');
    }
    return _unary(token, (body) => MathColored(color, body));
  }

  static final _colorPattern = RegExp(
    r'(?:\[\s*(HTML|RGB|rgb|gray)\s*\])?\s*\{\s*([#\w.,\s]{1,40}?)\s*\}',
  );

  int? _color() {
    final match = _tokens.takeMatch(_colorPattern);
    if (match == null) return null;
    final value = match[2]!;
    int? channels(double scale) {
      final parts = value
          .split(',')
          .map((part) => double.tryParse(part.trim()));
      if (parts.length != 3 || parts.contains(null)) return null;
      return parts.fold<int>(
        0xFF,
        (argb, part) => argb << 8 | (part! * scale).clamp(0.0, 255.0).round(),
      );
    }

    return switch (match[1]) {
      'RGB' => channels(1),
      'rgb' => channels(255),
      'gray' => switch (double.tryParse(value)) {
        final level? =>
          0xFF000000 | (level * 255).clamp(0.0, 255.0).round() * 0x010101,
        null => null,
      },
      _ => namedColors[value.toLowerCase()] ?? _hexColor(value),
    };
  }

  static int? _hexColor(String value) {
    final digits = value.startsWith('#') ? value.substring(1) : value;
    final number = int.tryParse(digits, radix: 16);
    return switch (digits.length) {
      _ when number == null => null,
      6 => 0xFF000000 | number,
      3 =>
        0xFF000000 |
            (number >> 8) * 0x110000 |
            (number >> 4 & 0xF) * 0x1100 |
            (number & 0xF) * 0x11,
      _ => null,
    };
  }

  MathNode? _readTag(Token token) {
    final hasParentheses = !_tokens.takeIf('*');
    if (_tokens.peek().text != '{') return _missing(token);
    _tokens.take();
    final words = _wordGroup(MathVariant.roman);
    _tag = hasParentheses
        ? MathRow([const MathText('('), words, const MathText(')')])
        : words;
    return null;
  }

  static final _plainArgument = RegExp(r'\{[^{}]*\}');

  void _ignoredArgument() => _tokens.takeMatch(_plainArgument);

  MathNode? _ignored(Token token) {
    _ignoredArgument();
    return null;
  }

  /// Shows the body of `\href`. Links inside a formula do nothing.
  MathNode _link(Token token) {
    _ignoredArgument();
    return _argument() ?? _missing(token);
  }

  // Environments -------------------------------------------------------------

  static final _environmentName = RegExp(r'\{\s*([A-Za-z]+\*?)\s*\}');

  MathNode _environment(Token token) {
    final name = _tokens.takeMatch(_environmentName)?[1];
    if (name == null) return _missing(token);
    final environment = mathEnvironments[name];
    if (environment == null) {
      _skipEnvironment();
      return _errorFrom(token.start, 'Unknown environment');
    }
    final columns = switch (environment.argument) {
      MathEnvironmentArgument.none => null,
      MathEnvironmentArgument.optional => _tokens.takeMatch(_position)?[1],
      MathEnvironmentArgument.required => _columnArgument(),
    };
    _environments.add(name);
    final outerTag = _tag;
    _tag = null;
    final rows = _rows(_Until.environment);
    _tag = outerTag;
    _environments.removeLast();
    final linesAtEnd = _trailingLines;
    _trailingLines = 0;
    _takeEnd(name);
    return environment.build(rows, columns, linesAtEnd);
  }

  static final _position = RegExp(r'\[\s*([a-z]?)\s*\]');

  /// Reads `{l|cc}`, leaving out anything in inner braces, such as the
  /// widths of `p{2cm}`.
  String? _columnArgument() {
    _tokens.takeMatch(_position);
    if (!_tokens.takeIf('{')) return null;
    final columns = StringBuffer();
    for (var open = 1; open > 0;) {
      final token = _tokens.take();
      if (token.isEnd) break;
      if (token.text == '{') open++;
      if (token.text == '}') open--;
      if (open == 1) columns.write(token.text);
    }
    return '$columns';
  }

  /// Skips to the end of an environment whose `\begin{name}` is taken.
  void _skipEnvironment() {
    for (var open = 1; open > 0;) {
      final token = _tokens.take();
      if (token.isEnd) return;
      if (token.text == r'\begin') open++;
      if (token.text == r'\end') open--;
    }
    _tokens.takeMatch(_environmentName);
  }

  /// Takes `\end{name}`, unless it closes an environment further out.
  void _takeEnd(String name) {
    final start = _tokens.position;
    if (_tokens.peek().text != r'\end') return;
    _tokens.take();
    final end = _tokens.takeMatch(_environmentName)?[1];
    if (end != name && _environments.contains(end)) _tokens.position = start;
  }

  int _trailingLines = 0;

  int _lines() {
    var count = 0;
    while (_ruleCommands.contains(_tokens.peek().text)) {
      _tokens.take();
      count++;
    }
    return count;
  }

  static const _ruleCommands = {
    r'\hline',
    r'\hdashline',
    r'\toprule',
    r'\midrule',
    r'\bottomrule',
  };

  static final _rowGap = RegExp(
    r'\[\s*([+-]?(?:\d+\.?\d*|\.\d+))\s*(em|ex|mu|pt|px|cm|mm|in|bp|pc)\s*\]',
  );

  /// Reads the rows of a table up to [until]. [firstCell] is already read
  /// when the table has no environment.
  List<MathTableRow> _rows(_Until until, {MathNode? firstCell}) {
    final rows = <MathTableRow>[];
    var lines = firstCell == null ? _lines() : 0;
    var cells = [firstCell ?? MathRow(_row(until))];

    void endRow([MathLength? gap]) {
      final isEmbedded = until == _Until.environment;
      rows.add(
        MathTableRow(
          cells,
          gapAfter: gap,
          linesBefore: lines,
          tag: isEmbedded ? _tag : null,
        ),
      );
      if (isEmbedded) _tag = null;
    }

    while (true) {
      final token = _tokens.peek();
      if (token.text == '&') {
        _tokens.take();
        cells.add(MathRow(_row(until)));
      } else if (_isCellEnd(token)) {
        _tokens.take();
        final gap = _tokens.takeMatch(_rowGap, skipSpace: false);
        endRow(gap == null ? null : _lengthFrom(gap));
        lines = _lines();
        cells = [MathRow(_row(until))];
      } else {
        break;
      }
    }

    // TeX drops an empty row after the last `\\`.
    final isEmpty = cells.length == 1 && _isEmpty(cells.single);
    if (isEmpty && rows.isNotEmpty && _tag == null) {
      _trailingLines = lines;
    } else {
      _trailingLines = 0;
      endRow();
    }
    return rows;
  }

  static bool _isEmpty(MathNode node) =>
      node is MathRow && node.children.isEmpty;

  MathNode _substack(Token token) {
    if (_tokens.peek().text != '{') return _missing(token);
    _tokens.take();
    final rows = _rows(_Until.brace);
    _tokens.takeIf('}');
    return substackTable(rows);
  }
}

extension on String {
  String? get orNull => isEmpty ? null : this;
}
