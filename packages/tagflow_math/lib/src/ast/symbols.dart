import 'package:tagflow_math/src/ast/nodes.dart';

/// How a symbol of the generated table is drawn and spaced.
final class SymbolEntry {
  /// An entry drawn as [glyph].
  const SymbolEntry(this.glyph, this.atom, this.face);

  /// The character to draw.
  final String glyph;

  /// The class.
  final MathAtom atom;

  /// The font family.
  final MathFace face;

  /// The node for this entry, written as [name].
  MathSymbol toNode(String name) => MathSymbol(glyph, atom, face, name: name);
}
