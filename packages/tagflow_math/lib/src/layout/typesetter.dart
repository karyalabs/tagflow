import 'dart:math';

import 'package:tagflow_math/src/ast/letters.dart';
import 'package:tagflow_math/src/ast/nodes.dart';
import 'package:tagflow_math/src/layout/box.dart';
import 'package:tagflow_math/src/layout/delimiters.dart';
import 'package:tagflow_math/src/layout/metrics.dart';
import 'package:tagflow_math/src/layout/outlines.g.dart';
import 'package:tagflow_math/src/layout/setting.dart';
import 'package:tagflow_math/src/layout/spacing.dart';

part 'accents.dart';
part 'fractions.dart';
part 'scripts.dart';
part 'tables.dart';

/// Measures characters that no bundled font has, in ems.
typedef MeasureText = double Function(String text, MathVariant variant);

/// A part of a formula in running text that a line does not break in.
typedef MathPiece = ({MathBox box, MathNode source});

/// Lays out formulas with the rules of appendix G of The TeXbook.
///
/// Rule numbers in the comments are from there. Where KaTeX departs from TeX,
/// this follows KaTeX, so that the two look the same.
final class Typesetter {
  /// A typesetter that measures characters outside the bundled fonts with
  /// [measureText].
  const Typesetter({required this.measureText});

  /// Measures characters that no bundled font has.
  final MeasureText measureText;

  /// The layout of [node] on a line of its own, or in running text.
  MathBox layout(MathNode node, {required bool isDisplay}) =>
      _node(node, MathSetting(isDisplay ? MathStyle.display : MathStyle.text));

  /// The layout of [node] in running text, in pieces that lines may break
  /// between. As in TeX, those end with a relation or a binary operator.
  List<MathPiece> layoutPieces(MathNode node) {
    const setting = MathSetting(MathStyle.text);
    if (node is! MathRow) return [(box: _node(node, setting), source: node)];

    final items = _spacedItems(node, setting);
    final pieces = <MathPiece>[];
    var start = 0;
    void endPiece(int end) {
      final from = items[start].source;
      final to = end < items.length ? items[end].source : node.children.length;
      pieces.add((
        box: GroupBox.row([
          for (final item in items.sublist(start, end)) item.box,
        ]),
        source: MathRow(node.children.sublist(from, to)),
      ));
      start = end;
    }

    var width = 0.0;
    var rest = items.fold<double>(0, (sum, item) => sum + item.box.width);
    _Item? last;
    for (final (index, item) in items.indexed) {
      if (item.atom != null) {
        final canBreak =
            (last?.atom == MathAtom.rel || last?.atom == MathAtom.bin) &&
            last?.source != item.source;
        if (canBreak && width >= _leastPiece && rest >= _leastPiece) {
          endPiece(index);
          width = 0;
        }
        last = item;
      }
      width += item.box.width;
      rest -= item.box.width;
    }
    if (items.isNotEmpty) endPiece(items.length);
    return pieces;
  }

  /// Anything shorter stays on one line, so that `x > 0` is never split.
  static const _leastPiece = 4.0;

  // Rows ---------------------------------------------------------------------

  MathBox _row(
    MathNode node,
    MathSetting setting, {
    MathAtom? before,
    MathAtom? after,
  }) {
    final items = _spacedItems(node, setting, before: before, after: after);
    return items.length == 1
        ? items.single.box
        : GroupBox.row([for (final item in items) item.box]);
  }

  /// The boxes of a row with the space between atoms as items of its own.
  List<_Item> _spacedItems(
    MathNode node,
    MathSetting setting, {
    MathAtom? before,
    MathAtom? after,
  }) {
    final items = <_Item>[];
    final children = node is MathRow ? node.children : [node];
    for (final (index, child) in children.indexed) {
      _collect(child, setting, index, items);
    }

    // A binary operator with nothing on one side is an ordinary symbol.
    var previous = _Item(const GroupBox.space(0), before, setting, 0);
    for (final item in items) {
      if (item.atom == null) continue;
      if (item.atom == MathAtom.bin && isSignAfter(previous.atom)) {
        item.atom = MathAtom.ord;
      } else if (previous.atom == MathAtom.bin && isSignBefore(item.atom)) {
        previous.atom = MathAtom.ord;
      }
      previous = item;
    }
    if (previous.atom == MathAtom.bin && isSignBefore(after)) {
      previous.atom = MathAtom.ord;
    }

    final spaced = <_Item>[];
    var left = before;
    for (final item in items) {
      final right = item.atom;
      if (right != null) {
        final space = left == null
            ? 0
            : spaceBetween(left, right, isTight: item.setting.isTight);
        if (space > 0) {
          spaced.add(
            _Item(
              GroupBox.space(space * setting.mu),
              null,
              setting,
              item.source,
            ),
          );
        }
        left = right;
      }
      spaced.add(item);
    }
    if (left != null && after != null) {
      final space = spaceBetween(left, after, isTight: setting.isTight);
      if (space > 0) {
        spaced.add(
          _Item(
            GroupBox.space(space * setting.mu),
            null,
            setting,
            children.length,
          ),
        );
      }
    }
    return spaced;
  }

