library;

import 'dart:io';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';

import 'src/rust/frb_generated.dart';

export 'src/rust/api/lyrics.dart';
export 'src/rust/api/metadata.dart';
export 'src/rust/api/player.dart';
export 'src/rust/api/scanner.dart';
export 'src/rust/api/system.dart';
export 'src/rust/frb_generated.dart' show RustLib, RustLibApi;

bool get isRustCoreInitialized => RustLib.instance.initialized;

Future<void> initRustCore({ExternalLibrary? externalLibrary}) async {
  if (RustLib.instance.initialized) {
    return;
  }
  ExternalLibrary? resolved = externalLibrary;
  if (resolved == null && Platform.isAndroid) {
    try {
      resolved = ExternalLibrary.open('librust_core.so');
    } catch (_) {
      // Fall back to flutter_rust_bridge default discovery if loaded implicitly.
    }
  }
  if (resolved == null && Platform.isWindows) {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    for (final candidate in <String>[
      '$exeDir${Platform.pathSeparator}rust_core.dll',
      'rust_core.dll',
      'packages/rust_core/rust/target/release/rust_core.dll',
      'packages/rust_core/rust/target/debug/rust_core.dll',
      'rust/target/release/rust_core.dll',
      'rust/target/debug/rust_core.dll',
    ]) {
      final file = File(candidate);
      if (file.existsSync()) {
        resolved = ExternalLibrary.open(file.absolute.path);
        break;
      }
    }
  }
  await RustLib.init(externalLibrary: resolved);
}
