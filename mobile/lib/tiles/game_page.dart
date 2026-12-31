import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'level.dart';
import 'room.dart';
import 'round.dart';
import 'sounds.dart';

const _colors = [Color(0xFFC59BFF), Color(0xFF5EC8F2), Color(0xFF8FDB7C), amber];
const _wrongColor = Color(0xFFFF5D5D);
const _visible = 1.7;
const _lineAt = 0.8;
const _smallest = 84.0;
const _gap = 5.0;

class GamePage extends StatefulWidget {
  const GamePage({
    super.key,
    required this.level,
    required this.sounds,
    required this.onEnd,
    this.room,
    this.onQuit,
  });

  final Level level;
  final TileRoom? room;
  final VoidCallback? onQuit;
  final Sounds sounds;
  final ValueChanged<TileRound> onEnd;

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> with SingleTickerProviderStateMixin {
  late final TileRound _round = TileRound(widget.level);
  late final Ticker _ticker = createTicker(_tick);
  late final _Scene _scene = _Scene(_round);
  bool _ended = false;

  @override
  void initState() {
    super.initState();
    widget.room?.send({'type': 'begin'});
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _scene.dispose();
    super.dispose();
  }

  void _tick(Duration elapsed) {
    final time = elapsed.inMicroseconds / 1e6 - leadIn;
    for (final tile in _round.update(time)) {
      _report(tile, null);
    }
    _scene.show(time);
    if (_ended || !_round.finished(time)) return;
    _ended = true;
    _ticker.stop();
    widget.room?.send({'type': 'end', 'results': _round.results, 'wrong': _round.wrong});
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.onEnd(_round));
  }

  void _report(Tile tile, int? errorMs) {
    for (var i = 0; i < tile.notes.length; i++) {
      widget.room?.send({'type': 'note', 'index': tile.first + i, 'error_ms': errorMs});
    }
  }

  void _tap(PointerDownEvent event, double width) {
    if (_ended) return;
    final column = (event.localPosition.dx * columns / width).floor().clamp(0, columns - 1);
    final (hit, wrong) = _round.tap(column, _scene.time);
    _scene.press(column, hit, wrong: wrong);
    if (hit != null) {
      final start = hit.tile.start;
      for (final note in hit.tile.notes) {
        widget.sounds.play(note.midi, note.length, note.start - start);
      }
      _report(hit.tile, hit.errorMs);
    } else if (wrong) {
      widget.sounds.wrong();
      widget.room?.send({'type': 'wrong'});
    }
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final onQuit = widget.onQuit;
    return Scaffold(
      body: Stack(
        children: [
          LayoutBuilder(
            builder: (context, constraints) => Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (event) => _tap(event, constraints.maxWidth),
              child: CustomPaint(
                size: constraints.biggest,
                painter: _TilesPainter(_scene, padding),
              ),
            ),
          ),
          if (onQuit != null)
            Positioned(
              left: 10,
              top: padding.top + 28,
              child: IconButton(
                onPressed: onQuit,
                tooltip: 'Back to the songs',
                iconSize: 30,
                color: light,
                icon: const Icon(Icons.close_rounded),
              ),
            ),
        ],
      ),
    );
  }
}

class _Flash {
  _Flash(this.column, this.start, this.text, this.color, this.tile);

  final int column;
  final double start;
  final String text;
  final Color color;
  final Tile? tile;
}

class _Scene extends ChangeNotifier {
  _Scene(this.round) {
    final next = List<double>.filled(columns, double.infinity);
    for (final tile in round.level.tiles.reversed) {
      spaces.insert(0, next[tile.column] - tile.start);
      next[tile.column] = tile.start;
    }
  }

  final TileRound round;
  final spaces = <double>[];
  final flashes = <_Flash>[];
  final pressed = List<double>.filled(columns, -10);
  double time = -leadIn;

  void show(double now) {
    time = now;
    flashes.removeWhere((flash) => now - flash.start > 0.6);
    notifyListeners();
  }

  void press(int column, TileHit? hit, {required bool wrong}) {
    pressed[column] = time;
    if (hit != null) {
      final text = '${praiseFor(hit.errorMs)}\n+${hit.points}';
      flashes.add(_Flash(column, time, text, _colors[column], hit.tile));
    } else if (wrong) {
      flashes.add(_Flash(column, time, '-$mistakePoints', _wrongColor, null));
    }
  }
}

class _TilesPainter extends CustomPainter {
  _TilesPainter(this.scene, this.padding) : super(repaint: scene);

  final _Scene scene;
  final EdgeInsets padding;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width / columns;
    final lineY = size.height * _lineAt;
    final speed = lineY / _visible;
    final paint = Paint();
    canvas.drawRect(Offset.zero & size, paint..color = ink);