  void _collect(
    MathNode node,
    MathSetting setting,
    int source,
    List<_Item> items,
  ) {
    // Colors, styles and sizes do not group: the atoms inside are spaced
    // like their neighbours outside.
    final inner = switch (node) {
      MathColored(:final argb, :final body) => (
        body,
        setting.copyWith(color: argb),
      ),
      MathStyled(:final style, :final body) => (body, setting.withStyle(style)),
      MathScaled(:final scale, :final body) => (
        body,
        setting.copyWith(scale: scale),
      ),
      _ => null,
    };
    if (inner == null) {
      items.add(_Item(_node(node, setting), _atomOf(node), setting, source));
      return;
    }
    final (body, innerSetting) = inner;
    if (body is MathRow) {
      for (final child in body.children) {
        _collect(child, innerSetting, source, items);
      }
    } else {
      _collect(body, innerSetting, source, items);
    }
  }

  static MathAtom? _atomOf(MathNode node) => switch (node) {
    MathSymbol(:final atom) ||
    MathStack(:final atom) ||
    MathSizedDelimiter(:final atom) ||
    MathClassed(:final atom) => atom,
    MathSpace() => null,
    MathOperator() => MathAtom.op,
    MathArrow() => MathAtom.rel,
    MathDelimited() || MathBrace() => MathAtom.inner,
    MathScripts(:final base) => _atomOf(base) ?? MathAtom.ord,
    MathNegated(:final body) ||
    MathPhantom(:final body) ||
    MathColored(:final body) ||
    MathStyled(:final body) ||
    MathScaled(:final body) => _atomOf(body),
    MathStyledLetters(body: MathSymbol(:final atom)) => atom,
    MathRow() ||
    MathText() ||
    MathFraction() ||
    MathRadical() ||
    MathAccent() ||
    MathDecoration() ||
    MathMiddle() ||
    MathTable() ||
    MathStyledLetters() ||
    MathTagged() ||
    MathError() => MathAtom.ord,
  };

  // Nodes --------------------------------------------------------------------

  MathBox _node(MathNode node, MathSetting setting) => switch (node) {
    MathRow() ||
    MathColored() ||
    MathStyled() ||
    MathScaled() => _row(node, setting),
    MathSymbol() => _symbol(node, setting),
    MathText(:final text, :final variant) => _words(text, variant, setting),
    MathSpace(:final width, :final displayWidth) => GroupBox.space(
      _length(setting.isDisplay ? displayWidth ?? width : width, setting),
    ),
    MathFraction() => _fraction(node, setting),
    MathRadical() => _radical(node, setting),
    MathScripts() => _scripts(node, setting),
    MathBigOperator() => _onAxis(_bigOperator(node, setting), setting),
    MathFunction(:final body) => _row(body, setting),
    MathAccent() => _accent(node, setting).box,
    MathDecoration(:final kind, :final body) => _decoration(
      kind,
      body,
      setting,
    ),
    MathBrace() => _brace(node, setting),
    MathStack(:final base, :final above, :final below) => _limits(
      _row(base, setting),
      above,
      below,
      setting,
    ),
    MathArrow() => _arrow(node, setting),
    MathDelimited() => _delimited(node, setting),
    MathMiddle(:final delimiter) =>
      delimiter == null
          ? const GroupBox.space(0)
          : delimiterOfHeight(delimiter, 0, setting),
    MathSizedDelimiter(:final delimiter, :final size) =>
      delimiter == null
          ? const GroupBox.space(0)
          : sizedDelimiter(delimiter, size, setting),
    MathTable() => _table(node, setting),
    MathStyledLetters(:final variant, :final body) => _row(
      body,
      setting.copyWith(variant: variant),
    ),
    MathClassed(:final body) => _row(body, setting),
    MathNegated(:final body) => _negated(_node(body, setting), setting),
    MathPhantom(:final kind, :final body) => _phantom(
      kind,
      _node(body, setting),
    ),
    MathTagged(:final body, :final tag) => GroupBox.row([
      _node(body, setting),
      GroupBox.space(_tagGap * setting.size),
      _node(tag, setting.withStyle(MathStyle.text)),
    ]),
    MathError(:final source) => _words(
      source.length > _maxErrorLength
          ? '${source.substring(0, _maxErrorLength)}…'
          : source,
      MathVariant.monospace,
      setting,
    ),
  };

  static const _tagGap = 2.0;
  static const _maxErrorLength = 120;

  // Symbols and words --------------------------------------------------------

