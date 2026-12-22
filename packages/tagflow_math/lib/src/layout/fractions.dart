part of 'typesetter.dart';

/// Layout of fractions, binomials and radicals.
extension _Fractions on Typesetter {
  // Fractions (rule 15) ------------------------------------------------------

  MathBox _fraction(MathFraction node, MathSetting outer) {
    final setting = node.style == null
        ? outer
        : outer.withStyle(node.style!, isCramped: outer.isCramped);
    final parameters = setting.parameters;
    final size = setting.size;
    final isDisplay = setting.isDisplay;

    var top = _node(node.numerator, setting.numerator);
    if (node.isContinued) {
      top = GroupBox(
        [PlacedBox(top)],
        width: top.width,
        height: max(top.height, 0.85 * size),
        depth: max(top.depth, 0.35 * size),
      );
    }
    final bottom = _node(node.denominator, setting.denominator);

    final thickness = setting.ruleThickness;
    var topShift =
        size *
        (isDisplay
            ? parameters.num1
            : node.hasBar
            ? parameters.num2
            : parameters.num3);
    var bottomShift =
        size * (isDisplay ? parameters.denom1 : parameters.denom2);
    if (node.hasBar) {
      final clearance = isDisplay ? 3 * thickness : thickness;
      final barTop = setting.axisHeight + thickness / 2;
      final barBottom = setting.axisHeight - thickness / 2;
      topShift = max(topShift, barTop + clearance + top.depth);
      bottomShift = max(bottomShift, clearance + bottom.height - barBottom);
    } else {
      final clearance = (isDisplay ? 7 : 3) * thickness;
      final gap = topShift - top.depth - (bottom.height - bottomShift);
      final missing = max(0, clearance - gap) / 2;
      topShift += missing;
      bottomShift += missing;
    }

    final delimiterSize =
        size * (isDisplay ? parameters.delim1 : parameters.delim2);
    MathBox delimiter(String? glyph) => glyph == null
        ? GroupBox.space(nullDelimiterWidth * setting.scale)
        : delimiterOfHeight(glyph, delimiterSize, setting);
    final left = delimiter(node.left);
    final right = node.isContinued
        ? const GroupBox.space(0)
        : delimiter(node.right);

    final width = max(top.width, bottom.width);
    final x = left.width;
    return GroupBox.around([
      PlacedBox(left),
      PlacedBox(top, dx: x + (width - top.width) / 2, dy: -topShift),
      if (node.hasBar)
        PlacedBox(
          RuleBox(width: width, height: thickness, color: setting.color),
          dx: x,
          dy: thickness / 2 - setting.axisHeight,
        ),
      PlacedBox(bottom, dx: x + (width - bottom.width) / 2, dy: bottomShift),
      PlacedBox(right, dx: x + width),
    ]);
  }

  // Radicals (rule 11) -------------------------------------------------------

  MathBox _radical(MathRadical node, MathSetting setting) {
    final body = _node(node.body, setting.cramped);
    final bodyHeight = body.height + body.depth == 0
        ? setting.xHeight
        : body.height;
    final thickness = setting.ruleThickness;
    final least =
        thickness + (setting.isDisplay ? setting.xHeight : thickness) / 4;
    final radical = radicalOfHeight(
      bodyHeight + body.depth + least + thickness,
      body.width,
      setting,
    );

    // Center the formula in what the sign leaves free.
    final free =
        radical.box.height - radical.ruleThickness - bodyHeight - body.depth;
    final clearance = max(least, (least + free) / 2);
    final top = bodyHeight + clearance + radical.ruleThickness;
    final root = GroupBox(
      [
        PlacedBox(radical.box, dy: radical.box.height - top),
        PlacedBox(body, dx: radical.advance),
      ],
      width: radical.box.width,
      height: top + radical.ruleThickness,
      depth: max(body.depth, radical.box.height - top),
    );
    if (node.index == null) return root;

    // From \r@@t in LaTeX: the index sits 60% up, 5mu in, and overlaps the
    // sign by 10mu.
    final index = _node(node.index!, setting.withStyle(MathStyle.scriptScript));
    final mu = setting.size / 18;
    final x = max(0, index.width - 5 * mu).toDouble();
    return GroupBox.around([
      PlacedBox(
        index,
        dx: x == 0 ? 5 * mu : x + 10 * mu - index.width,
        dy: -0.6 * (root.height - root.depth),
      ),
      PlacedBox(root, dx: x),
    ]);
  }
}