    for (var column = 0; column < columns; column++) {
      final since = scene.time - scene.pressed[column];
      final glow = since < 0.25 ? 1 - since / 0.25 : 0.0;
      paint.color = _colors[column].withValues(alpha: 0.10 + 0.32 * glow);
      canvas.drawRRect(
        RRect.fromLTRBR(
          column * width + _gap,
          lineY + 10,
          (column + 1) * width - _gap,
          size.height - padding.bottom - 10,
          const Radius.circular(18),
        ),
        paint,
      );
      if (column == 0) continue;
      paint.color = light.withValues(alpha: 0.06);
      canvas.drawRect(Rect.fromLTWH(column * width - 0.75, 0, 1.5, lineY), paint);
    }

    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final tiles = scene.round.level.tiles;
    for (final (index, tile) in tiles.indexed) {
      final ahead = tile.start - scene.time;
      if (ahead > _visible + 0.2) break;
      final state = scene.round.states[index];
      if (state == TileState.hit || ahead < -0.7) continue;
      final rect = _rect(index, tile, lineY - ahead * speed, width, speed, lineY);
      final color = _colors[tile.column];
      paint.color = state == TileState.missed
          ? _wrongColor.withValues(alpha: 0.35)
          : color.withValues(alpha: ahead <= early ? 1 : 0.55);
      canvas.drawRRect(rect, paint);
    }
    canvas.restore();

    canvas.drawRect(Rect.fromLTWH(0, lineY, size.width, 4), paint..color = light);
    for (final flash in scene.flashes) {
      _drawFlash(canvas, flash, width, lineY, speed);
    }
    _drawTop(canvas, size);
    if (scene.time < 0) {
      _write(
        canvas,
        '${(-scene.time).ceil()}',
        Offset(size.width / 2, size.height * 0.42),
        heading(120, color: light),
      );
    }
  }

  RRect _rect(int index, Tile tile, double bottom, double width, double speed, double lineY) {
    final space = scene.spaces[index] * speed - 6;
    final height = min(max(_smallest, min(tile.length * speed, lineY * 0.45)), max(26, space));
    return RRect.fromLTRBR(
      tile.column * width + _gap,
      bottom - height,
      (tile.column + 1) * width - _gap,
      bottom,
      const Radius.circular(16),
    );
  }

  void _drawFlash(Canvas canvas, _Flash flash, double width, double lineY, double speed) {
    final age = (scene.time - flash.start) / 0.6;
    if (age < 0 || age > 1) return;
    final center = Offset((flash.column + 0.5) * width, lineY - 46);
    final fade = 1 - age;
    if (flash.tile != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: center,
            width: (width - 2 * _gap) * (1 + 0.35 * age),
            height: _smallest * (1 + 0.5 * age),
          ),
          const Radius.circular(20),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6 * fade
          ..color = flash.color.withValues(alpha: fade),
      );
    } else {
      canvas.drawRect(
        Rect.fromLTWH(flash.column * width, 0, width, lineY),
        Paint()..color = _wrongColor.withValues(alpha: 0.28 * fade),
      );
    }
    _write(
      canvas,
      flash.text,
      Offset(center.dx, lineY + 62 - 14 * age),
      heading(18, color: light.withValues(alpha: min(1, 2 * fade))),
    );
  }

  void _drawTop(Canvas canvas, Size size) {
    final top = padding.top;
    final round = scene.round;
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [ink, ink.withValues(alpha: 0.85), ink.withValues(alpha: 0)],
        stops: const [0, 0.65, 1],
      ).createShader(Rect.fromLTWH(0, 0, size.width, top + 130));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, top + 130), paint);
    final track = Rect.fromLTWH(20, top + 14, size.width - 40, 6);
    const corner = Radius.circular(3);
    canvas
      ..drawRRect(RRect.fromRectAndRadius(track, corner), Paint()..color = line)
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(track.left, track.top, track.width * round.progress, 6),
          corner,
        ),
        Paint()..color = amber,
      );
    _write(canvas, '${round.points}', Offset(size.width / 2, top + 58), heading(46));
    if (round.combo >= 5) {
      _write(
        canvas,
        '${round.combo} in a row',
        Offset(size.width / 2, top + 98),
        heading(16, color: amber),
      );
    }
  }

  void _write(Canvas canvas, String text, Offset center, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();
    painter
      ..paint(canvas, center - Offset(painter.width / 2, painter.height / 2))
      ..dispose();
  }

  @override
  bool shouldRepaint(_TilesPainter oldDelegate) =>
      oldDelegate.scene != scene || oldDelegate.padding != padding;
}
