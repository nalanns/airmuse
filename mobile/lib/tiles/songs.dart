import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../session.dart';
import '../theme.dart';
import '../widgets/note_stream.dart';
import 'level.dart';

const _saved = 'tiles-best';

class TileSong {
  TileSong.fromJson(Map<String, dynamic> json)
    : id = json['id'] as int,
      title = json['title'] as String,
      practice = (json['slug'] as String? ?? '').startsWith('practice-'),
      composer = json['composer'] as String? ?? '',
      stars = json['level'] as int? ?? 0,
      level = Level.fromJson(json);

  final int id;
  final String title;
  final bool practice;
  final String composer;
  final int stars;
  final Level level;
}

Future<List<TileSong>> fetchSongs([String? token]) async {
  final answer = await http
      .get(
        Uri.base.resolve('/api/songs'),
        headers: {if (token != null) 'Authorization': 'Bearer $token'},
      )
      .timeout(const Duration(seconds: 15));
  if (answer.statusCode == 401 && token != null) return fetchSongs();
  if (answer.statusCode != 200) throw http.ClientException('The songs did not load.');
  return [
    for (final song in jsonDecode(utf8.decode(answer.bodyBytes)) as List<dynamic>)
      TileSong.fromJson(song as Map<String, dynamic>),
  ];
}

class BestScores {
  BestScores(this._storage);

  final Storage _storage;
  Map<String, int> _points = {};

  Future<void> load() async {
    final text = await _storage.read(_saved);
    if (text != null) _points = (jsonDecode(text) as Map<String, dynamic>).cast<String, int>();
  }

  int of(TileSong song) => _points['${song.id}'] ?? 0;

  Future<void> add(TileSong song, int points) async {
    if (points <= of(song)) return;
    _points['${song.id}'] = points;
    await _storage.write(_saved, jsonEncode(_points));
  }
}

class SongsPage extends StatelessWidget {
  const SongsPage({
    super.key,
    required this.songs,
    required this.failed,
    required this.best,
    required this.onRetry,
    required this.onPlay,
    required this.onRoom,
    this.username,
    this.onSignOut,
  });

  final List<TileSong>? songs;
  final bool failed;
  final BestScores best;
  final VoidCallback onRetry;
  final ValueChanged<TileSong> onPlay;
  final VoidCallback onRoom;
  final String? username;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final songs = this.songs;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: CustomScrollView(
              slivers: [
                const SliverToBoxAdapter(child: SizedBox(height: 130, child: NoteStream())),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 18),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        Expanded(
                          child: Text('Pick a song', style: heading(32, weight: FontWeight.w700)),
                        ),
                        OutlinedButton(
                          onPressed: onRoom,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: light,
                            side: const BorderSide(color: line, width: 2),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          ),
                          child: const Text('Join a room'),
                        ),
                      ],
                    ),
                  ),
                ),
                if (songs == null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: failed
                          ? FilledButton(
                              onPressed: onRetry,
                              child: const Text('The songs did not load. Try again'),
                            )
                          : const Center(child: CircularProgressIndicator()),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    sliver: SliverList.builder(
                      itemCount: songs.length,
                      itemBuilder: (context, index) {
                        final song = songs[index];
                        return _SongRow(
                          song: song,
                          best: best.of(song),
                          color: noteColors[index % noteColors.length],
                          onTap: () => onPlay(song),
                        );
                      },
                    ),
                  ),
                if (username != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: TextButton(onPressed: onSignOut, child: Text('Sign out $username')),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SongRow extends StatelessWidget {
  const _SongRow({
    required this.song,
    required this.best,
    required this.color,
    required this.onTap,
  });

  final TileSong song;
  final int best;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final difficulty = switch (song.stars) {
      1 => 'Easy',
      2 => 'Medium',
      3 => 'Hard',
      _ => song.practice ? 'From your coach' : 'My song',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: card,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 18, 14),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.play_arrow_rounded, color: ink, size: 32),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        song.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        song.composer.isEmpty ? difficulty : '$difficulty, ${song.composer}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, color: muted),
                      ),
                    ],
                  ),
                ),
                if (best > 0) ...[
                  const SizedBox(width: 10),
                  Text('$best', style: heading(18, color: amber)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
