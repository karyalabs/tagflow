part of 'typesetter.dart';

/// Layout of scripts and operators.
extension _Scripts on Typesetter {
  // Scripts (rule 18) --------------------------------------------------------

  MathBox _scripts(MathScripts node, MathSetting setting) {
    final MathScripts(:base, :superscript, :subscript) = node;
    switch (base) {
      case MathBrace(:final kind)
          when (kind.isOver ? subscript : superscript) == null:
        final label = kind.isOver
            ? _node(superscript!, setting.superscript)
            : _node(subscript!, setting.subscript);
        return _labeledBrace(kind, _brace(base, setting), label, setting);

      case MathOperator(:final limits)
          when limits == MathLimits.always ||
              (limits == MathLimits.auto && setting.isDisplay):
        if (base is MathBigOperator) {
          final glyph = _bigOperator(base, setting);
          return _limits(
            _onAxis(glyph, setting),
            superscript,
            subscript,
            setting,
            slant: glyph.italic,
          );
        }
        return _limits(_node(base, setting), superscript, subscript, setting);

      case MathAccent(:final body) when _isCharacter(body):
        // The scripts go where they would without the accent.
        final (:box, bare: character) = _accent(base, setting);
        return _withScripts(
          character,
          superscript,
          subscript,
          setting,
          isCharacter: true,
          shown: box,
        );

      case MathBigOperator():
        final glyph = _bigOperator(base, setting);
        return _withScripts(
          glyph,
          superscript,
          subscript,
          setting,
          isCharacter: false,
          shown: _onAxis(glyph, setting),
        );

      default:
        return _withScripts(
          _node(base, setting),
          superscript,
          subscript,
          setting,
          isCharacter: _isCharacter(base),
        );
    }
  }

  /// Puts scripts beside [base]. [shown] is drawn in its place.
  MathBox _withScripts(
    MathBox base,
    MathNode? superscript,
    MathNode? subscript,
    MathSetting setting, {
    required bool isCharacter,
    MathBox? shown,
  }) {
    final parameters = setting.parameters;
    final size = setting.size;
    final xHeight = setting.xHeight;
    final supSetting = setting.superscript;
    final subSetting = setting.subscript;
    final sup = superscript == null ? null : _node(superscript, supSetting);
    final sub = subscript == null ? null : _node(subscript, subSetting);

    // Rule 18a.
    var up = isCharacter
        ? 0.0
        : base.height - supSetting.parameters.supDrop * supSetting.size;
    var down = isCharacter
        ? 0.0
        : base.depth + subSetting.parameters.subDrop * subSetting.size;

    // Rule 18c.
    final leastUp =
        size *
        (setting.isDisplay && !setting.isCramped
            ? parameters.sup1
            : setting.isCramped
            ? parameters.sup3
            : parameters.sup2);
    if (sup != null) {
      up = [up, leastUp, sup.depth + 0.25 * xHeight].reduce(max);
    }
    if (sub != null && sup == null) {
      // Rule 18b.
      down = [
        down,
        parameters.sub1 * size,
        sub.height - 0.8 * xHeight,
      ].reduce(max);
    }
    if (sub != null && sup != null) {
      // Rule 18e: keep the scripts apart.
      down = max(down, parameters.sub2 * size);
      final leastGap = 4 * setting.ruleThickness;
      if (up - sup.depth - (sub.height - down) < leastGap) {
        down = leastGap - (up - sup.depth) + sub.height;
        final lift = 0.8 * xHeight - (up - sup.depth);
        if (lift > 0) {
          up += lift;
          down -= lift;
        }
      }
    }

    // Subscripts tuck under the slant of the base.
    final slant = base.italic;
    final scriptSpace = 0.05 * setting.scale;
    final width = max(
      (sup?.width ?? 0) + scriptSpace,
      (sub?.width ?? 0) + scriptSpace - slant,
    );
    return GroupBox.around([
      PlacedBox(shown ?? base),
      if (sup != null) PlacedBox(sup, dx: base.width, dy: -up),
      if (sub != null) PlacedBox(sub, dx: base.width - slant, dy: down),
    ], width: base.width + max(0, width));
  }

