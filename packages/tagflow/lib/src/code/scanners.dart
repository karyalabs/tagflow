part of 'highlighter.dart';

// Every scanner reads source[start, end) once from left to right and hands
// every character to the sink exactly once, in order. Each step consumes at
// least one character and no step looks further back than one character,
// so highlighting is linear in the length of the code and the tokens join
// back to it. There are no regular expressions, so nothing can backtrack.

/// Highlights source[start, end) in [grammar]. [fences] is how many Markdown
/// fences are around it.
void _scan(_Grammar grammar, _Sink sink, int start, int end, {int fences = 0}) {
  switch (grammar) {
    case _Lexical():
      _scanLexical(grammar, sink, start, end);
    case _Markup():
      _scanMarkup(grammar, sink, start, end);
    case _Css():
      _scanCss(sink, start, end);
    case _Markdown():
      _scanMarkdown(sink, start, end, fences);
    case _Diff():
      _scanDiff(sink, start, end);
  }
}

// Character classes.

const _newline = 0x0A;
const _space = 0x20;
const _tab = 0x09;
const _cr = 0x0D;

bool _isSpace(int c) => c == _space || c == _tab || c == _cr || c == 0x0C;

bool _isDigit(int c) => c >= 0x30 && c <= 0x39;

bool _isUpper(int c) => c >= 0x41 && c <= 0x5A;

bool _isLower(int c) => c >= 0x61 && c <= 0x7A;

bool _isLetter(int c) => _isUpper(c) || _isLower(c) || c >= 0x80;

bool _isWord(int c) => _isLetter(c) || _isDigit(c) || c == 0x5F; // _

const _operators = '+-*/%=<>!&|^~?:';
const _punctuation = '(){}[];,.';

TokenKind _symbol(int c) {
  final char = String.fromCharCode(c);
  if (_operators.contains(char)) return TokenKind.operator;
  if (_punctuation.contains(char)) return TokenKind.punctuation;
  return TokenKind.plain;
}

/// The index of [text] at or after [from], or -1 when there is none that
/// ends by [end].
///
/// Unlike [String.indexOf] it never looks past [end]. Code in one of many
/// fences of a Markdown document ends long before the document does.
int _indexOf(String s, String text, int from, int end) {
  final first = text.codeUnitAt(0);
  for (var i = from; i + text.length <= end; i++) {
    if (s.codeUnitAt(i) == first && s.startsWith(text, i)) return i;
  }
  return -1;
}

/// The end of the line at [i]: the index of its line break, or [end].
int _lineEnd(String s, int i, int end) {
  final n = _indexOf(s, '\n', i, end);
  return n < 0 ? end : n;
}

/// The index just past [close] at or after [from], or [end] when it is not
/// found before [end].
int _past(String s, String close, int from, int end) {
  final i = _indexOf(s, close, from, end);
  return i < 0 ? end : i + close.length;
}

/// The index of [char] at or after [from] in the same line, or of the line
/// break or [end] when the line has none. Scanning stops at the line, so
/// repeated searches stay linear.
int _findInLine(String s, int char, int from, int end) {
  var i = from;
  while (i < end) {
    final c = s.codeUnitAt(i);
    if (c == char || c == _newline) return i;
    i++;
  }
  return end;
}

/// The first index at or after `from` that is not a space or tab.
int _skipSpaces(String s, int from, int end) {
  var i = from;
  while (i < end && (s.codeUnitAt(i) == _space || s.codeUnitAt(i) == _tab)) {
    i++;
  }
  return i;
}

// Words, numbers, strings and comments.

