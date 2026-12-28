import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../models.dart';
import '../session.dart';
import 'loader.dart';

class RankingTab extends StatelessWidget {
  const RankingTab({super.key, required this.session});

  final Session session;

  @override
  Widget build(BuildContext context) {
    return Loader<List<Song>>(
      session: session,
      load: session.api.songs,
      builder: (context, songs) => _Ranking(session: session, songs: songs),
    );
  }
}

class _Ranking extends StatefulWidget {
  const _Ranking({required this.session, required this.songs});

  final Session session;
  final List<Song> songs;

  @override
  State<_Ranking> createState() => _RankingState();
}

class _RankingState extends State<_Ranking> {
  int _song = 0;
  String _mode = 'play';

  @override
  Widget build(BuildContext context) {
    if (widget.songs.isEmpty) return const Center(child: Text('There are no songs yet.'));
    final song = widget.songs[_song];
    return Column(
      children: [
        SizedBox(
          height: 56,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: widget.songs.length,
            separatorBuilder: (context, index) => const SizedBox(width: 8),
            itemBuilder: (context, index) => ChoiceChip(
              label: Text(widget.songs[index].title),
              selected: index == _song,
              onSelected: (_) => setState(() => _song = index),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'play', label: Text('Play')),
              ButtonSegment(value: 'sing', label: Text('Sing')),
            ],
            selected: {_mode},
            onSelectionChanged: (selection) => setState(() => _mode = selection.first),
          ),
        ),
        Expanded(
          child: Loader<List<RankingRow>>(
            key: ValueKey((song.id, _mode)),
            session: widget.session,
            load: () => widget.session.api.leaderboard(song.id, _mode),
            builder: (context, rows) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                if (rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Text('No scores yet. Be the first.', textAlign: TextAlign.center),
                  ),
                for (final row in rows)
                  _RankingTile(row: row, mine: row.username == widget.session.username),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RankingTile extends StatelessWidget {
  const _RankingTile({required this.row, required this.mine});

  final RankingRow row;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final color = mine ? ink : Colors.white;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: mine ? amber : card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Text('${row.rank}', style: TextStyle(fontSize: 18, color: color)),
          ),
          Expanded(
            child: Text(
              row.username,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: color),
            ),
          ),
          Text(
            '${row.points}',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: mine ? ink : teal),
          ),
        ],
      ),
    );
  }
}
