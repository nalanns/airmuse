import 'dart:js_interop';

import 'sounds.dart';

@JS('airMuseSounds')
external _PageSounds? get _pageSounds;

extension type _PageSounds(JSObject _) implements JSObject {
  external void unlock();
  external void play(int midi, double seconds, double delay);
  external void wrong();
}

class PlatformSounds implements Sounds {
  @override
  void unlock() => _pageSounds?.unlock();

  @override
  void play(int midi, double seconds, [double delay = 0]) =>
      _pageSounds?.play(midi, seconds, delay);

  @override
  void wrong() => _pageSounds?.wrong();
}
