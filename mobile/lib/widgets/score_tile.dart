import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../theme.dart';

class ScoreTile extends StatelessWidget {
  const ScoreTile({super.key, required this.score});

  final ScoreEntry score;

  @override
  Widget build(BuildContext context) {
    final sing = score.mode == 'sing';
    final (label, icon) = switch (score.mode) {
      'sing' => ('Sing', Icons.mic),
      'tiles' => ('Tiles', Icons.touch_app),
      _ => ('Play', Icons.back_hand),
    };
    String two(int value) => value.toString().padLeft(2, '0');
    final time = '${two(score.createdAt.hour)}:${two(score.createdAt.minute)}';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 14, 18, 14),
      decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(20)),
      child: Row(
        children: [
          AccuracyRing(percent: score.accuracy, color: sing ? teal : amber),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  score.song,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(icon, size: 14, color: muted),
                    const SizedBox(width: 6),
                    Text('$label  $time', style: const TextStyle(fontSize: 14, color: muted)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text('${score.points}', style: heading(22)),
        ],
      ),
    );
  }
}

class AccuracyRing extends StatelessWidget {
  const AccuracyRing({super.key, required this.percent, required this.color});

  final int percent;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: percent / 100),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) =>
          CustomPaint(painter: _RingPainter(value, color), child: child),
      child: SizedBox.square(
        dimension: 52,
        child: Center(child: Text('$percent%', style: heading(13))),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color);

  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..color = line;
    final circle = (Offset.zero & size).deflate(2.5);
    canvas.drawArc(circle, 0, 2 * pi, false, paint);
    if (value > 0) canvas.drawArc(circle, -pi / 2, 2 * pi * value, false, paint..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.color != color;
}
