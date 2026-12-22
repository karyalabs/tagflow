import 'package:tagflow_math/src/ast/nodes.dart';
import 'package:tagflow_math/src/speech/names.dart';

/// Describes a formula in English for a screen reader, such as "x squared
/// plus y squared".
///
/// Anything longer than a symbol or a number is closed with a word, as in
/// "square root of x plus 1 end root", so the listener can tell what belongs
/// together.
String describeMath(MathNode node) => _join(_words(node));

/// Puts words together, with punctuation on the word before it.
String _join(Iterable<String> words) {
  final result = StringBuffer();
  for (final word in words) {
    if (word.isEmpty) continue;
    if (result.isNotEmpty && !_punctuation.contains(word[0])) result.write(' ');
    result.write(word);
  }
  return '$result';
}

const _punctuation = {',', ';', ':', '.'};

Iterable<String> _words(MathNode node) => switch (node) {
  MathRow(:final children) => _row(children),
  MathSymbol(:final name) => [_symbol(name)],
  MathText(:final text) => [text.trim()],
  MathSpace() || MathPhantom() => const [],
  MathFraction() => _fraction(node),
  MathRadical() => _root(node),
  MathScripts() => _scripts(node),
  MathOperator() => [_operator(node)],
  MathAccent() => _accent(node),
  MathDecoration() => _decoration(node),
  MathBrace(:final body) => _words(body),
  MathStack() => _stack(node),
  MathArrow() => _arrow(node),
  MathDelimited() => _delimited(node),
  MathMiddle(:final delimiter) => [
    if (delimiter != null) _delimiter(delimiter, isOpening: true),
  ],
  MathSizedDelimiter(:final delimiter, :final atom) => [
    if (delimiter != null)
      _delimiter(delimiter, isOpening: atom != MathAtom.close),
  ],
  MathTable() => _table(node),
  MathStyledLetters(:final body) ||
  MathStyled(:final body) ||
  MathScaled(:final body) ||
  MathColored(:final body) ||
  MathClassed(:final body) => _words(body),
  MathNegated() => _negated(node),
  MathTagged(:final body, :final tag) => [
    ..._words(body),
    ',',
    'tag',
    ..._words(tag),
  ],
  MathError(:final source) => [source],
};

// Rows ----------------------------------------------------------------------

Iterable<String> _row(List<MathNode> children) sync* {
  for (var index = 0; index < children.length; index++) {
    final child = children[index];

    // Digits are symbols of their own; read them as one number.
    final number = StringBuffer();
    while (index < children.length && _isDigit(children[index], number)) {
      number.write(_symbolIn(children[index])!.name);
      index++;
    }
    if (number.isNotEmpty) {
      index--;
      // The last digit may carry the scripts: 10^2 is a base of its own.
      final next = index + 1 < children.length ? children[index + 1] : null;
      if (next
          case MathScripts(
            base: MathSymbol(:final name),
            :final subscript,
            :final superscript,
          )
          when _digits.contains(name)) {
        index++;
        yield* _scripts(
          MathScripts(
            MathText('$number$name'),
            superscript: superscript,
            subscript: subscript,
          ),
        );
      } else {
        yield '$number';
      }
      continue;
    }

    yield* _words(child);
    if (_takesOperand(child) && _startsOperand(children, index + 1)) yield 'of';
  }
}

const _digits = {'0', '1', '2', '3', '4', '5', '6', '7', '8', '9'};

/// Whether [node] continues the number in [before]. That includes `{,}`, which
/// is how TeX writes a thousands separator.
bool _isDigit(MathNode node, StringBuffer before) =>
    switch (_symbolIn(node)?.name) {
      null => false,
      '.' => node is MathSymbol && before.isNotEmpty,
      ',' => node is MathRow && before.isNotEmpty,
      final name => node is MathSymbol && _digits.contains(name),
    };

MathSymbol? _symbolIn(MathNode node) => switch (node) {
  MathSymbol() => node,
  MathRow(children: [final MathSymbol only]) => only,
  _ => null,
};

/// Whether [node] is a function or operator that something follows.
bool _takesOperand(MathNode node) => switch (node) {
  MathOperator() => true,
  MathScripts(:final base) || MathStack(:final base) => _takesOperand(base),
  MathRow(children: [final only]) => _takesOperand(only),
  _ => false,
};

