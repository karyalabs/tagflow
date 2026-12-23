part of 'typesetter.dart';

/// Layout of accents, lines, braces and arrows.
extension _Accents on Typesetter {
  // Accents (rule 12) --------------------------------------------------------

  /// The accented formula, and the formula without its accent.
  ({MathBox box, MathBox bare}) _accent(MathAccent node, MathSetting setting) {
    final size = setting.size;
    final body = _node(node.body, setting.cramped);
    final skew = body is GlyphBox ? body.skew : 0.0;

    MathBox wide(
      String data,
      double height,
      double dataWidth,
      double dataHeight,
    ) {
      final inset = 2 * skew;
      final width = max(0, body.width - inset).toDouble();
      return _over(
        body,
        OutlineBox(
          data,
          size: size,
          width: width,
          height: height * size,
          depth: 0,
          anchor: OutlineAnchor.fill,
          dataWidth: dataWidth,
          dataHeight: dataHeight,
          color: setting.color,
        ),
        dx: inset,
      );
    }

    MathBox small(MathBox accent) =>
        _accented(body, accent, setting, skew: skew);

    MathBox arrow(MathArrowKind kind) {
      final width = max(body.width, 0.888 * size);
      return _over(body, _stretchedArrow(kind, width, setting));
    }

    // Wide accents come in four shapes, for longer and longer formulas.
    final length = switch (node.body) {
      MathRow(:final children) => children.length,
      MathText(:final text) => text.length,
      _ => 1,
    };
    final step = switch (length) {
      <= 1 => 1,
      <= 3 => 2,
      <= 5 => 3,
      _ => 4,
    };
    final (hatWidth, hatHeight) = const [
      (1062.0, 239.0),
      (2364.0, 300.0),
      (2364.0, 360.0),
      (2364.0, 420.0),
    ][step - 1];
    final (tildeWidth, tildeHeight) = const [
      (600.0, 260.0),
      (1033.0, 286.0),
      (2339.0, 306.0),
      (2340.0, 312.0),
    ][step - 1];

    final box = switch (node.kind) {
      MathAccentKind.hat ||
      MathAccentKind.tilde ||
      MathAccentKind.check ||
      MathAccentKind.bar ||
      MathAccentKind.dot ||
      MathAccentKind.doubleDot ||
      MathAccentKind.breve ||
      MathAccentKind.acute ||
      MathAccentKind.grave ||
      MathAccentKind.ring => small(
        _words(_accentGlyphs[node.kind]!, MathVariant.roman, setting),
      ),
      MathAccentKind.tripleDot => small(_tripleDot(setting)),
      MathAccentKind.vec => small(
        OutlineBox(
          outlines['vec']!,
          size: size,
          width: 0.471 * size,
          height: 0.714 * size,
          depth: 0,
          color: setting.color,
        ),
      ),
      MathAccentKind.wideHat => wide(
        outlines['widehat$step']!,
        const [0.24, 0.3, 0.36, 0.42][step - 1],
        hatWidth,
        hatHeight,
      ),
      MathAccentKind.wideCheck => wide(
        outlines['widecheck$step']!,
        const [0.24, 0.3, 0.36, 0.42][step - 1],
        hatWidth,
        hatHeight,
      ),
      MathAccentKind.wideTilde => wide(
        outlines['tilde$step']!,
        const [0.26, 0.286, 0.306, 0.34][step - 1],
        tildeWidth,
        tildeHeight,
      ),
      MathAccentKind.rightArrow => arrow(MathArrowKind.right),
      MathAccentKind.leftArrow => arrow(MathArrowKind.left),
      MathAccentKind.leftRightArrow => arrow(MathArrowKind.leftRight),
    };
    return (box: box, bare: body);
  }

  static const _accentGlyphs = {
    MathAccentKind.acute: '\u02ca',
    MathAccentKind.grave: '\u02cb',
    MathAccentKind.doubleDot: '\u00a8',
    MathAccentKind.tilde: '\u007e',
    MathAccentKind.bar: '\u02c9',
    MathAccentKind.breve: '\u02d8',
    MathAccentKind.check: '\u02c7',
    MathAccentKind.hat: '\u005e',
    MathAccentKind.dot: '\u02d9',
    MathAccentKind.ring: '\u02da',
  };

  /// Puts [accent], a glyph drawn for the height of an x, over [body].
  MathBox _accented(
    MathBox body,
    MathBox accent,
    MathSetting setting, {
    double skew = 0,
  }) {
    final clearance = min(body.height, setting.xHeight);
    return GroupBox.around([
      PlacedBox(body),
      PlacedBox(
        accent,
        dx: body.width / 2 + skew - accent.width / 2,
        dy: clearance - body.height - accent.depth,
      ),
    ], width: body.width);
  }

