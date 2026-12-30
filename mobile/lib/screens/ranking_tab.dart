import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/podium.dart';
import 'loader.dart';

const _groups = ['Pop and rock', 'AirMuse originals', 'Classics', 'Recorded'];

class RankingTab extends StatelessWidget {
  const RankingTab({super.key, required this.session});

  final Session session;

  @override
  Widget build(BuildContext context) {
    return Loader<List<Song>>(
      session: session,
      load: () async {
        final songs = await session.api.songs();
        return [
          for (final group in _groups)
            ...songs.where((song) => !song.isPractice && song.group == group),
        ];
      },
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
  late Song? _song = widget.songs.firstOrNull;
  String _mode = 'play';

  Future<void> _choose() async {
    final song = await showModalBottomSheet<Song>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _SongSheet(songs: widget.songs, selected: _song),
    );
    if (song == null || !mounted) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() => _song = song);
  }

  @override
  Widget build(BuildContext context) {
    final song = _song;
    if (song == null) return const Center(child: Text('There are no songs yet.'));
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: _SongButton(song: song, onTap: _choose),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Row(
            children: [
              for (final (mode, label, icon) in const [
                ('play', 'Play', Icons.back_hand),
                ('sing', 'Sing', Icons.mic),
              ])
                Expanded(
                  child: _ModeButton(
                    label: label,
                    icon: icon,
                    selected: mode == _mode,
                    onTap: () => setState(() => _mode = mode),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: Loader<List<RankingRow>>(
            key: ValueKey((song.id, _mode)),
            session: widget.session,
            load: () => widget.session.api.leaderboard(song.id, _mode),
            builder: (context, rows) => ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
              children: [
                if (rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Text(
                      'No scores yet. Be the first.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 17, color: muted),
                    ),
                  )
                else
                  Podium(rows: rows.take(3).toList(), username: widget.session.username),
                if (rows.length > 3) const SizedBox(height: 16),
                for (final row in rows.skip(3))
                  _RankingTile(row: row, mine: row.username == widget.session.username),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SongButton extends StatelessWidget {
  const _SongButton({required this.song, required this.onTap});

  final Song song;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(20);
    return Material(
      color: card,
      borderRadius: corners,
      child: InkWell(
        onTap: onTap,
        borderRadius: corners,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 14, 16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: heading(22),
                    ),
                    if (song.composer.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(
                          song.composer,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15, color: muted),
                        ),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.expand_more, color: amber, size: 30),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? light : muted;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            color: selected ? card : ink,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SongSheet extends StatelessWidget {
  const _SongSheet({required this.songs, required this.selected});

  final List<Song> songs;
  final Song? selected;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
        children: [
          for (final group in _groups)
            if (songs.any((song) => song.group == group)) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
                child: Text(group, style: heading(16, color: muted)),
              ),
              for (final song in songs.where((song) => song.group == group))
                ListTile(
                  onTap: () => Navigator.of(context).pop(song),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  title: Text(
                    song.title,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  subtitle: song.composer.isEmpty
                      ? null
                      : Text(song.composer, style: const TextStyle(color: muted)),
                  trailing: song.id == selected?.id
                      ? const Icon(Icons.check_circle, color: amber)
                      : null,
                ),
            ],
        ],
      ),
    );
  }
}

class _RankingTile extends StatelessWidget {
  const _RankingTile({required this.row, required this.mine});

  final RankingRow row;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(8, 10, 18, 10),
      decoration: BoxDecoration(
        color: mine ? amber : card,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Text(
              '${row.rank}',
              textAlign: TextAlign.center,
              style: heading(17, color: mine ? ink : muted),
            ),
          ),
          Avatar(name: row.username, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              row.username,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: mine ? ink : light,
              ),
            ),
          ),
          Text('${row.points}', style: heading(20, color: mine ? ink : teal)),
        ],
      ),
    );
  }
}