  MathBox _symbol(MathSymbol symbol, MathSetting setting) {
    final MathSymbol(:glyph, :atom, :face) = symbol;
    final variant = setting.variant;
    final fonts = [
      if (variant != null &&
          (atom == MathAtom.ord || variant == MathVariant.boldSymbol))
        ..._variantFonts(variant, face),
      switch (face) {
        MathFace.italic => MathFont.mathItalic,
        MathFace.main => MathFont.mainRegular,
        MathFace.ams => MathFont.amsRegular,
      },
      MathFont.mainRegular,
    ];
    for (final font in fonts) {
      if (font.metricsOf(glyph) case final metrics?) {
        final box = GlyphBox(
          glyph,
          font,
          metrics,
          size: setting.size,
          color: setting.color,
          isWord: font == MathFont.mainItalic,
        );
        if (glyph != '⋮') return box;
        // As in LaTeX, the dots have space above to set table rows apart.
        return GroupBox(
          [PlacedBox(box)],
          width: box.width,
          height: 1.5 * setting.size,
          depth: box.depth,
        );
      }
    }
    return _fallback(glyph, variant ?? MathVariant.roman, setting);
  }

  static List<MathFont> _variantFonts(MathVariant variant, MathFace face) =>
      switch (variant) {
        MathVariant.normal => const [],
        MathVariant.roman => const [MathFont.mainRegular],
        MathVariant.bold => const [MathFont.mainBold],
        MathVariant.italic => const [MathFont.mainItalic],
        MathVariant.boldSymbol =>
          face == MathFace.italic
              ? const [MathFont.mathBoldItalic, MathFont.mainBold]
              : const [MathFont.mainBold],
        MathVariant.blackboard => const [MathFont.amsRegular],
        MathVariant.calligraphic => const [MathFont.caligraphicRegular],
        MathVariant.fraktur => const [MathFont.frakturRegular],
        MathVariant.script => const [MathFont.scriptRegular],
        MathVariant.sansSerif => const [MathFont.sansSerifRegular],
        MathVariant.monospace => const [MathFont.typewriterRegular],
      };

  MathBox _fallback(String text, MathVariant variant, MathSetting setting) =>
      FallbackTextBox(
        text,
        variant: variant,
        size: setting.size,
        width: measureText(text, variant) * setting.size,
        color: setting.color,
      );

  /// Letters set as words, without the spacing of math.
  MathBox _words(String text, MathVariant variant, MathSetting setting) {
    final fonts = [
      ..._variantFonts(variant, MathFace.main),
      MathFont.mainRegular,
    ];
    MathBox? glyphBox(String glyph) {
      for (final font in fonts) {
        if (font.metricsOf(glyph) case final metrics?) {
          return GlyphBox(
            glyph,
            font,
            metrics,
            size: setting.size,
            color: setting.color,
            isWord: true,
          );
        }
      }
      if (accentedLetters[glyph] case (:final base, :final accent)?) {
        return _accented(
          glyphBox(base)!,
          glyphBox(_Accents._accentGlyphs[accent]!)!,
          setting,
        );
      }
      return null;
    }

    final boxes = <MathBox>[];
    final missing = StringBuffer();
    void flush() {
      if (missing.isEmpty) return;
      boxes.add(_fallback('$missing', variant, setting));
      missing.clear();
    }

    for (final rune in text.runes) {
      final glyph = switch (rune) {
        0x09 || 0x0A || 0x0D || 0x20 => '\u00a0',
        _ => String.fromCharCode(rune),
      };
      if (glyphBox(glyph) case final box?) {
        flush();
        boxes.add(box);
      } else {
        missing.write(glyph);
      }
    }
    flush();
    return boxes.length == 1 ? boxes.single : GroupBox.row(boxes);
  }

  MathBox _negated(MathBox body, MathSetting setting) {
    const glyph = '\ue020';
    const font = MathFont.mainRegular;
    final slash = GlyphBox(
      glyph,
      font,
      font.metricsOf(glyph)!,
      size: setting.size,
      color: setting.color,
    );
    // The slash is drawn for the width of an equals sign.
    const slashWidth = 0.778;
    return GroupBox.around([
      PlacedBox(body),
      PlacedBox(slash, dx: (body.width - slashWidth * setting.size) / 2),
    ], width: body.width);
  }

  static MathBox _phantom(MathPhantomKind kind, MathBox body) => GroupBox(
    const [],
    width: kind == MathPhantomKind.vertical ? 0 : body.width,
    height: kind == MathPhantomKind.horizontal ? 0 : body.height,
    depth: kind == MathPhantomKind.horizontal ? 0 : body.depth,
  );

  static double _length(MathLength length, MathSetting setting) =>
      length.unit == MathUnit.mu
      ? length.value * setting.mu
      : length.ems * setting.scale;
}

/// A box of a row with its class, or null for a space.
final class _Item {
  _Item(this.box, this.atom, this.setting, this.source);

  final MathBox box;
  final MathSetting setting;

  /// Which child of the row it comes from.
  final int source;

  MathAtom? atom;
}