void _scanLexical(_Lexical g, _Sink sink, int start, int end) {
  final s = sink.source;
  var i = start;
  var lineStart = true;

  bool isStart(int c) =>
      _isLetter(c) ||
      c == 0x5F ||
      g.identifierStart.contains(String.fromCharCode(c));
  bool isPart(int c) =>
      _isWord(c) ||
      g.identifierStart.contains(String.fromCharCode(c)) ||
      g.identifierPart.contains(String.fromCharCode(c));
  int word(int from) {
    var i = from;
    while (i < end && isPart(s.codeUnitAt(i))) {
      i++;
    }
    return i;
  }

  _Quote? quoteAt(int i) {
    for (final quote in g.quotes) {
      if (s.startsWith(quote.open, i)) return quote;
    }
    return null;
  }

  int string(_Quote quote, int i) {
    var j = i + quote.open.length;
    while (j < end) {
      final c = s.codeUnitAt(j);
      if (quote.escapes && c == 0x5C) {
        j += 2;
        continue;
      }
      if (s.startsWith(quote.close, j)) return j + quote.close.length;
      if (!quote.multiline && c == _newline) return j;
      j++;
    }
    return end;
  }

  bool colonFollows(int i) {
    final j = _skipSpaces(s, i, end);
    if (j >= end || s.codeUnitAt(j) != 0x3A) return false; // :
    if (g.keys == _Keys.anyColon) return true;
    return j + 1 >= end ||
        _isSpace(s.codeUnitAt(j + 1)) ||
        s.codeUnitAt(j + 1) == _newline;
  }

  TokenKind classify(int from, int to) {
    final text = s.substring(from, to);
    final key = g.caseInsensitive ? text.toLowerCase() : text;
    if (g.keys != _Keys.none && colonFollows(to)) return TokenKind.attribute;
    if (g.keywords.contains(key)) return TokenKind.keyword;
    if (g.constants.contains(key)) return TokenKind.constant;
    if (g.types.contains(key)) return TokenKind.type;
    if (g.builtins.contains(key)) return TokenKind.function;
    final next = _skipSpaces(s, to, end);
    if (g.calls && next < end && s.codeUnitAt(next) == 0x28) {
      return TokenKind.function;
    }
    if (g.macros &&
        to < end &&
        s.codeUnitAt(to) == 0x21 && // !
        (to + 1 >= end || s.codeUnitAt(to + 1) != 0x3D)) {
      return TokenKind.function;
    }
    if (g.capitalizedTypes && _isUpper(s.codeUnitAt(from))) {
      for (var k = from; k < to; k++) {
        if (_isLower(s.codeUnitAt(k))) return TokenKind.type;
      }
      return to - from > 1 ? TokenKind.constant : TokenKind.type;
    }
    return TokenKind.plain;
  }

  while (i < end) {
    final c = s.codeUnitAt(i);
    if (c == _newline) {
      sink.add(i, i + 1, TokenKind.plain);
      i++;
      lineStart = true;
      continue;
    }
    if (_isSpace(c)) {
      sink.add(i, i + 1, TokenKind.plain);
      i++;
      continue;
    }
    final atLineStart = lineStart;
    lineStart = false;

    final meta = g.lineMeta;
    if (atLineStart && meta != null && s.startsWith(meta, i)) {
      final j = _lineEnd(s, i, end);
      sink.add(i, j, TokenKind.meta);
      i = j;
      continue;
    }

    var j = _comment(g, s, i, start, end);
    if (j > i) {
      sink.add(i, j, TokenKind.comment);
      i = j;
      continue;
    }

    final quote = quoteAt(i);
    if (quote != null && !(g.lifetimes && _isLifetime(s, i, end))) {
      j = string(quote, i);
      final kind = g.keys != _Keys.none && colonFollows(j)
          ? TokenKind.attribute
          : TokenKind.string;
      sink.add(i, j, kind);
      i = j;
      continue;
    }

    if (g.lifetimes && c == 0x27) {
      j = word(i + 1);
      sink.add(i, j, TokenKind.variable);
      i = j;
      continue;
    }

    if (g.variables && c == 0x24) {
      j = _variable(s, i, end);
      sink.add(i, j, j > i + 1 ? TokenKind.variable : TokenKind.plain);
      i = j;
      continue;
    }

    if (g.annotations && c == 0x40 && i + 1 < end) {
      if (isStart(s.codeUnitAt(i + 1))) {
        j = word(i + 1);
        sink.add(i, j, TokenKind.meta);
        i = j;
        continue;
      }
    }

    final previous = i > start ? s.codeUnitAt(i - 1) : _space;
    if (!isPart(previous) &&
        (_isDigit(c) ||
            (c == 0x2E && i + 1 < end && _isDigit(s.codeUnitAt(i + 1))))) {
      j = _number(s, i, end);
      sink.add(i, j, TokenKind.number);
      i = j;
      continue;
    }

    if (isStart(c)) {
      j = word(i + 1);
      // A string prefix such as Python's f in f"...".
      final prefix = s.substring(i, j);
      final quoted = j < end ? quoteAt(j) : null;
      if (quoted != null && g.stringPrefixes.contains(prefix.toLowerCase())) {
        final k = string(quoted, j);
        sink.add(i, k, TokenKind.string);
        i = k;
        continue;
      }
      sink.add(i, j, classify(i, j));
      i = j;
      continue;
    }

    sink.add(i, i + 1, _symbol(c));
    i++;
  }
}

