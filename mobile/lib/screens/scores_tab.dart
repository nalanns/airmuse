import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets/score_tile.dart';
import 'loader.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String dayName(DateTime date, DateTime now) {
  final days = DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(date.year, date.month, date.day)).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  return '${date.day} ${_months[date.month - 1]}';
}

class ScoresTab extends StatelessWidget {
  const ScoresTab({super.key, required this.session});

  final Session session;

  @override
  Widget build(BuildContext context) {
    return Loader<List<ScoreEntry>>(
      session: session,
      load: session.api.myScores,
      builder: (context, scores) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        children: [
          Text('Your games', style: heading(32)),
          if (scores.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Text(
                'Nothing here yet. Play a song on the computer and come back.',
                style: TextStyle(fontSize: 17, height: 1.4, color: muted),
              ),
            ),
          ..._byDay(scores),
        ],
      ),
    );
  }

  List<Widget> _byDay(List<ScoreEntry> scores) {
    final now = DateTime.now();
    final children = <Widget>[];
    String? current;
    for (final score in scores) {
      final day = dayName(score.createdAt, now);
      if (day != current) {
        current = day;
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 26, 0, 12),
            child: Text(day, style: heading(16, color: muted)),
          ),
        );
      }
      children.add(ScoreTile(score: score));
    }
    return children;
  }
}
