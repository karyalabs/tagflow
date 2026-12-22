import 'dart:ui';

/// Builds a [Path] from SVG path [data], moving each point through [x] and
/// [y].
///
/// It knows the commands that the bundled outlines use: `M`, `L`, `H`, `V`,
/// `C`, `S` and `Z`, absolute and relative.
Path outlinePath(
  String data, {
  required double Function(double) x,
  required double Function(double) y,
}) {
  final path = Path();
  final tokens = _token.allMatches(data).iterator;
  var hasToken = tokens.moveNext();
  double number() {
    final value = double.parse(tokens.current[0]!);
    hasToken = tokens.moveNext();
    return value;
  }

  // The current point, the start of the figure and the last control point.
  var (px, py) = (0.0, 0.0);
  var (sx, sy) = (0.0, 0.0);
  var (cx, cy) = (0.0, 0.0);
  var command = '';

  while (hasToken) {
    final token = tokens.current[0]!;
    if (_letter.hasMatch(token)) {
      command = token;
      hasToken = tokens.moveNext();
    } else if (command == 'M') {
      command = 'L';
    } else if (command == 'm') {
      command = 'l';
    }
    final isRelative = command == command.toLowerCase();
    double nextX() => number() + (isRelative ? px : 0);
    double nextY() => number() + (isRelative ? py : 0);
    void moveTo(double toX, double toY) => (px, py) = (toX, toY);

    switch (command.toUpperCase()) {
      case 'M':
        moveTo(nextX(), nextY());
        (sx, sy) = (px, py);
        path.moveTo(x(px), y(py));
      case 'L':
        moveTo(nextX(), nextY());
        path.lineTo(x(px), y(py));
      case 'H':
        px = nextX();
        path.lineTo(x(px), y(py));
      case 'V':
        py = nextY();
        path.lineTo(x(px), y(py));
      case 'C' || 'S':
        // `S` starts with the mirror image of the last control point.
        final isSmooth = command.toUpperCase() == 'S';
        final ax = isSmooth ? 2 * px - cx : nextX();
        final ay = isSmooth ? 2 * py - cy : nextY();
        final bx = nextX();
        final by = nextY();
        moveTo(nextX(), nextY());
        path.cubicTo(x(ax), y(ay), x(bx), y(by), x(px), y(py));
        (cx, cy) = (bx, by);
        continue;
      case 'Z':
        path.close();
        (px, py) = (sx, sy);
      default:
        throw UnsupportedError('Path command $command');
    }
    (cx, cy) = (px, py);
  }
  return path;
}

final _token = RegExp(r'[A-Za-z]|[+-]?(?:\d+\.?\d*|\.\d+)');
final _letter = RegExp('[A-Za-z]');
