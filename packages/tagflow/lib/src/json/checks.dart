import 'package:kiso/kiso.dart';
import 'package:meta/meta.dart';

/// How deeply JSON may nest, far past what a document needs. A block inside
/// a block is two levels.
const _maxNesting = 512;

/// Rejects JSON from outside that breaks what works on it later: values that
/// nest so deeply that walking them overflows the stack, and numbers such as
/// `1e999`, which decode to infinity and cannot be encoded again.
///
/// This check does not recurse itself.
@internal
void checkJson(Object? json, {String path = ''}) {
  final open = [(json, 1)];
  while (open.isNotEmpty) {
    final (value, depth) = open.removeLast();
    final children = switch (value) {
      List<Object?>() => value,
      Map<Object?, Object?>() => value.values,
      _ => const <Object?>[],
    };
    if (depth > _maxNesting) {
      throw DecodeException('nested too deeply', path: path);
    }
    for (final child in children) {
      if (child is List || child is Map) open.add((child, depth + 1));
      if (child is double && !child.isFinite) {
        throw DecodeException('expected finite numbers', path: path);
      }
    }
  }
}
