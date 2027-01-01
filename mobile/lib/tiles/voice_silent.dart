import 'dart:typed_data';

import 'voice.dart';

class PlatformVoice implements Voice {
  @override
  bool get available => false;

  @override
  Future<void> start(void Function() onLimit) async {}

  @override
  Future<Uint8List> finish() async => Uint8List(0);

  @override
  void cancel() {}
}
