/// A piece of TeX source: a command with its backslash, or one character.
final class Token {
  /// A token spelled [text] between two source offsets.
  const Token(this.text, this.start, this.end);

  /// The command or character. Empty at the end of the source.
  final String text;

  /// Where it starts.
  final int start;

  /// Where it ends.
  final int end;

  /// Whether the source has ended.
  bool get isEnd => text.isEmpty;

  /// Whether this is a command, such as `\alpha`.
  bool get isCommand => text.length > 1 && text.startsWith(r'\');
}

/// Splits TeX source into [Token]s on demand.
final class Tokenizer {
  /// Reads [source] from the start.
  Tokenizer(this.source);

  /// The source.
  final String source;

  int _position = 0;
  Token? _next;

  /// Where the next token starts, before any white space.
  int get position => _position;

  set position(int value) {
    _position = value;
    _next = null;
  }

  /// The next token of a formula, where white space means nothing.
  Token peek() => _next ??= _read(_skipIgnored(_position));

  /// Takes the next token of a formula.
  Token take() {
    final token = peek();
    position = token.end;
    return token;
  }

  /// Takes the next token if it is [text].
  bool takeIf(String text) {
    if (peek().text != text) return false;
    take();
    return true;
  }

  /// Takes the next token of words, where white space counts.
  Token takeRaw() {
    final token = _read(_position);
    position = token.end;
    return token;
  }

  /// Takes a match of [pattern] that starts here, or after white space when
  /// [skipSpace] is set.
  Match? takeMatch(RegExp pattern, {bool skipSpace = true}) {
    final start = skipSpace ? _skipIgnored(_position) : _position;
    final match = pattern.matchAsPrefix(source, start);
    if (match != null) position = match.end;
    return match;
  }

  Token _read(int start) {
    if (start >= source.length) return Token('', source.length, source.length);
    var end = start + 1;
    if (source.codeUnitAt(start) == _backslash && end < source.length) {
      if (_isLetter(source.codeUnitAt(end))) {
        while (end < source.length && _isLetter(source.codeUnitAt(end))) {
          end++;
        }
        // `\operatorname*` and `\hspace*` are commands of their own.
        if (end < source.length && source[end] == '*') {
          final starred = source.substring(start, end + 1);
          if (starred == r'\operatorname*' || starred == r'\hspace*') {
            return Token(starred, start, end + 1);
          }
        }
        return Token(source.substring(start, end), start, end);
      }
      end += _isHighSurrogate(source.codeUnitAt(end)) ? 2 : 1;
      if (_isSpace(source.codeUnitAt(start + 1))) {
        return Token(r'\ ', start, end);
      }
    } else if (_isHighSurrogate(source.codeUnitAt(start))) {
      end++;
    }
    if (end > source.length) end = source.length;
    return Token(source.substring(start, end), start, end);
  }

  int _skipIgnored(int from) {
    var at = from;
    while (at < source.length) {
      final unit = source.codeUnitAt(at);
      if (_isSpace(unit)) {
        at++;
      } else if (unit == _percent && !_followsDigit(at)) {
        // A comment runs to the end of the line. After a digit, `%` is far
        // more likely a percent sign that lost its backslash (a deviation
        // from TeX).
        while (at < source.length && source.codeUnitAt(at) != _newline) {
          at++;
        }
      } else {
        break;
      }
    }
    return at;
  }

  bool _followsDigit(int at) {
    if (at == 0) return false;
    final unit = source.codeUnitAt(at - 1);
    return unit >= 0x30 && unit <= 0x39;
  }

  static const _backslash = 0x5C;
  static const _percent = 0x25;
  static const _newline = 0x0A;

  static bool _isLetter(int unit) =>
      (unit >= 0x41 && unit <= 0x5A) || (unit >= 0x61 && unit <= 0x7A);

  static bool _isSpace(int unit) =>
      unit == 0x20 || (unit >= 0x09 && unit <= 0x0D) || unit == 0xA0;

  static bool _isHighSurrogate(int unit) => unit >= 0xD800 && unit <= 0xDBFF;
}