  /// Whether [node] is one symbol, whose scripts keep to the usual heights.
  bool _isCharacter(MathNode node) => switch (node) {
    MathSymbol() => true,
    MathRow(children: [final only]) => _isCharacter(only),
    MathStyledLetters(:final body) ||
    MathColored(:final body) => _isCharacter(body),
    MathText(:final text) => text.length == 1,
    _ => false,
  };

  // Operators (rule 13) ------------------------------------------------------

  MathBox _bigOperator(MathBigOperator node, MathSetting setting) {
    final isLarge = setting.isDisplay && node.name != r'\smallint';
    final font = isLarge ? MathFont.size2Regular : MathFont.size1Regular;
    // The fonts have no closed double and triple integrals.
    final (glyph, oval) = switch (node.glyph) {
      '∯' => (
        '∬',
        isLarge ? ('oiintSize2', 1.472, 0.659) : ('oiintSize1', 0.957, 0.499),
      ),
      '∰' => (
        '∭',
        isLarge ? ('oiiintSize2', 1.98, 0.659) : ('oiiintSize1', 1.304, 0.499),
      ),
      final glyph => (glyph, null),
    };
    final metrics = font.metricsOf(glyph);
    if (metrics == null) {
      return _fallback(glyph, MathVariant.roman, setting);
    }
    final symbol = GlyphBox(
      glyph,
      font,
      metrics,
      size: setting.size,
      color: setting.color,
    );
    if (oval == null) return symbol;
    final (name, width, height) = oval;
    return GroupBox.around([
      PlacedBox(symbol),
      PlacedBox(
        OutlineBox(
          outlines[name]!,
          size: setting.size,
          width: width * setting.size,
          height: height * setting.size,
          depth: 0,
          color: setting.color,
        ),
        dy: isLarge ? 0.08 * setting.size : 0,
      ),
    ], italic: symbol.italic);
  }

  /// Centers an operator on the axis.
  MathBox _onAxis(MathBox box, MathSetting setting) {
    final shift = (box.height - box.depth) / 2 - setting.axisHeight;
    return GroupBox.around([PlacedBox(box, dy: shift)]);
  }

  /// Puts [above] and [below] over and under [base] in script style.
  MathBox _limits(
    MathBox base,
    MathNode? above,
    MathNode? below,
    MathSetting setting, {
    double slant = 0,
  }) {
    final size = setting.size;
    final parameters = setting.parameters;
    final top = above == null ? null : _node(above, setting.superscript);
    final bottom = below == null ? null : _node(below, setting.subscript);

    // Upper limits lean with the operator, lower ones against it.
    final center = base.width / 2;
    final topX = top == null ? 0.0 : center + slant / 2 - top.width / 2;
    final bottomX = bottom == null
        ? 0.0
        : center - slant / 2 - bottom.width / 2;
    final left = min(0, min(topX, bottomX)).toDouble();

    final children = [PlacedBox(base, dx: -left)];
    var height = base.height;
    var depth = base.depth;
    if (top != null) {
      final gap = max(
        FontParameters.bigOpSpacing1 * size,
        FontParameters.bigOpSpacing3 * size - top.depth,
      );
      final shift = base.height + gap + top.depth;
      children.add(PlacedBox(top, dx: topX - left, dy: -shift));
      height = shift + top.height + parameters.bigOpSpacing5 * size;
    }
    if (bottom != null) {
      final gap = max(
        FontParameters.bigOpSpacing2 * size,
        parameters.bigOpSpacing4 * size - bottom.height,
      );
      final shift = base.depth + gap + bottom.height;
      children.add(PlacedBox(bottom, dx: bottomX - left, dy: shift));
      depth = shift + bottom.depth + parameters.bigOpSpacing5 * size;
    }
    return GroupBox(
      children,
      width:
          [
            base.width,
            topX + (top?.width ?? 0),
            bottomX + (bottom?.width ?? 0),
          ].reduce(max) -
          left,
      height: height,
      depth: depth,
    );
  }
}