bool _startsOperand(List<MathNode> children, int from) {
  for (final node in children.skip(from)) {
    if (node is MathSpace) continue;
    return switch (node) {
      MathSymbol(:final atom) =>
        atom == MathAtom.ord || atom == MathAtom.open || node.name == '-',
      MathNegated() || MathArrow() => false,
      _ => true,
    };
  }
  return false;
}

String _symbol(String name) =>
    spokenSymbols[name] ?? (name.startsWith(r'\') ? name.substring(1) : name);

/// Whether [node] is one word when read, so it needs no closing word.
bool _isShort(MathNode node) => switch (node) {
  MathSymbol() || MathText() || MathAccent() => true,
  MathRow(:final children) =>
    children.length < 2 && children.every(_isShort) ||
        children.every((child) => _isDigit(child, StringBuffer('0'))) ||
        children.length == 2 &&
            _isSign(children.first) &&
            _isShort(children.last),
  MathStyledLetters(:final body) || MathColored(:final body) => _isShort(body),
  _ => false,
};

bool _isSign(MathNode node) =>
    node is MathSymbol && (node.name == '-' || node.name == '+');

/// The words of [node], then [end] when it is more than one word.
Iterable<String> _closed(MathNode node, String end) => [
  ..._words(node),
  if (!_isShort(node)) end,
];

// Fractions and roots -------------------------------------------------------

Iterable<String> _fraction(MathFraction node) {
  final MathFraction(:numerator, :denominator) = node;
  if (!node.hasBar && node.left != null) {
    return [..._words(numerator), 'choose', ..._words(denominator)];
  }
  final isShort = _isShort(numerator) && _isShort(denominator);
  return [
    'fraction',
    ..._words(numerator),
    'over',
    ..._words(denominator),
    if (!isShort) 'end fraction',
  ];
}

Iterable<String> _root(MathRadical node) {
  final index = node.index;
  final name = switch (index == null ? '2' : describeMath(index)) {
    '2' => 'square root of',
    '3' => 'cube root of',
    final degree => 'root $degree of',
  };
  return [name, ..._closed(node.body, 'end root')];
}

// Scripts -------------------------------------------------------------------

Iterable<String> _scripts(MathScripts node) {
  final MathScripts(:base, :subscript, :superscript) = node;
  if (base is MathOperator) return _limits(base, subscript, superscript);
  if (base is MathBrace) {
    return [
      ..._words(base),
      ', labeled',
      if (superscript != null) ..._words(superscript),
      if (subscript != null) ..._words(subscript),
      ',',
    ];
  }
  final isEmpty = base is MathRow && base.children.isEmpty;
  return [
    ..._words(base),
    if (subscript != null) ...[
      if (isEmpty) 'subscript' else 'sub',
      ..._closed(subscript, 'end sub'),
    ],
    if (superscript != null)
      if (isEmpty) ...[
        'superscript',
        ..._words(superscript),
      ] else
        ..._power(base, superscript),
  ];
}

Iterable<String> _power(MathNode base, MathNode power) {
  final parts = power is MathRow ? power.children : [power];
  final primes = parts.takeWhile(_isPrime).length;
  if (primes > 0) {
    final rest = parts.skip(primes).toList();
    return [
      switch (primes) {
        1 => 'prime',
        2 => 'double prime',
        3 => 'triple prime',
        _ => '$primes primes',
      },
      if (rest.isNotEmpty)
        ..._power(base, rest.length == 1 ? rest.single : MathRow(rest)),
    ];
  }
  return switch (describeMath(power)) {
    '2' => ['squared'],
    '3' => ['cubed'],
    'T' || 'top' || 'intercal' => ['transpose'],
    'star' => ['star'],
    'dagger' => ['dagger'],
    'plus' => ['plus'],
    'minus' => ['minus'],
    'composed with' => ['degrees'],
    'minus 1' when _hasInverse(base) => ['inverse'],
    _ => ['to the power of', ..._closed(power, 'end power')],
  };
}

bool _isPrime(MathNode node) => node is MathSymbol && node.name == r'\prime';

/// Whether a power of -1 is an inverse: on a function, or on a capital, which
/// tends to be a matrix.
bool _hasInverse(MathNode base) => switch (base) {
  MathOperator() || MathDelimited(body: MathTable()) => true,
  MathSymbol(:final name) =>
    name.length == 1 && name != name.toLowerCase() || name == 'f',
  MathStyledLetters(:final body) => _hasInverse(body),
  _ => false,
};

// Operators -----------------------------------------------------------------

String _operator(MathOperator node) {
  switch (node) {
    case MathBigOperator(:final glyph, :final name):
      return spokenOperators[glyph] ?? _symbol(name);
    case MathFunction(:final body):
      final name = describeMath(body);
      return spokenFunctions[name] ?? name;
  }
}

Iterable<String> _limits(MathOperator node, MathNode? below, MathNode? above) {
  final name = _operator(node);
  final isLimit = name.startsWith('lim');
  if (node is MathFunction && !isLimit && node.limits == MathLimits.never) {
    return [
      name,
      if (below != null) ...[
        if (name.endsWith('log')) 'base' else 'sub',
        ..._closed(below, 'end sub'),
      ],
      if (above != null) ..._power(node, above),
    ];
  }
  final start = below == null ? null : describeMath(below);
  return [
    name,
    if (start != null) ...[
      if (isLimit)
        'as'
      else if (above != null || _hasStart(below!))
        'from'
      else
        'over',
      if (isLimit) start.replaceFirst(' to ', ' approaches ') else start,
    ],
    if (above != null) ...['to', ..._words(above)],
  ];
}

/// Whether the lower limit gives a start, as in `i = 1`.
bool _hasStart(MathNode node) =>
    node is MathRow &&
    node.children.any((child) => child is MathSymbol && child.name == '=');

// Accents and marks ---------------------------------------------------------

Iterable<String> _accent(MathAccent node) {
  final body = _words(node.body);
  return switch (node.kind) {
    MathAccentKind.vec || MathAccentKind.rightArrow => ['vector', ...body],
    MathAccentKind.hat || MathAccentKind.wideHat => [...body, 'hat'],
    MathAccentKind.tilde || MathAccentKind.wideTilde => [...body, 'tilde'],
    MathAccentKind.check || MathAccentKind.wideCheck => [...body, 'check'],
    MathAccentKind.bar => [...body, 'bar'],
    MathAccentKind.dot => [...body, 'dot'],
    MathAccentKind.doubleDot => [...body, 'double dot'],
    MathAccentKind.tripleDot => [...body, 'triple dot'],
    MathAccentKind.breve => [...body, 'breve'],
    MathAccentKind.acute => [...body, 'acute'],
    MathAccentKind.grave => [...body, 'grave'],
    MathAccentKind.ring => [...body, 'ring'],
    MathAccentKind.leftArrow => [...body, 'under a left arrow'],
    MathAccentKind.leftRightArrow => ['line', ...body],
  };
}

Iterable<String> _decoration(MathDecoration node) {
  final body = node.body;
  return switch (node.kind) {
    MathDecorationKind.overline when _isShort(body) => [..._words(body), 'bar'],
    MathDecorationKind.overline => [
      'overline',
      ..._words(body),
      'end overline',
    ],
    MathDecorationKind.underline => [
      'underline',
      ..._closed(body, 'end underline'),
    ],
    MathDecorationKind.box => _words(body),
    MathDecorationKind.cancel ||
    MathDecorationKind.backCancel ||
    MathDecorationKind.crossCancel ||
    MathDecorationKind.strikeOut => [
      'crossed out',
      ..._closed(body, 'end crossed out'),
    ],
  };
}

Iterable<String> _stack(MathStack node) {
  final MathStack(:base, :above, :below) = node;
  final operator = switch (base) {
    MathRow(children: [final MathOperator only]) => only,
    final MathOperator operator => operator,
    _ => null,
  };
  if (operator != null) {
    return _limits(operator.withLimits(MathLimits.auto), below, above);
  }
  return [
    ..._words(base),
    if (above != null) ...['with', ..._words(above), 'above'],
    if (below != null) ...['with', ..._words(below), 'below'],
  ];
}

Iterable<String> _arrow(MathArrow node) => [
  switch (node.kind) {
    MathArrowKind.left ||
    MathArrowKind.doubleLeft ||
    MathArrowKind.hookLeft ||
    MathArrowKind.leftHarpoonUp ||
    MathArrowKind.leftHarpoonDown => 'left arrow',
    MathArrowKind.leftRight ||
    MathArrowKind.doubleLeftRight ||
    MathArrowKind.rightLeftHarpoons => 'left right arrow',
    MathArrowKind.mapsTo => 'maps to',
    MathArrowKind.longEqual => 'equals',
    MathArrowKind.right ||
    MathArrowKind.doubleRight ||
    MathArrowKind.hookRight ||
    MathArrowKind.rightHarpoonUp ||
    MathArrowKind.rightHarpoonDown ||
    MathArrowKind.twoHeadRight => 'right arrow',
  },
  if (describeMath(node.above) case final above when above.isNotEmpty) ...[
    'labeled',
    above,
  ],
  if (node.below case final below?) ...['over', ..._words(below)],
];

Iterable<String> _negated(MathNegated node) => switch (describeMath(
  node.body,
)) {
  'equals' => ['does not equal'],
  'in' => ['not in'],
  'contains' => ['does not contain'],
  'there exists' => ['there does not exist'],
  final words when words.startsWith('is ') => ['is not ${words.substring(3)}'],
  final words => ['not', words],
};

// Delimiters and tables -----------------------------------------------------

String _delimiter(String glyph, {required bool isOpening}) => switch (glyph) {
  '(' => 'open paren',
  ')' => 'close paren',
  '[' => 'open bracket',
  ']' => 'close bracket',
  '{' => 'open brace',
  '}' => 'close brace',
  '⟨' => 'open angle',
  '⟩' => 'close angle',
  '⌊' => 'open floor',
  '⌋' => 'close floor',
  '⌈' => 'open ceiling',
  '⌉' => 'close ceiling',
  '∣' => 'vertical bar',
  '∥' => 'double vertical bar',
  '/' => 'over',
  _ => isOpening ? 'open delimiter' : 'close delimiter',
};

Iterable<String> _delimited(MathDelimited node) {
  final MathDelimited(:left, :right, :body) = node;
  final table = switch (body) {
    MathTable() => body,
    MathRow(children: [final MathTable only]) => only,
    _ => null,
  };
  if (table != null) {
    if (left == '{' && right == null || left == null && right == '}') {
      return ['cases:', _rows(table, cell: ', ')];
    }
    if (left == '∣') return _matrix(table, 'determinant');
    return _matrix(table, 'matrix');
  }
  Iterable<String> named(String name) => [
    '$name of',
    ..._closed(body, 'end $name'),
  ];
  return switch ((left, right)) {
    ('∣', '∣') => named('absolute value'),
    ('∥', '∥') => named('norm'),
    ('⌊', '⌋') => named('floor'),
    ('⌈', '⌉') => named('ceiling'),
    ('∣', '⟩') => ['ket', ..._words(body)],
    ('⟨', '∣') => ['bra', ..._words(body)],
    _ => [
      if (left != null) _delimiter(left, isOpening: true),
      ..._words(body),
      if (right != null) _delimiter(right, isOpening: false),
    ],
  };
}

Iterable<String> _table(MathTable node) {
  if (!node.isLoose && node.style != MathStyle.script) {
    return _matrix(node, 'matrix');
  }
  return [_rows(node, cell: ' ')];
}

Iterable<String> _matrix(MathTable node, String name) {
  final columns = node.rows.fold(
    0,
    (most, row) => row.cells.length > most ? row.cells.length : most,
  );
  return [
    '${node.rows.length} by $columns $name,',
    [
      for (final (index, row) in node.rows.indexed)
        'row ${index + 1}: ${row.cells.map(describeMath).join(', ')}',
    ].join('; '),
    ', end $name',
  ];
}

String _rows(MathTable node, {required String cell}) => node.rows
    .map((row) => row.cells.map(describeMath).where((s) => s.isNotEmpty))
    .map((cells) => cells.join(cell))
    .join('; ');
