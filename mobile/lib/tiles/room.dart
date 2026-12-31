import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../session.dart';
import 'level.dart';

const _saved = 'tiles-room';

class TilePlayer {
  TilePlayer.fromJson(Map<String, dynamic> json)
    : id = json['id'] as int,
      name = json['name'] as String,
      points = json['points'] as int,
      progress = json['progress'] as int?;

  final int id;
  final String name;
  final int points;
  final int? progress;
}

class TileRoom extends ChangeNotifier {
  TileRoom({required this.connect, required this.storage, this.retry = const Duration(seconds: 1)});

  final WebSocketChannel Function() connect;
  final Storage storage;
  final Duration retry;

  String? code;
  String? error;
  String title = '';
  Level? level;
  List<TilePlayer> players = const [];
  bool joining = false;
  bool online = false;

  WebSocketChannel? _channel;
  Map<String, Object?> _first = const {};
  String? _name;
  String? _key;
  int? _playerId;
  int? _song;
  bool _closed = false;

  bool get joined => _playerId != null && level != null;
  String get name => me?.name ?? _name ?? '';
  TilePlayer? get me => players.where((player) => player.id == _playerId).firstOrNull;
  int get rank => players.indexWhere((player) => player.id == _playerId) + 1;

  Future<String?> start(String? link) async {
    code = link;
    final text = await storage.read(_saved);
    if (text == null) return null;
    final saved = jsonDecode(text) as Map<String, dynamic>;
    if (link == null || link == saved['code']) {
      code = saved['code'] as String;
      _key = saved['key'] as String;
      _enter({'type': 'resume', 'code': code, 'key': _key});
    }
    return saved['name'] as String?;
  }

  void join(String room, String player) {
    code = room.trim().toUpperCase();
    _name = player.trim();
    _key = null;
    _enter({'type': 'join', 'code': code, 'name': _name});
  }

  void send(Map<String, Object?> message) {
    if (online) _channel?.sink.add(jsonEncode(message));
  }

  void _enter(Map<String, Object?> first) {
    _first = first;
    joining = true;
    error = null;
    notifyListeners();
    unawaited(_open());
  }

  Future<void> _open() async {
    final channel = connect();
    _channel = channel;
    try {
      await channel.ready;
    } on Object {
      return _lost(channel);
    }
    if (_closed || channel != _channel) return;
    online = true;
    channel.stream.listen(
      (text) => _receive(jsonDecode(text as String) as Map<String, dynamic>),
      onError: (_) => _lost(channel),
      onDone: () => _lost(channel),
    );
    send(_key == null ? _first : {'type': 'resume', 'code': code, 'key': _key});
    notifyListeners();
  }

  void _lost(WebSocketChannel channel) {
    if (_closed || channel != _channel) return;
    online = false;
    _channel = null;
    if (_key == null) {
      joining = false;
      error ??= 'Cannot reach the room. Try again.';
    } else {
      Timer(retry, () {
        if (!_closed && _channel == null) unawaited(_open());
      });
    }
    notifyListeners();
  }

  void _receive(Map<String, dynamic> message) {
    switch (message['type']) {
      case 'joined':
        _key = message['key'] as String;
        _playerId = message['player_id'] as int;
      case 'state':
        _showSong(message['song'] as Map<String, dynamic>);
        _showPlayers(message['players'] as List<dynamic>);
        joining = false;
        unawaited(storage.write(_saved, jsonEncode({'code': code, 'key': _key, 'name': name})));
      case 'players':
        _showPlayers(message['players'] as List<dynamic>);
      case 'error':
        error = message['detail'] as String;
        if (!joined) _leave();
    }
    notifyListeners();
  }

  void _showSong(Map<String, dynamic> song) {
    if (song['id'] == _song) return;
    _song = song['id'] as int;
    title = song['title'] as String;
    level = Level.fromJson(song);
  }

  void _showPlayers(List<dynamic> rows) {
    players = [for (final row in rows) TilePlayer.fromJson(row as Map<String, dynamic>)];
  }

  void _leave() {
    final channel = _channel;
    _channel = null;
    _key = null;
    online = false;
    joining = false;
    unawaited(channel?.sink.close());
    unawaited(storage.write(_saved, null));
  }

  @override
  void dispose() {
    _closed = true;
    unawaited(_channel?.sink.close());
    super.dispose();
  }
}
