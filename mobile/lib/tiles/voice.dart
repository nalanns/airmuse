import 'dart:typed_data';

import 'voice_silent.dart' if (dart.library.js_interop) 'voice_web.dart' as platform;

abstract class Voice {
  factory Voice() = platform.PlatformVoice;

  bool get available;
  Future<void> start(void Function() onLimit);
  Future<Uint8List> finish();
  void cancel();
}
