import 'dart:convert';

import 'package:airmuse/api.dart';
import 'package:airmuse/main.dart';
import 'package:airmuse/qr.dart';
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
      return json({'status': 'approved'});
    });
    await session.connect(const QrLink(server: 'http://localhost:8000', loginCode: 'abc'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'nalan');
    await tester.enterText(find.byType(TextField).last, 'secret12');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in on the computer?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(paths, ['/api/auth/register', '/api/auth/qr/abc/approve']);
  });

  testWidgets('shows the ranking with the own row', (tester) async {
    final storage = MemoryStorage({
      'server': 'http://localhost:8000',
      'token': 'secret',
      'username': 'nalan',
    });
    await openApp(tester, storage, (request) async {
      expect(request.headers['Authorization'], 'Bearer secret');
      if (request.url.path == '/api/songs') {
        return json([
          {'id': 1, 'title': 'Ode to Joy', 'composer': 'Beethoven'},
        ]);
      }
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
    await tester.tap(find.text('My scores'));
    await tester.pumpAndSettle();
    expect(find.text('Create an account'), findsOneWidget);
    expect(storage.values.containsKey('token'), isFalse);
  });
}
