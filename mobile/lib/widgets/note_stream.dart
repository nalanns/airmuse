import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

const _beats = 16.0;
const _notes = <(int row, double start, double length)>[
  (4, 0, 0.8),
  (3, 1, 0.8),
  (2, 2, 1.5),
  (4, 3.5, 0.5),
  (5, 4, 0.8),
  (4, 5, 0.8),
  (6, 6, 1.6),
  (4, 8, 0.8),
  (3, 9, 0.5),
  (2, 9.5, 0.5),
  (1, 10, 1.5),
  (0, 11.5, 0.5),
  (1, 12, 0.8),
  (3, 13, 0.8),
  (2, 14, 1.6),
];

class NoteStream extends StatefulWidget {
  const NoteStream({super.key});

  @override
  State<NoteStream> createState() => _NoteStreamState();
}

class _NoteStreamState extends State<NoteStream> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 11),
    value: 0.16,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(painter: _StreamPainter(_controller), size: Size.infinite),
  );
}

class _StreamPainter extends CustomPainter {
  _StreamPainter(this.progress) : super(repaint: progress);

  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final rowHeight = size.height / noteColors.length;
    final barHeight = min(rowHeight * 0.66, 34.0);
    final beat = max(64.0, size.width / 5);
    final lineX = size.width * 0.26;
    final time = progress.value * _beats;
    final paint = Paint();

    paint.color = light.withValues(alpha: 0.05);
    for (var row = 0; row < noteColors.length; row++) {
      final y = (row + 0.5) * rowHeight;
      canvas.drawRect(Rect.fromLTWH(0, y - 0.75, size.width, 1.5), paint);
    }

    for (final (row, start, length) in _notes) {
      for (final shift in const [-_beats, 0.0, _beats]) {
        final left = lineX + (start + shift - time) * beat;
        final width = length * beat - 8;
        if (left > size.width || left + width < 0) continue;
        final y = (row + 0.5) * rowHeight;
        final color = noteColors[row];
        final played = left <= lineX;
        final sounding = played && left + width >= lineX;
        final bar = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(left + width / 2, y), width: width, height: barHeight),
          Radius.circular(barHeight * 0.36),
        );
        paint.color = color.withValues(alpha: played && !sounding ? 0.28 : 1);
        canvas.drawRRect(bar, paint);
        if (!played) continue;
        final age = (time - start - shift) / 0.9;
        if (age < 1) {
          final ring = Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3 * (1 - age)
            ..color = color.withValues(alpha: 1 - age);
          canvas.drawCircle(Offset(lineX, y), barHeight * (0.6 + age), ring);
        }
      }
    }

    paint.color = amber;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(lineX - 2, 0, 4, size.height),
        const Radius.circular(2),
      ),
      paint,
    );
    final edge = Rect.fromLTWH(size.width * 0.7, 0, size.width * 0.3, size.height);
    paint.shader = LinearGradient(colors: [ink.withValues(alpha: 0), ink]).createShader(edge);
    canvas.drawRect(edge, paint);
  }

  @override
  bool shouldRepaint(_StreamPainter oldDelegate) => oldDelegate.progress != progress;
}
