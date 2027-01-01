import logging

from django.db.models import Max

from ..models import Mode
from .sections import analyze, make_practice, weakest

log = logging.getLogger(__name__)
DESCRIPTIONS = {
    "get_performance": "How the player did in each section of the song that just ended.",
    "get_history": "The player's last results on this song and on other songs.",
    "get_ranking": "The player's place on the leaderboard of this song and the gap to the next.",
    "make_practice_level": (
        "Build a slower practice level from the sections the player found hard. Use it once."
    ),
}
PARAMETERS = {
    "make_practice_level": {
        "first_section": {"type": "integer", "description": "First section to practice"},
        "last_section": {
            "type": "integer",
            "description": "Last section to practice",
        },
        "speed": {"type": "number", "description": "0.5 is half speed, 1.0 is full speed"},
    }
}


def schemas():
    return [
        {
            "type": "function",
            "function": {
                "name": name,
                "description": description,
                "parameters": {
                    "type": "object",
                    "properties": PARAMETERS.get(name, {}),
                    "required": list(PARAMETERS.get(name, {})),
                },
            },
        }
        for name, description in DESCRIPTIONS.items()
    ]


class Toolbox:
    def __init__(self, score):
        self.score = score
        self.practice = None
        self.used = []

    def run(self, name, arguments):
        if name not in DESCRIPTIONS:
            log.warning("The coach asked for an unknown tool: %s", name)
            return {"error": f"There is no tool called {name}."}
        try:
            result = getattr(self, name)(**arguments)
        except (TypeError, ValueError) as error:
            log.warning("The coach called %s with %s: %s", name, arguments, error)
            return {"error": f"Wrong arguments, call the tool again: {error}"}
        self.used.append(name)
        return result

    def get_performance(self):
        score, rows = self.score, analyze(self.score)
        taps = {"wrong_taps": score.wrong_taps} if score.mode == Mode.TILES else {}
        return {
            "song": score.song.title,
            "mode": score.mode,
            "points": score.points,
            "hit_percent": score.accuracy,
            **taps,
            "weakest_section": weakest(rows)["section"],
            "sections": rows,
        }

    def get_history(self):
        scores = self.score.user.scores.exclude(pk=self.score.pk).select_related("song")
        same = scores.filter(song=self.score.song, mode=self.score.mode)[:5]
        others = scores.exclude(song=self.score.song)[:5]
        return {
            "this_song": [{"points": old.points, "hit_percent": old.accuracy} for old in same],
            "other_songs": [
                {"song": old.song.title, "mode": old.mode, "hit_percent": old.accuracy}
                for old in others
            ],
        }

    def get_ranking(self):
        best = list(
            self.score.song.scores.filter(mode=self.score.mode)
            .order_by()
            .values("user_id")
            .annotate(points=Max("points"))
            .order_by("-points")
        )
        place = next(i for i, row in enumerate(best) if row["user_id"] == self.score.user_id)
        gap = best[place - 1]["points"] - best[place]["points"] if place else 0
        return {"place": place + 1, "players": len(best), "points_to_next_place": gap}

    def make_practice_level(self, first_section, last_section, speed):
        if self.practice:
            return {"error": "The practice level is already built."}
        self.practice = make_practice(
            self.score.user, self.score.song, int(first_section), int(last_section), float(speed)
        )
        return {
            "ready": True,
            "title": self.practice.title,
            "seconds": round(self.practice.duration),
            "speed_percent": round(100 * max(0.5, min(1.0, float(speed)))),
        }