/// The end of a comment at [i], or [i] when none starts there.
int _comment(_Lexical g, String s, int i, int start, int end) {
  for (final prefix in g.lineComments) {
    if (!s.startsWith(prefix, i)) continue;
    if (g.hashCommentsNeedSpace &&
        i > start &&
        !_isSpace(s.codeUnitAt(i - 1)) &&
        s.codeUnitAt(i - 1) != _newline) {
      continue;
    }
    return _lineEnd(s, i, end);
  }
  for (final (open, close) in g.blockComments) {
    if (s.startsWith(open, i)) {
      return _past(s, close, i + open.length, end);
    }
  }
  return i;
}

/// Whether the `'` at [i] starts a Rust lifetime such as `'a` rather than
/// a character such as `'a'`.
bool _isLifetime(String s, int i, int end) =>
    s.codeUnitAt(i) == 0x27 &&
    i + 1 < end &&
    (_isLetter(s.codeUnitAt(i + 1)) || s.codeUnitAt(i + 1) == 0x5F) &&
    (i + 2 >= end || s.codeUnitAt(i + 2) != 0x27);

/// The end of a shell variable such as `$HOME`, `${name}`, `$1` or `$?` at
/// [i].
int _variable(String s, int i, int end) {
  final j = i + 1;
  if (j >= end) return j;
  final c = s.codeUnitAt(j);
  if (c == 0x7B) {
    final close = _findInLine(s, 0x7D, j, end);
    return close < end && s.codeUnitAt(close) == 0x7D ? close + 1 : close;
  }
  if (_isLetter(c) || c == 0x5F) {
    var k = j;
    while (k < end && _isWord(s.codeUnitAt(k))) {
      k++;
    }
    return k;
  }
  if (_isDigit(c) || r'#?@*!$-'.contains(String.fromCharCode(c))) {
    return j + 1;
  }
  return j;
}

/// The end of a number at [i], such as `42`, `0xFF`, `1_000`, `3.14`,
/// `1e-9` or `10px`.
int _number(String s, int i, int end) {
  final hex = s.startsWith('0x', i) || s.startsWith('0X', i);
  var j = i;
  while (j < end) {
    final c = s.codeUnitAt(j);
    if (_isWord(c) && c < 0x80) {
      j++;
    } else if (c == 0x2E && j + 1 < end && _isDigit(s.codeUnitAt(j + 1))) {
      j++;
    } else if ((c == 0x2B || c == 0x2D) &&
        !hex &&
        (s.codeUnitAt(j - 1) | 0x20) == 0x65) {
      j++;
    } else {
      break;
    }
  }
  return j;
}

// Markup.

bool _isNameChar(int c) =>
    _isWord(c) || c == 0x2D || c == 0x2E || c == 0x3A; // - . :

void _scanMarkup(_Markup g, _Sink sink, int start, int end) {
  final s = sink.source;
  var i = start;
  while (i < end) {
    final c = s.codeUnitAt(i);
    if (s.startsWith('<!--', i)) {
      final j = _past(s, '-->', i + 4, end);
      sink.add(i, j, TokenKind.comment);
      i = j;
    } else if (s.startsWith('<![CDATA[', i)) {
      final j = _past(s, ']]>', i + 9, end);
      sink.add(i, j, TokenKind.string);
      i = j;
    } else if (c == 0x3C &&
        i + 1 < end &&
        (s.codeUnitAt(i + 1) == 0x21 || s.codeUnitAt(i + 1) == 0x3F)) {
      final j = _past(s, '>', i + 2, end);
      sink.add(i, j, TokenKind.meta);
      i = j;
    } else if (c == 0x3C && _opensTag(s, i, end)) {
      i = _tag(g, sink, i, end);
    } else if (c == 0x26) {
      var j = i + 1;
      while (j < end &&
          j - i < 32 &&
          (_isWord(s.codeUnitAt(j)) || s.codeUnitAt(j) == 0x23)) {
        j++;
      }
      if (j < end && j > i + 1 && s.codeUnitAt(j) == 0x3B) {
        sink.add(i, j + 1, TokenKind.constant);
        i = j + 1;
      } else {
        sink.add(i, i + 1, TokenKind.plain);
        i++;
      }
    } else {
      var j = i + 1;
      while (j < end && s.codeUnitAt(j) != 0x3C && s.codeUnitAt(j) != 0x26) {
        j++;
      }
      sink.add(i, j, TokenKind.plain);
      i = j;
    }
  }
}

