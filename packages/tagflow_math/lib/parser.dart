/// The TeX math parser of tagflow_math, in pure Dart.
///
/// [parseMath] turns source into a sealed tree of [MathNode]s, and
/// [describeMath] reads a tree out in English.
library;

import 'package:tagflow_math/src/ast/nodes.dart';
import 'package:tagflow_math/src/parser/parser.dart';
import 'package:tagflow_math/src/speech/speech.dart';

export 'src/ast/nodes.dart';
export 'src/parser/parser.dart' show maxMathDepth, parseMath;
export 'src/speech/speech.dart' show describeMath;
