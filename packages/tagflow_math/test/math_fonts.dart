import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the bundled fonts, which tests do not do on their own.
Future<void> loadMathFonts() async {
  for (final file in Directory('lib/fonts').listSync().whereType<File>()) {
    final name = file.uri.pathSegments.last;
    if (!name.endsWith('.ttf')) continue;
    final loader = FontLoader('packages/tagflow_math/${name.split('.').first}')
      ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    await loader.load();
  }
}
