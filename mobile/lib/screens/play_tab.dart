import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/note_stream.dart';
import '../widgets/score_tile.dart';

class PlayTab extends StatefulWidget {
  const PlayTab({super.key, required this.session, required this.onScan});

  final Session session;
  final VoidCallback onScan;

  @override
  State<PlayTab> createState() => _PlayTabState();
}

class _PlayTabState extends State<PlayTab> {
  List<ScoreEntry> _scores = const [];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final scores = await widget.session.api.myScores();
      if (mounted) setState(() => _scores = scores);
    } on ApiException catch (error) {
      if (error.status == 401) await widget.session.expire();
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.session.username ?? '';
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Row(
            children: [
              Avatar(name: name, size: 52),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Hi, $name',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: heading(28),
                ),
              ),
              IconButton(
                onPressed: widget.session.signOut,
                tooltip: 'Sign out',
                color: muted,
                icon: const Icon(Icons.logout),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const SizedBox(height: 190, child: NoteStream()),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: widget.onScan,
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Scan to play'),
          ),
          const SizedBox(height: 10),
          const Text(
            'Scan the code on the computer. The game opens with your name.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: muted),
          ),
          if (_scores.isNotEmpty) ..._lastGames(),
        ],
      ),
    );
  }

  List<Widget> _lastGames() {
    final points = _scores.map((score) => score.points).reduce(max);
    final accuracy = _scores.map((score) => score.accuracy).reduce(max);
    final songs = {for (final score in _scores) score.song}.length;
    return [
      const SizedBox(height: 36),
      Text('Your last games', style: heading(20)),
      const SizedBox(height: 14),
      Row(
        children: [
          _Fact(value: '$points', label: 'best score', color: amber),
          const SizedBox(width: 10),
          _Fact(value: '$accuracy%', label: 'best hit rate', color: teal),
          const SizedBox(width: 10),
          _Fact(value: '$songs', label: songs == 1 ? 'song' : 'songs', color: coral),
        ],
      ),
      const SizedBox(height: 10),
      for (final score in _scores.take(3)) ScoreTile(score: score),
    ];
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.value, required this.label, required this.color});

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(20)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: heading(26, color: color)),
            ),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(fontSize: 13, color: muted)),
          ],
        ),
      ),
    );
  }
}
