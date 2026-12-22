import 'dart:math';

import 'package:tagflow_math/src/ast/nodes.dart';
import 'package:tagflow_math/src/parser/commands.dart';

/// The argument that names an environment's columns.
enum MathEnvironmentArgument {
  /// No argument.
  none,

  /// One alignment in brackets, as in `\begin{pmatrix*}[r]`.
  optional,

  /// Columns in braces, as in `\begin{array}{l|cc}`.
  required,
}

/// How a `\begin{...}` environment turns its rows into a node.
final class MathEnvironment {
  /// An environment built by [build].
  const MathEnvironment(
    this.build, {
    this.argument = MathEnvironmentArgument.none,
  });

  /// Builds the node from the rows, the column argument and the number of
  /// lines after the last row.
  final MathNode Function(
    List<MathTableRow> rows,
    String? columns,
    int linesAtEnd,
  )
  build;

  /// The argument after the name.
  final MathEnvironmentArgument argument;
}

/// The environments by name.
final mathEnvironments = <String, MathEnvironment>{
  for (final MapEntry(key: name, value: fences) in matrices.entries) ...{
    name: MathEnvironment(
      (rows, _, lines) => _matrix(rows, fences, linesAtEnd: lines),
    ),
    '$name*': MathEnvironment(
      (rows, columns, lines) =>
          _matrix(rows, fences, columns: columns, linesAtEnd: lines),
      argument: MathEnvironmentArgument.optional,
    ),
  },
  'smallmatrix': MathEnvironment(
    (rows, _, _) => MathTable(
      rows,
      columns: const [MathColumn(gapBefore: 0.195, gapAfter: 0.195)],
      style: MathStyle.script,
      rowStretch: 0.5,
    ),
  ),
  for (final name in ['array', 'darray', 'tabular'])
    name: MathEnvironment(
      (rows, columns, lines) => _array(
        rows,
        columns ?? '',
        linesAtEnd: lines,
        style: name == 'darray' ? MathStyle.display : MathStyle.text,
      ),
      argument: MathEnvironmentArgument.required,
    ),
  'subarray': MathEnvironment(
    (rows, _, _) => substackTable(rows),
    argument: MathEnvironmentArgument.required,
  ),
  'cases': MathEnvironment((rows, _, _) => _cases(rows, left: '{')),
  'dcases': MathEnvironment(
    (rows, _, _) => _cases(rows, left: '{', style: MathStyle.display),
  ),
  'rcases': MathEnvironment((rows, _, _) => _cases(rows, right: '}')),
  'drcases': MathEnvironment(
    (rows, _, _) => _cases(rows, right: '}', style: MathStyle.display),
  ),
  for (final name in [
    'align',
    'align*',
    'aligned',
    'split',
    'flalign',
    'flalign*',
  ])
    name: MathEnvironment((rows, _, _) => alignedTable(rows)),
  for (final name in ['alignat', 'alignat*', 'alignedat'])
    name: MathEnvironment(
      (rows, _, _) => alignedTable(rows, hasGaps: false),
      argument: MathEnvironmentArgument.required,
    ),
  for (final name in ['gather', 'gather*', 'gathered', 'multline', 'multline*'])
    name: MathEnvironment((rows, _, _) => gatheredTable(rows)),
  for (final name in ['equation', 'equation*', 'math', 'displaymath'])
    name: MathEnvironment((rows, _, _) => _equation(rows)),
  for (final name in ['eqnarray', 'eqnarray*'])
    name: MathEnvironment((rows, _, _) => _array(rows, 'rcl')),
};

/// Equations lined up at their `&` signs.
MathNode alignedTable(List<MathTableRow> rows, {bool hasGaps = true}) {
  final count = rows.fold(0, (count, row) => max(count, row.cells.length));
  return MathTable(
    [
      for (final row in rows)
        MathTableRow(
          [
            for (final (index, cell) in row.cells.indexed)
              // An empty group on the left makes a leading sign a binary
              // operator, as amsmath does.
              if (index.isOdd && cell is MathRow)
                MathRow([const MathRow([]), ...cell.children])
              else
                cell,
          ],
          gapAfter: row.gapAfter,
          tag: row.tag,
        ),
    ],
    columns: [
      for (var index = 0; index < count; index++)
        MathColumn(
          alignment: index.isEven
              ? MathColumnAlignment.right
              : MathColumnAlignment.left,
          gapBefore: hasGaps && index > 0 && index.isEven ? 1 : 0,
          gapAfter: 0,
        ),
    ],
    style: MathStyle.display,
    isLoose: true,
  );
}

/// Centered equations.
MathNode gatheredTable(List<MathTableRow> rows) => MathTable(
  rows,
  columns: const [MathColumn(gapBefore: 0, gapAfter: 0)],
  style: MathStyle.display,
  isLoose: true,
);

/// The small rows of `\substack`.
MathNode substackTable(List<MathTableRow> rows) => MathTable(
  rows,
  columns: const [MathColumn(gapBefore: 0, gapAfter: 0)],
  style: MathStyle.script,
  rowStretch: 0.5,
);

MathNode _equation(List<MathTableRow> rows) => switch (rows) {
  [MathTableRow(cells: [final only], tag: null)] => only,
  _ when rows.any((row) => row.cells.length > 1) => alignedTable(rows),
  _ => gatheredTable(rows),
};

MathNode _matrix(
  List<MathTableRow> rows,
  (String, String)? fences, {
  String? columns,
  int linesAtEnd = 0,
}) {
  final (specs, _) = _columns(columns ?? '');
  final table = MathTable(
    rows,
    columns: specs.isEmpty ? const [MathColumn()] : specs,
    linesAtEnd: linesAtEnd,
  );
  return fences == null
      ? table
      : MathDelimited(table, left: fences.$1, right: fences.$2);
}

MathNode _array(
  List<MathTableRow> rows,
  String columns, {
  int linesAtEnd = 0,
  MathStyle style = MathStyle.text,
}) {
  final (specs, linesAfter) = _columns(columns);
  return MathTable(
    rows,
    columns: specs.isEmpty ? const [MathColumn()] : specs,
    style: style,
    hasOuterGaps: true,
    linesAfter: linesAfter,
    linesAtEnd: linesAtEnd,
  );
}

MathNode _cases(
  List<MathTableRow> rows, {
  String? left,
  String? right,
  MathStyle style = MathStyle.text,
}) => MathDelimited(
  MathTable(
    rows,
    columns: const [
      MathColumn(
        alignment: MathColumnAlignment.left,
        gapBefore: 0,
        gapAfter: 1,
      ),
      MathColumn(
        alignment: MathColumnAlignment.left,
        gapBefore: 0,
        gapAfter: 0,
      ),
    ],
    style: style,
    rowStretch: 1.2,
  ),
  left: left,
  right: right,
);

/// Reads a column argument such as `l|cc`, with the lines after the last one.
(List<MathColumn>, int) _columns(String source) {
  final columns = <MathColumn>[];
  var lines = 0;
  for (final character in source.split('')) {
    final alignment = switch (character) {
      'l' => MathColumnAlignment.left,
      'c' => MathColumnAlignment.center,
      'r' => MathColumnAlignment.right,
      _ => null,
    };
    if (alignment != null) {
      columns.add(MathColumn(alignment: alignment, linesBefore: lines));
      lines = 0;
    } else if (character == '|' || character == ':') {
      lines++;
    }
  }
  return (columns, lines);
}
