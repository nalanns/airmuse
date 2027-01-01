import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/note_stream.dart';
import '../widgets/score_tile.dart';
import 'room.dart';
import 'round.dart';

String placeName(int number) {
  final ending = number % 100 > 10 && number % 100 < 14
      ? 'th'
      : switch (number % 10) {
          1 => 'st',
          2 => 'nd',
          3 => 'rd',
          _ => 'th',
        };
  return '$number$ending';
}

class TilePage extends StatelessWidget {
  const TilePage({
    super.key,
    required this.button,
    required this.onPressed,
    required this.child,
    this.top = 0,
    this.onSongs,
  });

  final String button;
  final VoidCallback? onPressed;
  final Widget child;
  final double top;
  final VoidCallback? onSongs;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final height = constraints.maxHeight;
              final roomy = height >= 540;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(0, roomy ? 0 : 16, 0, 12),
                      children: [
                        SizedBox(
                          height: roomy ? height * top : 0,
                          child: roomy && top > 0 ? const NoteStream() : null,
                        ),
                        SizedBox(height: roomy ? 28 : 0),
                        Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: child),
                      ],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(24, 8, 24, roomy ? 24 : 10),
                    child: SizedBox(
                      height: roomy ? 68 : 54,
                      child: FilledButton(
                        onPressed: onPressed,
                        child: Text(button, style: heading(roomy ? 24 : 20, color: ink)),
                      ),
                    ),
                  ),
                  if (onSongs != null)
                    Padding(
                      padding: EdgeInsets.fromLTRB(24, 0, 24, roomy ? 12 : 4),
                      child: TextButton(onPressed: onSongs, child: const Text('All songs')),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

class JoinPage extends StatefulWidget {
  const JoinPage({super.key, required this.room, this.name, this.onSongs});

  final TileRoom room;
  final VoidCallback? onSongs;
  final String? name;

  @override
  State<JoinPage> createState() => _JoinPageState();
}

class _JoinPageState extends State<JoinPage> {
  late final _code = TextEditingController(text: widget.room.code);
  late final _name = TextEditingController(text: widget.name);
  late final bool _askCode = widget.room.code == null;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  void _join() {
    if (_name.text.trim().isEmpty || _code.text.trim().isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    widget.room.join(_code.text, _name.text);
  }

  @override
  Widget build(BuildContext context) {
    final error = widget.room.error;
    return TilePage(
      button: widget.room.joining ? 'Joining…' : 'Join',
      onPressed: widget.room.joining ? null : _join,
      onSongs: widget.onSongs,
      top: 0.34,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('AirMuse Tiles', style: heading(40, weight: FontWeight.w700)),
          const SizedBox(height: 12),
          const Text(
            'Tap the falling tiles. Your score goes to the big screen.',
            style: TextStyle(fontSize: 17, height: 1.4, color: muted),
          ),
          const SizedBox(height: 20),
          if (_askCode || error != null) ...[
            TextField(
              controller: _code,
              maxLength: 4,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Room code', counterText: ''),
            ),
            const SizedBox(height: 14),
          ],
          TextField(
            controller: _name,
            maxLength: 20,
            autocorrect: false,
            onSubmitted: (_) => _join(),
            decoration: const InputDecoration(labelText: 'Your name', counterText: ''),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ],
      ),
    );
  }
}

class LobbyPage extends StatelessWidget {
  const LobbyPage({super.key, required this.room, required this.onPlay});

  final TileRoom room;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    return TilePage(
      button: 'Play',
      onPressed: onPlay,
      top: 0.28,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(room.title, style: heading(34)),
          const SizedBox(height: 14),
          const Text(
            'Tap each tile when it reaches the white line. '
            'A wrong tap or a missed tile costs $mistakePoints points.',
            style: TextStyle(fontSize: 17, height: 1.4, color: muted),
          ),
          const SizedBox(height: 24),
          RoomRanking(room: room),
        ],
      ),
    );
  }
}

class ResultPage extends StatelessWidget {
  const ResultPage({
    super.key,
    required this.title,
    required this.round,
    required this.onPlay,
    this.room,
    this.best = 0,
    this.onSongs,
    this.onCoach,
  });

  final String title;
  final TileRoom? room;
  final int best;
  final VoidCallback? onSongs;
  final VoidCallback? onCoach;
  final TileRound round;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final room = this.room;
    return TilePage(
      button: 'Play again',
      onPressed: onPlay,
      onSongs: onSongs,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, color: muted),
          ),
          const SizedBox(height: 10),
          Text(
            '${round.points}',
            textAlign: TextAlign.center,
            style: heading(76, color: amber, weight: FontWeight.w700),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AccuracyRing(percent: round.accuracy, color: teal),
              const SizedBox(width: 16),
              Text(
                '${round.bestCombo} in a row\n${round.wrong} wrong ${round.wrong == 1 ? 'tap' : 'taps'}',
                style: const TextStyle(fontSize: 16, height: 1.45),
              ),
            ],
          ),
          const SizedBox(height: 28),
          if (room != null && room.rank > 0)
            Text(
              '${placeName(room.rank)} of ${room.players.length}',
              textAlign: TextAlign.center,
              style: heading(28),
            ),
          const SizedBox(height: 24),
          if (room != null)
            RoomRanking(room: room)
          else
            Text(
              round.points >= best ? 'Your best score' : 'Your best score is $best',
              textAlign: TextAlign.center,
              style: heading(24),
            ),
          if (onCoach != null) ...[
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: onCoach,
              style: FilledButton.styleFrom(backgroundColor: teal, foregroundColor: ink),
              icon: const Icon(Icons.auto_awesome_rounded),
              label: const Text('Ask the coach'),
            ),
          ],
        ],
      ),
    );
  }
}

class RoomRanking extends StatelessWidget {
  const RoomRanking({super.key, required this.room});

  final TileRoom room;

  @override
  Widget build(BuildContext context) {
    final me = room.me;
    final shown = [...room.players.take(5)];
    if (me != null && !shown.contains(me)) shown.add(me);
    return Column(
      children: [
        for (final player in shown)
          _Row(place: room.players.indexOf(player) + 1, player: player, mine: player.id == me?.id),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.place, required this.player, required this.mine});

  final int place;
  final TilePlayer player;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(8, 9, 18, 9),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: mine ? amber : card, width: 2),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 38,
            child: Text(
              '$place',
              textAlign: TextAlign.center,
              style: heading(16, color: mine ? amber : light),
            ),
          ),
          Avatar(name: player.name, size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              player.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          Text('${player.points}', style: heading(18, color: mine ? amber : teal)),
        ],
      ),
    );
  }
}
