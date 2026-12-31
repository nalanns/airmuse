import 'sounds.dart';

class PlatformSounds implements Sounds {
  @override
  void unlock() {}

  @override
  void play(int midi, double seconds, [double delay = 0]) {}

  @override
  void wrong() {}
}