bool _opensTag(String s, int i, int end) {
  var j = i + 1;
  if (j < end && s.codeUnitAt(j) == 0x2F) j++;
  return j < end && _isLetter(s.codeUnitAt(j));
}

/// Scans the tag at [i] and, for an HTML `script` or `style` element, its
/// content. Returns where scanning goes on.
int _tag(_Markup g, _Sink sink, int i, int end) {
  final s = sink.source;
  final closing = s.codeUnitAt(i + 1) == 0x2F;
  var j = closing ? i + 2 : i + 1;
  sink.add(i, j, TokenKind.punctuation);
  final nameStart = j;
  while (j < end && _isNameChar(s.codeUnitAt(j))) {
    j++;
  }
  sink.add(nameStart, j, TokenKind.tag);
  final name = s.substring(nameStart, j).toLowerCase();
  var selfClosing = false;
  while (j < end) {
    final c = s.codeUnitAt(j);
    if (c == 0x3E) {
      sink.add(j, j + 1, TokenKind.punctuation);
      j++;
      break;
    }
    if (c == 0x2F && j + 1 < end && s.codeUnitAt(j + 1) == 0x3E) {
      sink.add(j, j + 2, TokenKind.punctuation);
      j += 2;
      selfClosing = true;
      break;
    }
    // A stray < ends the tag, so the next one is read as a tag.
    if (c == 0x3C) return j;
    if (c == 0x22 || c == 0x27) {
      final k = _past(s, String.fromCharCode(c), j + 1, end);
      sink.add(j, k, TokenKind.string);
      j = k;
    } else if (c == 0x3D) {
      sink.add(j, j + 1, TokenKind.operator);
      j++;
    } else if (_isNameChar(c) || c == 0x40) {
      var k = j + 1;
      while (k < end &&
          (_isNameChar(s.codeUnitAt(k)) || s.codeUnitAt(k) == 0x40)) {
        k++;
      }
      sink.add(j, k, TokenKind.attribute);
      j = k;
    } else {
      sink.add(j, j + 1, TokenKind.plain);
      j++;
    }
  }
  if (!g.html || closing || selfClosing) return j;
  final embedded = switch (name) {
    'script' => _byAlias['javascript'],
    'style' => _byAlias['css'],
    _ => null,
  };
  if (embedded == null) return j;
  final close = _closingTag(s, name, j, end);
  _scan(embedded, sink, j, close);
  return close;
}

/// The index of the `</name` that closes a raw text element, matched
/// case-insensitively, or [end].
int _closingTag(String s, String name, int from, int end) {
  var i = _indexOf(s, '</', from, end);
  while (i >= 0 && i + 2 + name.length <= end) {
    if (s.substring(i + 2, i + 2 + name.length).toLowerCase() == name) {
      return i;
    }
    i = _indexOf(s, '</', i + 2, end);
  }
  return end;
}

// CSS, with SCSS variables and line comments.

