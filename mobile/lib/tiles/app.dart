import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'game_page.dart';
import 'level.dart';
import 'pages.dart';
import 'room.dart';
import 'round.dart';
import 'sounds.dart';

class TilesApp extends StatelessWidget {
  const TilesApp({super.key, required this.room, required this.sounds, this.code});

  final TileRoom room;
  final Sounds sounds;
  final String? code;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'AirMuse Tiles',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    home: _Home(room: room, sounds: sounds, code: code),
  );
}

class _Home extends StatefulWidget {
  const _Home({required this.room, required this.sounds, this.code});

  final TileRoom room;
  final Sounds sounds;
  final String? code;

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  bool _ready = false;
  bool _playing = false;
  int _game = 0;
  String? _name;
  Level? _level;
  TileRound? _last;

  @override
  void initState() {
    super.initState();
    widget.room.addListener(_follow);
    _start();
  }

  Future<void> _start() async {
    final name = await widget.room.start(widget.code);
    if (!mounted) return;
    setState(() {
      _name = name;
      _ready = true;
    });
  }

  void _follow() {
    if (!mounted) return;
    setState(() {
      if (_level == widget.room.level) return;
      _level = widget.room.level;
      _playing = false;
      _last = null;
    });
  }

  @override
  void dispose() {
    widget.room.removeListener(_follow);
    super.dispose();
  }

  void _play() {
    widget.sounds.unlock();
    setState(() {
      _game++;
      _playing = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    if (!_ready) return const Scaffold();
    if (!room.joined) return JoinPage(room: room, name: _name);
    if (_playing) {
      return GamePage(
        key: ValueKey(_game),
        room: room,
        sounds: widget.sounds,
        onEnd: (round) => setState(() {
          _playing = false;
          _last = round;
        }),
      );
    }
    final last = _last;
    if (last != null) return ResultPage(room: room, round: last, onPlay: _play);
    return LobbyPage(room: room, onPlay: _play);
  }
}
