/// LaTeX math for Flutter, typeset natively.
///
/// Typeset the math in tagflow documents with [tagflowMath]. Show a single
/// formula with [TagflowMath], or put one in a sentence with
/// [TagflowMath.span]. The parser and its syntax tree are in
/// `package:tagflow_math/parser.dart`.
library;

import 'package:tagflow_math/src/registry.dart';
import 'package:tagflow_math/src/render/tagflow_math.dart';

export 'src/registry.dart';
export 'src/render/tagflow_math.dart' show TagflowMath;
