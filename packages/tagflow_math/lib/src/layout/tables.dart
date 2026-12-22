part of 'typesetter.dart';

/// Layout of fenced groups and tables.
extension _Tables on Typesetter {
  // Delimiters ---------------------------------------------------------------

  MathBox _delimited(MathDelimited node, MathSetting setting) {
    final children = switch (node.body) {
      MathRow(:final children) => children,
      final other => [other],
    };
    // The delimiters grow with everything but the ones in the middle.
    final middles = {
      for (final child in children)
        if (child is MathMiddle && child.delimiter != null) child,
    };
    final items = _spacedItems(
      node.body,
      setting,
      before: MathAtom.open,
      after: MathAtom.close,
    );
    bool isMiddle(_Item item) =>
        item.atom != null &&
        item.source < children.length &&
        middles.contains(children[item.source]);

    var height = 0.0;
    var depth = 0.0;
    for (final item in items) {
      if (isMiddle(item)) continue;
      height = max(height, item.box.height);
      depth = max(depth, item.box.depth);
    }
    MathBox delimiter(String? glyph) => glyph == null
        ? GroupBox.space(nullDelimiterWidth * setting.scale)
        : delimiterAround(glyph, height, depth, setting);

    return GroupBox.row([
      delimiter(node.left),
      for (final item in items)
        if (isMiddle(item))
          delimiter((children[item.source] as MathMiddle).delimiter)
        else
          item.box,
      delimiter(node.right),
    ]);
  }

  // Tables -------------------------------------------------------------------

  MathBox _table(MathTable node, MathSetting setting) {
    final size = setting.size;
    final cellSetting = setting.withStyle(node.style);

    // From \@arstrut in lttab.dtx: a line is 12pt, 70% above the baseline.
    final line = 1.2 * node.rowStretch * size;
    final ruleThickness = 0.04 * size;
    final columns = node.columns;
    MathColumn columnAt(int index) => columns[min(index, columns.length - 1)];

    // Rows from the top, with the baseline of each.
    var y = 0.0;
    final rules = <double>[];
    void addRules(int count) {
      for (var index = 0; index < count; index++) {
        if (index > 0) y += 0.25 * size;
        rules.add(y);
      }
    }

    final widths = <double>[];
    final rows = <({List<MathBox> cells, double baseline})>[];
    for (final (index, row) in node.rows.indexed) {
      addRules(row.linesBefore);
      var height = 0.7 * line;
      var depth = 0.3 * line;
      final cells = [for (final cell in row.cells) _node(cell, cellSetting)];
      for (final (column, cell) in cells.indexed) {
        height = max(height, cell.height);
        depth = max(depth, cell.depth);
        if (column == widths.length) {
          widths.add(cell.width);
        } else {
          widths[column] = max(widths[column], cell.width);
        }
      }
      var gap = (row.gapAfter?.ems ?? 0) * setting.scale;
      if (gap > 0) {
        depth = max(depth, gap + 0.3 * line);
        gap = 0;
      }
      if (node.isLoose && index < node.rows.length - 1) depth += 0.3 * size;
      rows.add((cells: cells, baseline: y + height));
      y += height + depth + gap;
    }
    addRules(node.linesAtEnd);
    final total = y;

    // Columns from the left, with the vertical lines between them.
    final starts = <double>[];
    final lines = <double>[];
    var x = 0.0;
    void addLines(int count) {
      for (var index = 0; index < count; index++) {
        if (index > 0) x += 0.2 * size;
        lines.add(x);
      }
    }

    for (final (index, width) in widths.indexed) {
      final column = columnAt(index);
      if (index < columns.length) addLines(column.linesBefore);
      if (index > 0 || node.hasOuterGaps) x += column.gapBefore * size;
      starts.add(x);
      x += width;
      if (index < widths.length - 1 || node.hasOuterGaps) {
        x += column.gapAfter * size;
      }
    }
    addLines(node.linesAfter);
    final width = x;

    // The middle of the table goes on the axis.
    final top = -(total / 2 + setting.axisHeight);
    final children = <PlacedBox>[];
    for (final row in rows) {
      for (final (index, cell) in row.cells.indexed) {
        final free = widths[index] - cell.width;
        children.add(
          PlacedBox(
            cell,
            dx:
                starts[index] +
                switch (columnAt(index).alignment) {
                  MathColumnAlignment.left => 0,
                  MathColumnAlignment.center => free / 2,
                  MathColumnAlignment.right => free,
                },
            dy: top + row.baseline,
          ),
        );
      }
    }
    for (final rule in rules) {
      children.add(
        PlacedBox(
          RuleBox(width: width, height: ruleThickness, color: setting.color),
          dy: top + rule + ruleThickness / 2,
        ),
      );
    }
    for (final line in lines) {
      children.add(
        PlacedBox(
          RuleBox(width: ruleThickness, height: total, color: setting.color),
          dx: line - ruleThickness / 2,
          dy: top + total,
        ),
      );
    }

    // Equation tags line up on the right.
    final tags = [
      for (final row in node.rows)
        if (row.tag case final tag?)
          _node(tag, setting.withStyle(MathStyle.text))
        else
          null,
    ];
    final tagWidth = tags.nonNulls.fold<double>(
      0,
      (w, tag) => max(w, tag.width),
    );
    final tagEnd = width + Typesetter._tagGap * size + tagWidth;
    for (final (index, tag) in tags.indexed) {
      if (tag == null) continue;
      children.add(
        PlacedBox(tag, dx: tagEnd - tag.width, dy: top + rows[index].baseline),
      );
    }
    return GroupBox(
      children,
      width: tagWidth > 0 ? tagEnd : width,
      height: -top,
      depth: top + total,
    );
  }
}