void _scanCss(_Sink sink, int start, int end) {
  final s = sink.source;
  var depth = 0;
  var i = start;

  bool identStart(int k) {
    if (k >= end) return false;
    final c = s.codeUnitAt(k);
    if (_isLetter(c) || c == 0x5F) return true;
    return c == 0x2D &&
        k + 1 < end &&
        (_isLetter(s.codeUnitAt(k + 1)) || s.codeUnitAt(k + 1) == 0x2D);
  }

  int ident(int from) {
    var k = from;
    while (k < end && (_isWord(s.codeUnitAt(k)) || s.codeUnitAt(k) == 0x2D)) {
      k++;
    }
    return k;
  }

  void take(int to, TokenKind kind) {
    sink.add(i, to, kind);
    i = to;
  }

  while (i < end) {
    final c = s.codeUnitAt(i);
    final next = i + 1 < end ? s.codeUnitAt(i + 1) : 0;
    final previous = i > start ? s.codeUnitAt(i - 1) : _newline;
    if (_isSpace(c) || c == _newline) {
      take(i + 1, TokenKind.plain);
    } else if (c == 0x2F && next == 0x2A) {
      take(_past(s, '*/', i + 2, end), TokenKind.comment);
    } else if (c == 0x2F &&
        next == 0x2F &&
        (_isSpace(previous) || previous == _newline)) {
      take(_lineEnd(s, i, end), TokenKind.comment);
    } else if (c == 0x22 || c == 0x27) {
      var j = i + 1;
      while (j < end && s.codeUnitAt(j) != c && s.codeUnitAt(j) != _newline) {
        j += s.codeUnitAt(j) == 0x5C ? 2 : 1;
      }
      take(
        j >= end ? end : (s.codeUnitAt(j) == c ? j + 1 : j),
        TokenKind.string,
      );
    } else if (c == 0x40 && identStart(i + 1)) {
      take(ident(i + 1), TokenKind.keyword);
    } else if (c == 0x24 && identStart(i + 1)) {
      take(ident(i + 1), TokenKind.variable);
    } else if (c == 0x2D && next == 0x2D && identStart(i + 2)) {
      take(ident(i + 2), TokenKind.variable);
    } else if (c == 0x21 && identStart(i + 1)) {
      take(ident(i + 1), TokenKind.keyword);
    } else if (c == 0x7B) {
      depth++;
      take(i + 1, TokenKind.punctuation);
    } else if (c == 0x7D) {
      depth = depth > 0 ? depth - 1 : 0;
      take(i + 1, TokenKind.punctuation);
    } else if (c == 0x23 && depth > 0) {
      take(ident(i + 1), TokenKind.number);
    } else if ((c == 0x23 || c == 0x2E) && identStart(i + 1)) {
      take(ident(i + 1), TokenKind.type);
    } else if (c == 0x3A && depth == 0) {
      final j = next == 0x3A ? i + 2 : i + 1;
      take(identStart(j) ? ident(j) : j, TokenKind.keyword);
    } else if (_isDigit(c) || ((c == 0x2E || c == 0x2D) && _isDigit(next))) {
      var j = i + 1;
      while (j < end &&
          (_isWord(s.codeUnitAt(j)) ||
              s.codeUnitAt(j) == 0x2E ||
              s.codeUnitAt(j) == 0x25)) {
        j++;
      }
      take(j, TokenKind.number);
    } else if (identStart(i)) {
      final j = ident(i);
      final after = _skipSpaces(s, j, end);
      final follows = after < end ? s.codeUnitAt(after) : 0;
      final TokenKind kind;
      if (follows == 0x28) {
        kind = TokenKind.function;
      } else if (depth == 0) {
        kind = TokenKind.tag;
      } else if (follows == 0x3A) {
        kind = TokenKind.attribute;
      } else {
        kind = TokenKind.constant;
      }
      take(j, kind);
    } else {
      take(i + 1, _symbol(c));
    }
  }
}

// Markdown, with fenced code highlighted in its own language.

/// How many fences deep code is highlighted. Every level reads the code again
/// to find where its fences close, so this keeps the scan linear.
const _maxFences = 4;

void _scanMarkdown(_Sink sink, int start, int end, int fences) {
  final s = sink.source;
  var i = start;
  while (i < end) {
    final lineEnd = _lineEnd(s, i, end);
    final next = lineEnd < end ? lineEnd + 1 : end;
    final indent = _skipSpaces(s, i, lineEnd);
    final fence = _fence(s, indent, lineEnd);
    if (fence != null) {
      sink.add(i, next, TokenKind.meta);
      final info = s.substring(indent + fence.length, lineEnd).trim();
      // The content runs to the next line that closes the fence.
      var close = next;
      while (close < end) {
        final closeEnd = _lineEnd(s, close, end);
        final at = _skipSpaces(s, close, closeEnd);
        if (s.startsWith(fence, at) &&
            s.substring(at, closeEnd).trim().replaceAll(fence[0], '').isEmpty) {
          break;
        }
        close = closeEnd < end ? closeEnd + 1 : end;
      }
      final grammar = fences < _maxFences ? _resolve(info) : null;
      if (grammar == null) {
        sink.add(next, close, TokenKind.string);
      } else {
        _scan(grammar, sink, next, close, fences: fences + 1);
      }
      final closeEnd = close < end ? _lineEnd(s, close, end) : end;
      sink.add(close, closeEnd, TokenKind.meta);
      i = closeEnd;
      continue;
    }
    final c = indent < lineEnd ? s.codeUnitAt(indent) : 0;
    sink.add(i, indent, TokenKind.plain);
    if (c == 0x23 && _isHeading(s, indent, lineEnd)) {
      sink.add(indent, lineEnd, TokenKind.heading);
    } else if (_isBreak(s, indent, lineEnd)) {
      sink.add(indent, lineEnd, TokenKind.punctuation);
    } else {
      final content = _marker(s, indent, lineEnd);
      sink.add(indent, content, TokenKind.punctuation);
      _scanInline(sink, content, lineEnd);
    }
    sink.add(lineEnd, next, TokenKind.plain);
    i = next;
  }
}

