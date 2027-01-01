import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'models.dart';

class ApiException implements Exception {
  const ApiException(this.message, [this.status = 0]);

  final String message;
  final int status;

  @override
  String toString() => message;
}

class Api {
  Api(this._client);

  final http.Client _client;
  String? server;
  String? token;

  Future<Object?> _send(
    String method,
    String path, [
    Map<String, Object?>? body,
    Duration wait = const Duration(seconds: 10),
    Uint8List? sound,
  ]) async {
    final request = http.Request(method, Uri.parse('$server/api/$path'));
    request.headers['Content-Type'] = 'application/json';
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) request.body = jsonEncode(body);
    if (sound != null) {
      request.headers['Content-Type'] = 'audio/wav';
      request.bodyBytes = sound;
    }

    final http.Response response;
    try {
      final streamed = await _client.send(request).timeout(wait);
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const ApiException('The server did not answer. Check the connection.');
    } on SocketException {
      throw const ApiException('Cannot reach the server. Check the connection.');
    } on http.ClientException {
      throw const ApiException('Cannot reach the server. Check the connection.');
    }

    Object? data;
    try {
      data = response.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      data = null;
    }
    if (response.statusCode >= 400) {
      throw ApiException(_message(data, response.statusCode), response.statusCode);
    }
    return data;
  }

  static String _message(Object? data, int status) {
    if (data is Map<String, dynamic> && data.isNotEmpty) {
      final Object? first = data['detail'] ?? data.values.first;
      final Object? text = first is List && first.isNotEmpty ? first.first : first;
      if (text is String) return text;
    }
    return 'The server answered with an error ($status).';
  }

  Future<(String token, String username)> signIn(
    String username,
    String password, {
    required bool create,
  }) async {
    final data = await _send('POST', create ? 'auth/register' : 'auth/login', {
      'username': username,
      'password': password,
    }) as Map<String, dynamic>;
    return (data['token'] as String, data['username'] as String);
  }

  Future<void> signOut() => _send('POST', 'auth/logout');

  Future<void> approveLogin(String code) => _send('POST', 'auth/qr/$code/approve');

  Future<List<Song>> songs() async {
    final data = await _send('GET', 'songs') as List<dynamic>;
    return [for (final item in data) Song.fromJson(item as Map<String, dynamic>)];
  }

  Future<List<RankingRow>> leaderboard(int songId, String mode) async {
    final data = await _send('GET', 'songs/$songId/leaderboard?mode=$mode') as Map<String, dynamic>;
    final rows = [
      for (final item in data['rows'] as List<dynamic>)
        RankingRow.fromJson(item as Map<String, dynamic>),
    ];
    final me = data['me'] as Map<String, dynamic>?;
    if (me != null && (me['rank'] as int) > rows.length) rows.add(RankingRow.fromJson(me));
    return rows;
  }

  Future<int> submitTiles(int songId, List<int?> results, int wrongTaps) async {
    final data = await _send('POST', 'scores', {
      'song': songId,
      'mode': 'tiles',
      'results': results,
      'wrong_taps': wrongTaps,
    }) as Map<String, dynamic>;
    return data['id'] as int;
  }

  Future<CoachTip> coach(int scoreId, [String question = '']) async {
    final data = await _send(
      'POST',
      question.isEmpty ? 'scores/$scoreId/coach' : 'scores/$scoreId/questions',
      {if (question.isNotEmpty) 'question': question},
      const Duration(seconds: 90),
    ) as Map<String, dynamic>;
    return CoachTip.fromJson(data);
  }

  Future<String> listen(Uint8List sound) async {
    final data = await _send(
      'POST',
      'coach/listen',
      null,
      const Duration(seconds: 30),
      sound,
    ) as Map<String, dynamic>;
    return data['text'] as String;
  }

  Future<List<ScoreEntry>> myScores() async {
    final data = await _send('GET', 'me/scores') as List<dynamic>;
    return [for (final item in data) ScoreEntry.fromJson(item as Map<String, dynamic>)];
  }
}
