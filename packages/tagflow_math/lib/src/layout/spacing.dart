import 'package:tagflow_math/src/ast/nodes.dart';

/// The space between two neighbouring atoms in mu, from the table on page
/// 170 of The TeXbook. Scripts keep only the space around operators.
int spaceBetween(MathAtom left, MathAtom right, {required bool isTight}) {
  final space = _spaces[left.index][right.index];
  return isTight && !_isKeptInScripts(left, right) ? 0 : space;
}

/// Whether a binary operator after [previous] stands for a sign, as in `(-1`.
bool isSignAfter(MathAtom? previous) => switch (previous) {
  null ||
  MathAtom.bin ||
  MathAtom.open ||
  MathAtom.rel ||
  MathAtom.op ||
  MathAtom.punct => true,
  MathAtom.ord || MathAtom.close || MathAtom.inner => false,
};

/// Whether a binary operator before [next] has nothing to work on.
bool isSignBefore(MathAtom? next) => switch (next) {
  null || MathAtom.rel || MathAtom.close || MathAtom.punct => true,
  _ => false,
};

bool _isKeptInScripts(MathAtom left, MathAtom right) =>
    (right == MathAtom.op &&
        (left == MathAtom.ord ||
            left == MathAtom.op ||
            left == MathAtom.close ||
            left == MathAtom.inner)) ||
    (left == MathAtom.op && right == MathAtom.ord);

// Columns and rows in the order of MathAtom: ord, op, bin, rel, open, close,
// punct, inner.
const _spaces = [
  [0, 3, 4, 5, 0, 0, 0, 3],
  [3, 3, 0, 5, 0, 0, 0, 3],
  [4, 4, 0, 0, 4, 0, 0, 4],
  [5, 5, 0, 0, 5, 0, 0, 5],
  [0, 0, 0, 0, 0, 0, 0, 0],
  [0, 3, 4, 5, 0, 0, 0, 3],
  [3, 3, 0, 5, 3, 3, 3, 3],
  [3, 3, 4, 5, 3, 0, 3, 3],
];
