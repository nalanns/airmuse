import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../session.dart';
import '../theme.dart';
import 'coach.dart';
import 'game_page.dart';
import 'level.dart';
import 'pages.dart';
import 'room.dart';
import 'round.dart';
import 'songs.dart';
import 'sounds.dart';
import 'voice.dart';

class TilesApp extends StatelessWidget {
  const TilesApp({
    super.key,
    required this.room,
    required this.sounds,
    this.songs = fetchSongs,
    this.session,
    this.voice,
    this.code,
  });

  final TileRoom room;
  final Sounds sounds;
  final Future<List<TileSong>> Function() songs;
  final Session? session;
  final Voice? voice;
  final String? code;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'AirMuse Tiles',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    home: _Home(
      room: room,
      sounds: sounds,
      songs: songs,
      session: session,
      voice: voice ?? Voice(),
      code: code,
    ),
  );
}

class _Home extends StatefulWidget {
  const _Home({
    required this.room,
    required this.sounds,
    required this.songs,
    required this.voice,
    this.session,
    this.code,
  });

  final TileRoom room;
  final Sounds sounds;
  final Future<List<TileSong>> Function() songs;
  final Session? session;
  final Voice voice;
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
  Future<int>? _score;
  bool _coach = false;

  @override
  void initState() {
    super.initState();
    widget.room.addListener(_follow);
    widget.session?.addListener(_changeAccount);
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
      if (!mounted) return;
      setState(
        () => _songs = [
          ...songs.where((song) => song.practice),
          ...songs.where((song) => !song.practice),
        ],
      );
    } on Exception {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _pick(TileSong song) {
    _song = song;
    _play();
  }

  void _showSongs() {
    setState(() {
      _playing = false;
      _last = null;
      _song = null;
      _coach = false;
      _inRoom = false;
    });
    if (widget.session?.signedIn ?? false) _loadSongs();
  }

  void _changeAccount() {
    if (!mounted) return;
    setState(() => _score = null);
    if (_ready) _loadSongs();
  }

  Future<int> _sendScore() async {
    final (session, song, round) = (widget.session!, _song!, _last!);
    final sending = _score ??= session.api.submitTiles(song.id, round.results, round.wrong);
    try {
      return await sending;
    } on ApiException {
      if (_score == sending) _score = null;
      rethrow;
    }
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
    widget.session?.removeListener(_changeAccount);
    super.dispose();
  }

  void _play() {
    widget.sounds.unlock();
    setState(() {
      _game++;
      _playing = true;
      _coach = false;
      _score = null;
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
    final session = widget.session;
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
        username: session?.username,
        onSignOut: session?.signOut,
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
          if (session?.signedIn ?? false) _sendScore().ignore();
        }),
      );
    }
    if (_coach && session != null) {
      if (!session.signedIn) return AccountPage(session: session, onSongs: _showSongs);
      return CoachPage(
        key: ValueKey((_game, session.username)),
        session: session,
        voice: widget.voice,
        title: song.title,
        score: _sendScore,
        onPractice: _pick,
        onAgain: _play,
        onSongs: _showSongs,
      );
    }
    return ResultPage(
      title: song.title,
      round: last,
      best: _best.of(song),
      onPlay: _play,
      onSongs: _showSongs,
      onCoach: session == null ? null : () => setState(() => _coach = true),
    );
  }
}
