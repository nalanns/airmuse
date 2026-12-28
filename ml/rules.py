import math

PINCH_ON, PINCH_OFF = 0.25, 0.4
FINGER_OPEN, THUMB_OPEN = 1.15, 0.6
OCTAVES = {1: 3, 2: 4, 3: 5}


def distance(points, a, b):
    return math.dist(points[2 * a : 2 * a + 2], points[2 * b : 2 * b + 2])


def thumb_gap(points):
    return distance(points, 4, 8) / distance(points, 0, 9)


def pinched(points, before=False):
    gap = thumb_gap(points)
    return gap <= PINCH_OFF if before else gap < PINCH_ON


def left_hand(points):
    def is_open(tip, joint):
        return distance(points, tip, 0) / distance(points, joint, 0) > FINGER_OPEN

    fingers = sum(is_open(tip, joint) for tip, joint in ((8, 6), (12, 10), (16, 14)))
    flat = distance(points, 4, 5) / distance(points, 0, 9) > THUMB_OPEN
    return OCTAVES.get(fingers), int(is_open(20, 18)) - int(flat)
