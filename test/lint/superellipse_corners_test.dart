import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'lib/ enforces superellipse corners (Squircle) and forbids circular corner APIs and Material Icons',
    () {
      final libDir = Directory('lib');
      expect(libDir.existsSync(), isTrue);

      final forbiddenPatterns = <String, RegExp>{
        'RoundedRectangleBorder': RegExp(r'\bRoundedRectangleBorder\b'),
        'ClipRRect': RegExp(r'\bClipRRect\b'),
        'StadiumBorder': RegExp(r'\bStadiumBorder\b'),
        'drawRRect': RegExp(r'\bdrawRRect\b'),
        'Material Icons.*': RegExp(r'\bIcons\.[a-zA-Z0-9_]+'),
      };

      final violations = <String>[];

      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) {
          continue;
        }
        final content = entity.readAsStringSync();
        for (final entry in forbiddenPatterns.entries) {
          if (entry.value.hasMatch(content)) {
            violations.add('${entity.path}: forbidden ${entry.key}');
          }
        }
      }

      expect(
        violations,
        isEmpty,
        reason:
            'All corners in lib/ must use RoundedSuperellipseBorder / ClipRSuperellipse / drawRSuperellipse, '
            'and all icons must use AppGlyphs:\n${violations.join('\n')}',
      );
    },
  );
}