/// The fence that opens at [i], such as "```", or null.
String? _fence(String s, int i, int end) {
  if (i >= end) return null;
  final c = s.codeUnitAt(i);
  if (c != 0x60 && c != 0x7E) return null;
  var j = i;
  while (j < end && s.codeUnitAt(j) == c) {
    j++;
  }
  return j - i >= 3 ? s.substring(i, j) : null;
}

bool _isHeading(String s, int i, int end) {
  var j = i;
  while (j < end && s.codeUnitAt(j) == 0x23) {
    j++;
  }
  return j - i <= 6 && (j == end || _isSpace(s.codeUnitAt(j)));
}

/// Whether the line from [i] is a thematic break such as `---`.
bool _isBreak(String s, int i, int end) {
  final line = s.substring(i, end).replaceAll(' ', '');
  if (line.length < 3) return false;
  final c = line[0];
  return '-*_'.contains(c) && line.replaceAll(c, '').isEmpty;
}

/// The end of the quote and list markers at the start of a line.
int _marker(String s, int i, int end) {
  var j = i;
  while (j < end) {
    final c = s.codeUnitAt(j);
    if (c == 0x3E) {
      j = _skipSpaces(s, j + 1, end);
    } else if ((c == 0x2D || c == 0x2A || c == 0x2B) &&
        j + 1 < end &&
        s.codeUnitAt(j + 1) == _space) {
      j = _skipSpaces(s, j + 1, end);
    } else if (_isDigit(c)) {
      var k = j;
      while (k < end && _isDigit(s.codeUnitAt(k))) {
        k++;
      }
      if (k + 1 < end &&
          (s.codeUnitAt(k) == 0x2E || s.codeUnitAt(k) == 0x29) &&
          s.codeUnitAt(k + 1) == _space) {
        j = _skipSpaces(s, k + 1, end);
      } else {
        break;
      }
    } else {
      break;
    }
  }
  return j;
}

/// Inline code, link targets and emphasis markers in one line.
void _scanInline(_Sink sink, int start, int end) {
  final s = sink.source;
  var i = start;
  while (i < end) {
    final c = s.codeUnitAt(i);
    if (c == 0x60) {
      final close = _findInLine(s, 0x60, i + 1, end);
      final j = close < end && s.codeUnitAt(close) == 0x60 ? close + 1 : i + 1;
      sink.add(i, j, j > i + 1 ? TokenKind.string : TokenKind.plain);
      i = j;
    } else if (c == 0x5D && i + 1 < end && s.codeUnitAt(i + 1) == 0x28) {
      final j = _findInLine(s, 0x29, i + 2, end);
      sink
        ..add(i, i + 2, TokenKind.punctuation)
        ..add(i + 2, j, TokenKind.attribute);
      i = j;
    } else if (c == 0x2A || c == 0x7E || c == 0x5B || c == 0x5D || c == 0x29) {
      sink.add(i, i + 1, TokenKind.punctuation);
      i++;
    } else {
      sink.add(i, i + 1, TokenKind.plain);
      i++;
    }
  }
}

// Unified diffs.

void _scanDiff(_Sink sink, int start, int end) {
  final s = sink.source;
  var i = start;
  while (i < end) {
    final lineEnd = _lineEnd(s, i, end);
    final TokenKind kind;
    if (s.startsWith('+++', i) ||
        s.startsWith('---', i) ||
        s.startsWith('@@', i) ||
        s.startsWith('diff ', i) ||
        s.startsWith('index ', i)) {
      kind = TokenKind.meta;
    } else if (s.startsWith('+', i)) {
      kind = TokenKind.inserted;
    } else if (s.startsWith('-', i)) {
      kind = TokenKind.deleted;
    } else {
      kind = TokenKind.plain;
    }
    sink
      ..add(i, lineEnd, kind)
      ..add(lineEnd, lineEnd < end ? lineEnd + 1 : end, TokenKind.plain);
    i = lineEnd < end ? lineEnd + 1 : end;
  }
}
