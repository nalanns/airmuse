import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../models.dart';
import '../session.dart';
import 'loader.dart';

class ScoresTab extends StatelessWidget {
  const ScoresTab({super.key, required this.session});

  final Session session;

  static String formatDate(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(date.day)}.${two(date.month)}.${date.year} ${two(date.hour)}:${two(date.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return Loader<List<ScoreEntry>>(
      session: session,
      load: session.api.myScores,
      builder: (context, scores) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (scores.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Text('Your scores will show here.', textAlign: TextAlign.center),
            ),
          for (final score in scores)
            Card(
              color: card,
              child: ListTile(
                leading: Icon(
                  score.mode == 'sing' ? Icons.mic : Icons.back_hand,
                  color: score.mode == 'sing' ? teal : amber,
                ),
                title: Text(score.song),
                subtitle: Text('${score.accuracy}% hit, ${formatDate(score.createdAt)}'),
                trailing: Text(
                  '${score.points}',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
