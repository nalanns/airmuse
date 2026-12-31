import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'game_page.dart';
import 'level.dart';
import 'pages.dart';
import 'room.dart';
import 'round.dart';
import 'songs.dart';
import 'sounds.dart';

class TilesApp extends StatelessWidget {
  const TilesApp({
    super.key,
    required this.room,
    required this.sounds,
    this.songs = fetchSongs,
    this.code,
  });

  final TileRoom room;
  final Sounds sounds;
  final Future<List<TileSong>> Function() songs;
  final String? code;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'AirMuse Tiles',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    home: _Home(room: room, sounds: sounds, songs: songs, code: code),
  );
}

class _Home extends StatefulWidget {
  const _Home({required this.room, required this.sounds, required this.songs, this.code});

  final TileRoom room;
  final Sounds sounds;
  final Future<List<TileSong>> Function() songs;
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
  late bool _inRoom = widget.code != null;
  late final _best = BestScores(widget.room.storage);
  List<TileSong>? _songs;
  bool _failed = false;
  TileSong? _song;

  @override
  void initState() {
    super.initState();
    widget.room.addListener(_follow);
    _start();
  }

  Future<void> _start() async {
    await _best.load();
    final code = widget.code;
    final name = code == null ? null : await widget.room.start(code);
    if (!mounted) return;
    setState(() {
      _name = name;
      _ready = true;
    });
    if (code == null) await _loadSongs();
  }

  Future<void> _loadSongs() async {
    setState(() => _failed = false);
    try {
      final songs = await widget.songs();
      if (mounted) setState(() => _songs = songs);
    } on Exception {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _pick(TileSong song) {
    _song = song;
    _play();
  }

  void _showSongs() => setState(() {
    _playing = false;
    _last = null;
    _song = null;
    _inRoom = false;
  });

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
    if (!_inRoom) return _alone();
    if (!room.joined) {
      return JoinPage(room: room, name: _name, onSongs: widget.code == null ? _showSongs : null);
    }
    if (_playing) {
      return GamePage(
        key: ValueKey(_game),
        level: room.level!,
        room: room,
        sounds: widget.sounds,
        onEnd: (round) => setState(() {
          _playing = false;
          _last = round;
        }),
      );
    }
    final last = _last;
    if (last != null) {
      return ResultPage(title: room.title, room: room, round: last, onPlay: _play);
    }
    return LobbyPage(room: room, onPlay: _play);
  }

  Widget _alone() {
    final song = _song;
    final last = _last;
    if (song == null) {
      return SongsPage(
        songs: _songs,
        failed: _failed,
        best: _best,
        onRetry: _loadSongs,
        onPlay: _pick,
        onRoom: () => setState(() => _inRoom = true),
      );
    }
    if (_playing || last == null) {
      return GamePage(
        key: ValueKey(_game),
        level: song.level,
        sounds: widget.sounds,
        onQuit: _showSongs,
        onEnd: (round) => setState(() {
          _playing = false;
          _last = round;
          unawaited(_best.add(song, round.points));
        }),
      );
    }
    return ResultPage(
      title: song.title,
      round: last,
      best: _best.of(song),
      onPlay: _play,
      onSongs: _showSongs,
    );
  }
}
