import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:airmuse/api.dart';
import 'package:airmuse/session.dart';
import 'package:airmuse/tiles/app.dart';
import 'package:airmuse/tiles/level.dart';
import 'package:airmuse/tiles/pages.dart';
import 'package:airmuse/tiles/room.dart';
import 'package:airmuse/tiles/round.dart';
import 'package:airmuse/tiles/songs.dart';
import 'package:airmuse/tiles/sounds.dart';
import 'package:airmuse/tiles/voice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class MemoryStorage implements Storage {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String? value) async =>
      value == null ? values.remove(key) : values[key] = value;
}

class FakeSounds implements Sounds {
  final played = <int>[];
  int mistakes = 0;

  @override
  void unlock() {}

  @override
  void play(int midi, double seconds, [double delay = 0]) => played.add(midi);

  @override
  void wrong() => mistakes++;
}

class FakeVoice implements Voice {
  bool allowed = false;
  final log = <String>[];

  @override
  bool get available => true;

  @override
  Future<void> start(void Function() onLimit) async {
    if (!allowed) throw StateError('denied');
    log.add('start');
  }

  @override
  Future<Uint8List> finish() async {
    log.add('finish');
    return Uint8List.fromList([1, 2, 3]);
  }

  @override
  void cancel() => log.add('cancel');
}

class FakeChannel extends StreamChannelMixin<dynamic> implements WebSocketChannel {
  FakeChannel(this.server);

  final void Function(Map<String, dynamic> message, void Function(Object) reply) server;
  final _incoming = StreamController<dynamic>();
  final sent = <Map<String, dynamic>>[];

  void add(Object message) => _incoming.add(jsonEncode(message));

  void drop() => _incoming.close();

  @override
  Stream<dynamic> get stream => _incoming.stream;

  @override
  WebSocketSink get sink => _Sink((text) {
    final message = jsonDecode(text as String) as Map<String, dynamic>;
    sent.add(message);
    server(message, add);
  });

  @override
  Future<void> get ready => Future.value();

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;

  @override
  String? get protocol => null;
}

class _Sink implements WebSocketSink {
  _Sink(this._send);

  final void Function(Object?) _send;

  @override
  void add(Object? data) => _send(data);

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<dynamic> stream) => stream.forEach(_send);

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {}

  @override
  Future<void> get done => Future.value();
}

const _song = {
  'id': 4,
  'title': 'Scale',
  'notes': [
    {'midi': 60, 'start': 0, 'length': 0.4},
    {'midi': 62, 'start': 0.5, 'length': 0.4},
    {'midi': 64, 'start': 1.0, 'length': 0.05},
    {'midi': 65, 'start': 1.1, 'length': 0.4},
    {'midi': 67, 'start': 1.6, 'length': 0.4},
  ],
};

Map<String, Object> _player(int id, String name, int points) => {
  'id': id,
  'name': name,
  'points': points,
  'accuracy': 0,
  'online': true,
  'rounds': 0,
};

void _answer(Map<String, dynamic> message, void Function(Object) reply) {
  switch (message['type']) {
    case 'join' when message['code'] != 'ABCD':
      reply({'type': 'error', 'detail': 'There is no room with this code.'});
    case 'join' || 'resume':
      reply({'type': 'joined', 'key': 'secret', 'player_id': 1});
      reply({
        'type': 'state',
        'code': 'ABCD',
        'song': _song,
        'players': [_player(2, 'ece', 90), _player(1, 'nalan', 0)],
      });
  }
}

