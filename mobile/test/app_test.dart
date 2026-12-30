import 'dart:convert';

import 'package:airmuse/api.dart';
import 'package:airmuse/main.dart';
import 'package:airmuse/models.dart';
import 'package:airmuse/qr.dart';
import 'package:airmuse/screens/scores_tab.dart';
import 'package:airmuse/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

class MemoryStorage implements Storage {
  MemoryStorage([Map<String, String>? values]) : values = values ?? {};

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}

http.Response json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

Future<Session> openApp(
  WidgetTester tester,
  MemoryStorage storage,
  Future<http.Response> Function(http.Request request) answer,
) async {
  final dispatcher = tester.platformDispatcher
    ..accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
  final session = Session(Api(MockClient(answer)), storage);
  await tester.pumpWidget(AirMuseApp(session: session));
  await session.load();
  await tester.pumpAndSettle();
  return session;
}

void main() {
  test('reads login and room codes from QR links', () {
    final login = QrLink.parse('https://airmuse.example.com/?login=abc');
    expect(login?.server, 'https://airmuse.example.com');
    expect(login?.loginCode, 'abc');
    final room = QrLink.parse('http://192.168.1.5:8000/join.html?room=WXYZ');
    expect(room?.server, 'http://192.168.1.5:8000');
    expect(room?.roomCode, 'WXYZ');
    expect(QrLink.parse('https://example.com'), isNull);
    expect(QrLink.parse('hello'), isNull);
    expect(QrLink.parse(null), isNull);
  });

  testWidgets('asks for the QR code on the first start', (tester) async {
    await openApp(tester, MemoryStorage(), (request) async => json({}));
    expect(find.text('Scan'), findsOneWidget);
  });

  testWidgets('creates an account and approves the computer', (tester) async {
    final paths = <String>[];
    final session = await openApp(tester, MemoryStorage(), (request) async {
      paths.add(request.url.path);
      if (request.url.path == '/api/auth/register') {
        return json({'token': 'secret', 'username': 'nalan'}, 201);
      }
      if (request.url.path == '/api/me/scores') return json([]);
      return json({'status': 'approved'});
    });
    await session.connect(const QrLink(server: 'http://localhost:8000', loginCode: 'abc'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'nalan');
    await tester.enterText(find.byType(TextField).last, 'secret12');
    await tester.ensureVisible(find.text('Create account'));
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in on the computer?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(paths, ['/api/auth/register', '/api/me/scores', '/api/auth/qr/abc/approve']);
    expect(find.text('Connected. Look at the computer.'), findsOneWidget);
  });

  testWidgets('shows the ranking with the own row', (tester) async {
    final storage = MemoryStorage({
      'server': 'http://localhost:8000',
      'token': 'secret',
      'username': 'nalan',
    });
    await openApp(tester, storage, (request) async {
      expect(request.headers['Authorization'], 'Bearer secret');
      if (request.url.path == '/api/me/scores') return json([]);
      if (request.url.path == '/api/songs') {
        return json([
          {'id': 7, 'title': 'Practice: Ode to Joy', 'composer': '', 'slug': 'practice-1'},
          {'id': 1, 'title': 'Ode to Joy', 'composer': 'Beethoven', 'slug': 'ode-to-joy'},
          {'id': 2, 'title': 'My Hit', 'composer': 'Me', 'slug': 'own-me-my-hit'},
        ]);
      }
      expect(request.url.path, isNot(contains('/7/')));
      return json({
        'rows': [
          {'rank': 1, 'username': 'player1', 'points': 2748},
          {'rank': 2, 'username': 'nalan', 'points': 2610},
        ],
        'me': {'rank': 2, 'username': 'nalan', 'points': 2610},
      });
    });
    await tester.tap(find.text('Ranking'));
    await tester.pumpAndSettle();
    expect(find.text('player1'), findsOneWidget);
    expect(find.text('2610'), findsOneWidget);
    expect(find.text('My Hit'), findsOneWidget);
    await tester.tap(find.text('My Hit'));
    await tester.pumpAndSettle();
    expect(find.text('Practice: Ode to Joy'), findsNothing);
    await tester.tap(find.text('Ode to Joy'));
    await tester.pumpAndSettle();
    expect(find.text('My Hit'), findsNothing);
    expect(find.text('Beethoven'), findsOneWidget);
  });

  testWidgets('shows the last games on the first screen and by day', (tester) async {
    final storage = MemoryStorage({
      'server': 'http://localhost:8000',
      'token': 'secret',
      'username': 'nalan',
    });
    Map<String, Object> game(String song, String mode, int points, int accuracy, Duration ago) => {
      'song': song,
      'mode': mode,
      'points': points,
      'accuracy': accuracy,
      'created_at': DateTime.now().subtract(ago).toUtc().toIso8601String(),
    };
    await openApp(
      tester,
      storage,
      (request) async => json([
        game('Ode to Joy', 'play', 2400, 92, Duration.zero),
        game('Jingle Bells', 'sing', 3100, 71, const Duration(days: 40)),
      ]),
    );
    expect(find.text('Hi, nalan'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('best hit rate'), 200);
    expect(find.text('best score'), findsOneWidget);
    await tester.tap(find.text('My scores'));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Jingle Bells'), findsOneWidget);
    expect(find.text('71%'), findsOneWidget);
  });

  test('names the days', () {
    final now = DateTime(2027, 1, 1, 0, 10);
    expect(dayName(DateTime(2027, 1, 1), now), 'Today');
    expect(dayName(DateTime(2026, 12, 31, 23, 59), now), 'Yesterday');
    expect(dayName(DateTime(2026, 12, 28, 12), now), '28 December');
  });

  test('puts songs into groups', () {
    String group(String slug, String composer, [String? author]) =>
        Song.fromJson({'id': 1, 'title': 'x', 'composer': composer, 'slug': slug, 'author': author})
            .group;
    expect(group('own-queen', 'Queen'), 'Pop and rock');
    expect(group('merge-conflict', 'AirMuse original'), 'AirMuse originals');
    expect(group('fur-elise', 'Beethoven'), 'Classics');
    expect(group('rec-1', '', 'nalan'), 'Recorded');
  });

  testWidgets('an ended session goes back to the sign-in screen', (tester) async {
    final storage = MemoryStorage({
      'server': 'http://localhost:8000',
      'token': 'old',
      'username': 'nalan',
    });
    await openApp(
      tester,
      storage,
      (request) async => json({'detail': 'Please sign in again.'}, 401),
    );
    expect(find.text('Create an account'), findsOneWidget);
    expect(storage.values.containsKey('token'), isFalse);
  });
}
