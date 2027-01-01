import 'dart:js_interop';
import 'dart:typed_data';

import 'voice.dart';

@JS('airMuseVoice')
external _PageVoice? get _pageVoice;

extension type _PageVoice(JSObject _) implements JSObject {
  external bool available();
  external JSPromise<JSAny?> start(JSFunction onLimit);
  external JSPromise<JSUint8Array> finish();
  external void cancel();
}

class PlatformVoice implements Voice {
  @override
  bool get available => _pageVoice?.available() ?? false;

  @override
  Future<void> start(void Function() onLimit) => _pageVoice!.start(onLimit.toJS).toDart;

  @override
  Future<Uint8List> finish() async => (await _pageVoice!.finish().toDart).toDart;

  @override
  void cancel() => _pageVoice?.cancel();
}
