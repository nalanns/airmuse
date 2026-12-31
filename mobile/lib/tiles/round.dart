import 'level.dart';

const windowMs = 300;
const mistakePoints = 25;
const early = 0.8;
const late = windowMs / 1000;
const leadIn = 3.0;

enum TileState { waiting, hit, missed }

int pointsFor(int? errorMs) {
  if (errorMs == null || errorMs.abs() > windowMs) return 0;
  return 50 + (50 * (1 - errorMs.abs() / windowMs) + 0.5).floor();
}

String praiseFor(int errorMs) => switch (errorMs.abs()) {
  <= 70 => 'Perfect',
  <= 170 => 'Great',
  _ => errorMs < 0 ? 'Early' : 'Late',
};

class TileHit {
  const TileHit(this.tile, this.errorMs, this.points);

  final Tile tile;
  final int errorMs;
  final int points;
}

class TileRound {
  TileRound(this.level)
    : states = List.filled(level.tiles.length, TileState.waiting),
      results = List.filled(level.notes.length, null);

  final Level level;
  final List<TileState> states;
  final List<int?> results;
  int wrong = 0;
  int missed = 0;
  int combo = 0;
  int bestCombo = 0;
  int _earned = 0;
  int _next = 0;

  int get points {
    final total = _earned - mistakePoints * (wrong + missed);
    return total < 0 ? 0 : total;
  }

  int get accuracy {
    if (results.isEmpty) return 0;
    final hits = results.where((error) => pointsFor(error) > 0).length;
    return (100 * hits / results.length + 0.5).floor();
  }

  double get progress => states.isEmpty ? 1 : _next / states.length;

  bool finished(double time) => time > level.end + 1.2;

  (TileHit?, bool wrong) tap(int column, double time) {
    var reachable = false;
    for (var i = _next; i < states.length; i++) {
      final tile = level.tiles[i];
      if (tile.start - time > early) break;
      if (states[i] != TileState.waiting) continue;
      reachable = true;
      if (tile.column != column) continue;
      final error = ((time - tile.start) * 1000).round().clamp(-windowMs + 1, windowMs);
      states[i] = TileState.hit;
      final points = pointsFor(error) * tile.notes.length;
      results.fillRange(tile.first, tile.first + tile.notes.length, error);
      _earned += points;
      combo++;
      if (combo > bestCombo) bestCombo = combo;
      _advance();
      return (TileHit(tile, error, points), false);
    }
    if (!reachable) return (null, false);
    wrong++;
    combo = 0;
    return (null, true);
  }

  List<Tile> update(double time) {
    final lost = <Tile>[];
    for (var i = _next; i < states.length; i++) {
      final tile = level.tiles[i];
      if (time - tile.start <= late) break;
      if (states[i] != TileState.waiting) continue;
      states[i] = TileState.missed;
      missed += tile.notes.length;
      combo = 0;
      lost.add(tile);
    }
    _advance();
    return lost;
  }

  void _advance() {
    while (_next < states.length && states[_next] != TileState.waiting) {
      _next++;
    }
  }
}
