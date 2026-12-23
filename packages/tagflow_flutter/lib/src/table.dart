import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart' hide TableCell;
import 'package:tagflow/tagflow.dart'
    show ColumnAlignment, ParagraphBlock, TableBlock, TableCell;
import 'package:tagflow_flutter/src/block_context.dart';
import 'package:tagflow_flutter/src/selection.dart';

/// The built-in table: columns sized to their content between a minimum
/// and a maximum width, header rows bold on a muted background, and a
/// horizontal scroll when the table is wider than the space it has, so
/// wide tables never squeeze their cells on a phone.
///
/// The table, its rows and its cells carry their semantics roles, and
/// header cells the column header role.
Widget buildTable(TagflowBlockContext context, TableBlock table) {
  // A table without columns has nothing to show, and no layout.
  if (table.columns.isEmpty) return const SizedBox.shrink();
  final theme = context.theme;
  final header = themedContext(
    context,
    theme.copyWith(
      paragraphStyle: theme.paragraphStyle.copyWith(
        fontWeight: FontWeight.w600,
      ),
    ),
  );
  return SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: SelectableBlocks(
      child: Table(
        defaultColumnWidth: const MaxColumnWidth(
          FixedColumnWidth(_minCellWidth),
          MinColumnWidth(
            IntrinsicColumnWidth(),
            FixedColumnWidth(_maxCellWidth),
          ),
        ),
        border: TableBorder.all(
          color: theme.tableBorder.color,
          width: theme.tableBorder.width,
        ),
        children: [
          for (final (r, row) in table.rows.indexed)
            TableRow(
              decoration: r < table.headerRows
                  ? BoxDecoration(color: theme.codeBlockBackground)
                  : null,
              children: [
                for (final (c, cell) in row.indexed)
                  _cell(
                    alignment: table.columns[c],
                    isHeader: r < table.headerRows,
                    child: SelectableBlocks(
                      child: _content(
                        r < table.headerRows ? header : context,
                        cell,
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    ),
  );
}

// An empty cell can be selected too, so what is copied keeps its columns.
Widget _content(TagflowBlockContext context, TableCell cell) =>
    switch (cell.children) {
      [] || [ParagraphBlock(spans: [])] => TagflowSelectable(
        text: '',
        child: context.text(const []),
      ),
      final children => context.renderAll(children),
    };

// Narrow enough for a number, wide enough that a sentence wraps at a
// readable measure rather than stretching the table.
const _minCellWidth = 48.0;
const _maxCellWidth = 280.0;

Widget _cell({
  required ColumnAlignment alignment,
  required bool isHeader,
  required Widget child,
}) {
  final padded = Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    child: Align(
      alignment: switch (alignment) {
        ColumnAlignment.start => AlignmentDirectional.topStart,
        ColumnAlignment.center => AlignmentDirectional.topCenter,
        ColumnAlignment.end => AlignmentDirectional.topEnd,
      },
      // The cell's column fills the cell, so its text aligns itself too.
      child: DefaultTextStyle.merge(
        textAlign: switch (alignment) {
          ColumnAlignment.start => TextAlign.start,
          ColumnAlignment.center => TextAlign.center,
          ColumnAlignment.end => TextAlign.end,
        },
        child: child,
      ),
    ),
  );
  return isHeader
      ? Semantics(
          container: true,
          role: SemanticsRole.columnHeader,
          child: padded,
        )
      : padded;
}
