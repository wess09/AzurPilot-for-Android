import 'dart:io';

import 'package:flutter/services.dart';

final previewDir = Platform.environment['AP_SHOTS'] ?? '../../build/ui-review';

Future<void> loadPreviewFonts() async {
  Directory(previewDir).createSync(recursive: true);
  final sdk = Platform.environment['FLUTTER_ROOT'];
  final fonts = {
    'MiSans': 'assets/fonts/MiSans/MiSans/MiSans VF.ttf',
    'MiSansLatin': 'assets/fonts/MiSans Latin/MiSans Latin/MiSans Latin VF.ttf',
    if (sdk != null)
      'MaterialIcons':
          '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  };
  for (final entry in fonts.entries) {
    final file = File(entry.value);
    if (!file.existsSync()) continue;
    final loader = FontLoader(entry.key)
      ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    await loader.load();
  }
}