  MathBox _tripleDot(MathSetting setting) {
    const glyph = '\u02d9';
    final dot = GlyphBox(
      glyph,
      MathFont.mainRegular,
      MathFont.mainRegular.metricsOf(glyph)!,
      size: setting.size,
      color: setting.color,
      isWord: true,
    );
    final step = 0.23 * setting.size;
    return GroupBox.around([
      for (var index = 0; index < 3; index++) PlacedBox(dot, dx: index * step),
    ]);
  }

  /// Puts [top] on [body], centered if it is wider.
  MathBox _over(MathBox body, MathBox top, {double dx = 0, double gap = 0}) {
    final width = max(body.width, dx + top.width);
    return GroupBox.around([
      PlacedBox(body, dx: (width - body.width) / 2),
      PlacedBox(top, dx: dx, dy: -body.height - gap),
    ], width: width);
  }

  // Lines, frames and strokes (rules 9 and 10) -------------------------------

  MathBox _decoration(
    MathDecorationKind kind,
    MathNode node,
    MathSetting setting,
  ) {
    final size = setting.size;
    final thickness = setting.ruleThickness;
    final color = setting.color;
    switch (kind) {
      case MathDecorationKind.overline:
        final body = _node(node, setting.cramped);
        return GroupBox(
          [
            PlacedBox(body),
            PlacedBox(
              RuleBox(width: body.width, height: thickness, color: color),
              dy: -body.height - 3 * thickness,
            ),
          ],
          width: body.width,
          height: body.height + 5 * thickness,
          depth: body.depth,
        );

      case MathDecorationKind.underline:
        final body = _node(node, setting);
        return GroupBox(
          [
            PlacedBox(body),
            PlacedBox(
              RuleBox(width: body.width, height: thickness, color: color),
              dy: body.depth + 4 * thickness,
            ),
          ],
          width: body.width,
          height: body.height,
          depth: body.depth + 5 * thickness,
        );

      case MathDecorationKind.strikeOut:
        final body = _node(node, setting);
        final height = 0.08 * size;
        return GroupBox.around([
          PlacedBox(body),
          PlacedBox(
            RuleBox(width: body.width, height: height, color: color),
            dy: height / 2 - setting.xHeight / 2,
          ),
        ]);

      case MathDecorationKind.box:
        final body = _node(node, setting.withStyle(MathStyle.display));
        const padding = 0.34;
        final pad = padding * size;
        return GroupBox.around([
          PlacedBox(
            FrameBox(
              width: body.width + 2 * pad,
              height: body.height + pad,
              depth: body.depth + pad,
              thickness: 0.04 * size,
              color: color,
            ),
          ),
          PlacedBox(body, dx: pad),
        ]);

      case MathDecorationKind.cancel ||
          MathDecorationKind.backCancel ||
          MathDecorationKind.crossCancel:
        final body = _node(node, setting);
        // Strokes reach past one symbol above and below, and past a longer
        // formula left and right.
        final isCharacter = _isCharacter(node);
        final padX = isCharacter ? 0.0 : 0.2 * size;
        final padY = isCharacter ? 0.2 * size : 0.0;
        PlacedBox stroke({required bool isRising}) => PlacedBox(
          StrokeBox(
            width: body.width + 2 * padX,
            height: body.height + padY,
            depth: body.depth + padY,
            thickness: 0.046 * size,
            isRising: isRising,
            color: color,
          ),
          dx: -padX,
        );
        return GroupBox(
          [
            PlacedBox(body),
            if (kind != MathDecorationKind.backCancel) stroke(isRising: true),
            if (kind != MathDecorationKind.cancel) stroke(isRising: false),
          ],
          width: body.width,
          height: body.height,
          depth: body.depth,
        );
    }
  }

  // Braces and arrows --------------------------------------------------------

  MathBox _brace(MathBrace node, MathSetting setting) {
    final size = setting.size;
    final body = _node(node.body, setting.withStyle(MathStyle.display));
    final width = max(body.width, 1.6 * size);
    final (names, height) = switch (node.kind) {
      MathBraceKind.overbrace => (
        const ['leftbrace', 'midbrace', 'rightbrace'],
        0.548,
      ),
      MathBraceKind.underbrace => (
        const ['leftbraceunder', 'midbraceunder', 'rightbraceunder'],
        0.548,
      ),
      MathBraceKind.overbracket => (
        const ['leftbracketover', 'rightbracketover'],
        0.44,
      ),
      MathBraceKind.underbracket => (
        const ['leftbracketunder', 'rightbracketunder'],
        0.41,
      ),
    };
    final brace = _stretched(names, width, height, setting);
    final gap = 0.1 * size;
    if (node.kind.isOver) return _over(body, brace, gap: gap);
    return GroupBox.around([
      PlacedBox(body, dx: (width - body.width) / 2),
      PlacedBox(brace, dy: body.depth + gap + brace.height),
    ]);
  }

