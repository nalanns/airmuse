import math

from .models import Mode

WINDOW_MS = 300
NOTE_POINTS = 50
TIMING_POINTS = 50
SING_FULL_RATIO = 0.7
SING_HIT_RATIO = 0.35
MISTAKE_POINTS = 25


def _round(value):
    return math.floor(value + 0.5)


def play_points(error_ms):
    if error_ms is None or abs(error_ms) > WINDOW_MS:
        return 0
    return NOTE_POINTS + _round(TIMING_POINTS * (1 - abs(error_ms) / WINDOW_MS))


def sing_points(ratio):
    if ratio is None:
        return 0
    return _round(100 * min(1, max(0, ratio) / SING_FULL_RATIO))


def is_hit(mode, value):
    if mode == Mode.SING:
        return value is not None and value >= SING_HIT_RATIO
    return play_points(value) > 0


def summarize(mode, results, wrong_taps=0):
    points_for = sing_points if mode == Mode.SING else play_points
    points = sum(points_for(value) for value in results)
    hits = sum(is_hit(mode, value) for value in results)
    if mode == Mode.TILES:
        points = max(0, points - MISTAKE_POINTS * (len(results) - hits + wrong_taps))
    accuracy = _round(100 * hits / len(results)) if results else 0
    return points, accuracy
