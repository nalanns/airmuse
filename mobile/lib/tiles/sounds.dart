import 'sounds_silent.dart' if (dart.library.js_interop) 'sounds_web.dart' as platform;

abstract class Sounds {
  factory Sounds() = platform.PlatformSounds;

  void unlock();
  void play(int midi, double seconds, [double delay = 0]);
  void wrong();
}