  MathBox _labeledBrace(
    MathBraceKind kind,
    MathBox brace,
    MathBox label,
    MathSetting setting,
  ) {
    final width = max(brace.width, label.width);
    final gap = 0.2 * setting.size;
    return GroupBox.around([
      PlacedBox(brace, dx: (width - brace.width) / 2),
      PlacedBox(
        label,
        dx: (width - label.width) / 2,
        dy: kind.isOver
            ? -(brace.height + gap + label.depth)
            : brace.depth + gap + label.height,
      ),
    ]);
  }

  MathBox _arrow(MathArrow node, MathSetting setting) {
    final size = setting.size;
    final above = _node(node.above, setting.superscript);
    final below = node.below == null
        ? null
        : _node(node.below!, setting.subscript);
    final padding = setting.superscript.size;
    final least = switch (node.kind) {
      MathArrowKind.right || MathArrowKind.left => 1.469,
      MathArrowKind.doubleRight || MathArrowKind.doubleLeft => 1.526,
      MathArrowKind.leftRight ||
      MathArrowKind.doubleLeftRight ||
      MathArrowKind.rightLeftHarpoons => 1.75,
      MathArrowKind.mapsTo => 1.5,
      MathArrowKind.hookLeft || MathArrowKind.hookRight => 1.08,
      _ => 0.888,
    };
    final width = [
      above.width + padding,
      if (below != null) below.width + padding,
      least * size,
    ].reduce(max);

    final arrow = _stretchedArrow(node.kind, width, setting);
    final axis = setting.axisHeight;
    final gap = 0.111 * size;
    final up =
        axis +
        arrow.height / 2 +
        gap +
        (above.depth > 0.25 * size ? above.depth : 0);
    return GroupBox.around([
      PlacedBox(above, dx: (width - above.width) / 2, dy: -up),
      PlacedBox(arrow, dy: arrow.height / 2 - axis),
      if (below != null)
        PlacedBox(
          below,
          dx: (width - below.width) / 2,
          dy: arrow.height / 2 - axis + gap + below.height,
        ),
    ]);
  }

  MathBox _stretchedArrow(
    MathArrowKind kind,
    double width,
    MathSetting setting,
  ) {
    final (names, height) = switch (kind) {
      MathArrowKind.right => (const ['rightarrow'], 0.522),
      MathArrowKind.left => (const ['leftarrow'], 0.522),
      MathArrowKind.leftRight => (const ['leftarrow', 'rightarrow'], 0.522),
      MathArrowKind.doubleRight => (const ['doublerightarrow'], 0.56),
      MathArrowKind.doubleLeft => (const ['doubleleftarrow'], 0.56),
      MathArrowKind.doubleLeftRight => (
        const ['doubleleftarrow', 'doublerightarrow'],
        0.56,
      ),
      MathArrowKind.mapsTo => (const ['leftmapsto', 'rightarrow'], 0.522),
      MathArrowKind.hookRight => (const ['lefthook', 'rightarrow'], 0.522),
      MathArrowKind.hookLeft => (const ['leftarrow', 'righthook'], 0.522),
      MathArrowKind.rightHarpoonUp => (const ['rightharpoon'], 0.522),
      MathArrowKind.rightHarpoonDown => (const ['rightharpoondown'], 0.522),
      MathArrowKind.leftHarpoonUp => (const ['leftharpoon'], 0.522),
      MathArrowKind.leftHarpoonDown => (const ['leftharpoondown'], 0.522),
      MathArrowKind.rightLeftHarpoons => (
        const ['leftharpoondownplus', 'rightharpoonplus'],
        0.716,
      ),
      MathArrowKind.twoHeadRight => (const ['twoheadrightarrow'], 0.334),
      MathArrowKind.longEqual => (const ['longequal'], 0.334),
    };
    return _stretched(names, width, height, setting);
  }

  /// A shape [width] wide from one, two or three outlines side by side.
  MathBox _stretched(
    List<String> names,
    double width,
    double height,
    MathSetting setting,
  ) {
    final size = setting.size;
    OutlineBox part(
      String name,
      OutlineAnchor anchor, {
      double start = 0,
      double end = 1,
    }) => OutlineBox(
      outlines[name]!,
      size: size,
      width: width,
      height: height * size,
      depth: 0,
      anchor: anchor,
      start: start * width,
      end: end * width,
      color: setting.color,
    );

    // The parts overlap a little, so that no seam shows.
    final parts = switch (names) {
      [final left, final right] => [
        part(left, OutlineAnchor.left, end: 0.502),
        part(right, OutlineAnchor.right, start: 0.498),
      ],
      [final left, final middle, final right] => [
        part(left, OutlineAnchor.left, end: 0.251),
        part(middle, OutlineAnchor.middle, start: 0.25, end: 0.75),
        part(right, OutlineAnchor.right, start: 0.749),
      ],
      [final only] when only.contains('right') => [
        part(only, OutlineAnchor.right),
      ],
      _ => [part(names.first, OutlineAnchor.left)],
    };
    return parts.length == 1
        ? parts.single
        : GroupBox.around([for (final part in parts) PlacedBox(part)]);
  }
}