void main() {
  test('notes become tiles in four columns', () {
    final level = Level.fromJson(_song);
    expect(level.tiles.map((tile) => tile.notes.length), [1, 1, 2, 1]);
    expect(level.tiles.map((tile) => tile.first), [0, 1, 2, 4]);
    expect(level.tiles.map((tile) => tile.column), [0, 1, 2, 3]);
    final many = Level([
      for (var i = 0; i < 40; i++) Note(midi: 48 + i * 7 % 24, start: i * 0.3, length: 0.2),
    ]);
    for (var i = 1; i < many.tiles.length; i++) {
      final (before, tile) = (many.tiles[i - 1], many.tiles[i]);
      expect(tile.column, inInclusiveRange(0, columns - 1));
      if (before.notes.first.midi != tile.notes.first.midi) {
        expect(tile.column, isNot(before.column));
      }
    }
  });

  test('every tile stays in the four columns', () {
    for (final pitches in [
      [for (var midi = 84; midi >= 48; midi--) midi],
      [for (var midi = 48; midi <= 84; midi++) midi],
    ]) {
      final level = Level([
        for (final (i, midi) in pitches.indexed) Note(midi: midi, start: i * 0.5, length: 0.4),
      ]);
      expect(level.tiles.every((tile) => tile.column >= 0 && tile.column < columns), isTrue);
    }
  });

  test('good timing gives more points and mistakes cost points', () {
    final round = TileRound(Level.fromJson(_song));
    expect(round.tap(3, -2), (null, false));
    final (first, _) = round.tap(0, 0);
    expect(first?.points, 100);
    expect(round.tap(1, 0.65).$1?.points, 75);
    expect(round.tap(0, 0.7), (null, true));
    expect(round.points, 150);
    expect(round.combo, 0);
    expect(round.tap(2, 0.4).$1?.points, 100);
    expect(round.results, [0, 150, -299, -299, null]);
    expect(round.update(1.8), isEmpty);
    expect(round.update(1.95), hasLength(1));
    expect(round.points, 225);
    expect(round.accuracy, 80);
    expect(round.progress, 1);
    expect(round.finished(2.5), isFalse);
    expect(round.finished(3.3), isTrue);
  });

  test('names the places', () {
    expect([1, 2, 3, 4, 11, 12, 21, 112].map(placeName), [
      '1st',
      '2nd',
      '3rd',
      '4th',
      '11th',
      '12th',
      '21st',
      '112th',
    ]);
  });

  test('comes back to the room after a lost connection', () async {
    final channels = <FakeChannel>[];
    final storage = MemoryStorage();
    TileRoom open() => TileRoom(
      connect: () {
        channels.add(FakeChannel(_answer));
        return channels.last;
      },
      storage: storage,
      retry: Duration.zero,
    );
    final room = open();
    await room.start('ABCD');
    room.join('abcd', ' nalan ');
    await pumpEventQueue();
    expect(room.joined, isTrue);
    expect(room.rank, 2);
    channels.last.drop();
    await pumpEventQueue();
    expect(channels, hasLength(2));
    expect(channels.last.sent.first, {'type': 'resume', 'code': 'ABCD', 'key': 'secret'});
    room.dispose();

    final again = open();
    expect(await again.start('ABCD'), 'nalan');
    await pumpEventQueue();
    expect(again.joined, isTrue);
    again.dispose();
    final other = open();
    expect(await other.start('WXYZ'), 'nalan');
    expect(other.joining, isFalse);
    other.dispose();
  });

  testWidgets('a player joins, plays the song and sees the result', (tester) async {
    tester.view
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dispatcher = tester.platformDispatcher
      ..accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    final channel = FakeChannel(_answer);
    final sounds = FakeSounds();
    final room = TileRoom(connect: () => channel, storage: MemoryStorage());
    await tester.pumpWidget(TilesApp(room: room, sounds: sounds, code: 'ABCD'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'nalan');
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();
    expect(find.text('Scale'), findsOneWidget);
    expect(find.text('ece'), findsOneWidget);

    await tester.tap(find.text('Play'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.tapAt(const Offset(50, 600));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tapAt(const Offset(150, 600));
    await tester.tapAt(const Offset(350, 600));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tapAt(const Offset(250, 600));
    expect(sounds.played, [60, 62, 64, 65]);
    expect(sounds.mistakes, 1);
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(find.text('Play again'), findsOneWidget);
    expect(find.text('80%'), findsOneWidget);
    final end = channel.sent.last;
    expect(end['type'], 'end');
    expect(end['wrong'], 1);
    expect((end['results'] as List).last, isNull);
    expect(channel.sent.where((message) => message['type'] == 'note'), hasLength(5));

    channel.add({
      'type': 'state',
      'code': 'ABCD',
      'song': {..._song, 'id': 5, 'title': 'Another song'},
      'players': [_player(1, 'nalan', 0)],
    });
    await tester.pumpAndSettle();
    expect(find.text('Another song'), findsOneWidget);
    expect(find.text('Play'), findsOneWidget);
    room.dispose();
  });

  testWidgets('a phone without a room picks a song and plays alone', (tester) async {
    tester.view
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dispatcher = tester.platformDispatcher
      ..accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    final sounds = FakeSounds();
    final room = TileRoom(connect: () => FakeChannel(_answer), storage: MemoryStorage());
    await tester.pumpWidget(
      TilesApp(room: room, sounds: sounds, songs: () async => [TileSong.fromJson(_song)]),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scale'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.tapAt(const Offset(50, 600));
    expect(sounds.played, [60]);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(find.text('Play again'), findsOneWidget);
    await tester.tap(find.text('All songs'));
    await tester.pumpAndSettle();
    expect(find.text('Pick a song'), findsOneWidget);
    await tester.tap(find.text('Join a room'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNWidgets(2));
    room.dispose();
  });

  testWidgets('the coach answers on the phone and gives a practice level', (tester) async {
    tester.view
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dispatcher = tester.platformDispatcher
      ..accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    final calls = <(String, Map<String, dynamic>)>[];
    final voice = FakeVoice();
    var broken = true;
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path == '/api/coach/listen') {
        expect(request.bodyBytes, [1, 2, 3]);
        return http.Response('{"text": "What next?"}', 200);
      }
      final body = request.body.isEmpty ? '{}' : request.body;
      calls.add((path, jsonDecode(body) as Map<String, dynamic>));
      if (path == '/api/scores' && broken) {
        broken = false;
        return http.Response('{"detail": "Busy."}', 503);
      }
      final answer = switch (path) {
        '/api/auth/register' => {'token': 'key', 'username': 'nalan'},
        '/api/scores' => {'id': 9},
        '/api/scores/9/coach' => {
          'text': 'Nice start.',
          'by_agent': true,
          'practice': {..._song, 'id': 7, 'slug': 'practice-1', 'title': 'Practice: Scale'},
        },
        _ => {'question': 'Was I late?', 'text': 'A little.', 'by_agent': true},
      };
      return http.Response(jsonEncode(answer), 200);
    });
    final session = Session(Api(client), MemoryStorage());
    await session.load();
    session.api.server = 'http://localhost';
    final room = TileRoom(connect: () => FakeChannel(_answer), storage: MemoryStorage());
    await tester.pumpWidget(
      TilesApp(
        room: room,
        sounds: FakeSounds(),
        session: session,
        voice: voice,
        songs: () async => [TileSong.fromJson(_song)],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scale'));
    await tester.pump();
    for (var i = 0; i < 70; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ask the coach'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'nalan');
    await tester.enterText(find.byType(TextField).last, 'secret12');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Busy.'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Nice start.'), findsOneWidget);
    expect(calls.last.$1, '/api/scores/9/coach');
    final score = calls.lastWhere((call) => call.$1 == '/api/scores').$2;
    expect(score['mode'], 'tiles');
    expect(score['results'], List.filled(5, null));

    await tester.enterText(find.byType(TextField), 'Was I late?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(find.text('A little.'), findsOneWidget);
    expect(calls.last.$2, {'question': 'Was I late?'});

    final speak = find.text('Ask with your voice');
    await tester.ensureVisible(speak);
    await tester.tap(speak);
    await tester.pumpAndSettle();
    expect(find.textContaining('The microphone did not start'), findsOneWidget);
    voice.allowed = true;
    await tester.ensureVisible(speak);
    await tester.tap(speak);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stop and ask'));
    await tester.pumpAndSettle();
    expect(voice.log, ['start', 'finish']);
    expect(calls.last.$2, {'question': 'What next?'});

    await tester.tap(find.text('Play my practice level'));
    await tester.pump();
    for (var i = 0; i < 70; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(find.text('Practice: Scale'), findsOneWidget);
    expect(calls.last.$1, '/api/scores');
    expect(calls.last.$2['song'], 7);
    await tester.tap(find.text('All songs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out nalan'));
    await tester.pumpAndSettle();
    expect(session.signedIn, isFalse);
    expect(find.text('Sign out nalan'), findsNothing);
    room.dispose();
  });

  testWidgets('the buttons stay on a screen shortened by the keyboard', (tester) async {
    tester.view
      ..physicalSize = const Size(375, 740)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dispatcher = tester.platformDispatcher
      ..accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    final room = TileRoom(connect: () => FakeChannel(_answer), storage: MemoryStorage());
    await tester.pumpWidget(TilesApp(room: room, sounds: FakeSounds(), code: 'ABCD'));
    await tester.pumpAndSettle();
    await tester.showKeyboard(find.byType(TextField));
    tester.view.physicalSize = const Size(375, 320);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    expect(find.text('Join').hitTestable(), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'nalan');
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();
    expect(find.text('Play').hitTestable(), findsOneWidget);
    room.dispose();
  });

  testWidgets('a wrong code asks for the code again', (tester) async {
    final dispatcher = tester.platformDispatcher
      ..accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    final room = TileRoom(connect: () => FakeChannel(_answer), storage: MemoryStorage());
    await tester.pumpWidget(TilesApp(room: room, sounds: FakeSounds(), code: 'WXYZ'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'nalan');
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();
    expect(find.text('There is no room with this code.'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    room.dispose();
  });
}
