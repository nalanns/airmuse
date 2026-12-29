import secrets

from ..models import Mode, Song
from ..scoring import is_hit

LONGEST_SECTION = 16
REST = 0.6
REPEAT_BELOW = 16
PAUSE = 1.5


def split_sections(notes):
    has_words = any("\n" in note.get("text", "") for note in notes)
    sections, first = [], 0
    for index, note in enumerate(notes):
        last = index == len(notes) - 1
        rest = 0 if last else notes[index + 1]["start"] - note["start"] - note["length"]
        ends_line = "\n" in note.get("text", "") if has_words else rest >= REST
        if last or ends_line or index - first + 1 >= LONGEST_SECTION:
            sections.append((first, index))
            first = index + 1
    return sections


def clock(seconds):
    return f"{int(seconds // 60)}:{int(seconds % 60):02d}"


def analyze(score):
    notes, results = score.song.notes, score.results
    rows = []
    for number, (first, last) in enumerate(split_sections(notes), start=1):
        values = results[first : last + 1]
        hits = [value for value in values if is_hit(score.mode, value)]
        row = {
            "section": number,
            "starts_at": clock(notes[first]["start"]),
            "notes": len(values),
            "hit": len(hits),
            "hit_percent": round(100 * len(hits) / len(values)),
        }
        if score.mode == Mode.PLAY and hits:
            row["average_timing_ms"] = round(sum(hits) / len(hits))
        rows.append(row)
    return rows


def weakest(rows):
    return min(rows, key=lambda row: (row["hit_percent"], -row["notes"]))


def slow_part(song, first, last, speed):
    offset = song.notes[first]["start"]
    end = song.notes[last]["start"] + song.notes[last]["length"]
    length = (end - offset) / speed
    repeats = 2 if length < REPEAT_BELOW else 1
    notes, drums, band = [], [], []
    for repeat in range(repeats):
        shift = repeat * (length + PAUSE)

        def moved(time, shift=shift):
            return round((time - offset) / speed + shift, 3)

        for note in song.notes[first : last + 1]:
            notes.append(
                {**note, "start": moved(note["start"]), "length": round(note["length"] / speed, 3)}
            )
        for time, kind in song.music.get("drums", []):
            if offset <= time < end:
                drums.append([moved(time), kind])
        for time, seconds, midi, kind in song.music.get("band", []):
            if offset <= time < end:
                band.append([moved(time), round(seconds / speed, 3), midi, kind])
    return notes, {"drums": drums, "band": band}


def make_practice(user, song, first_section, last_section, speed):
    sections = split_sections(song.notes)
    first_section = max(1, min(first_section, len(sections)))
    last_section = max(first_section, min(last_section, len(sections), first_section + 3))
    speed = max(0.5, min(1.0, speed))
    notes, music = slow_part(
        song, sections[first_section - 1][0], sections[last_section - 1][1], speed
    )
    user.songs.filter(slug__startswith=Song.PRACTICE).exclude(pk=song.pk).delete()
    title = song.title.removeprefix("Practice: ")
    return Song.objects.create(
        slug=f"{Song.PRACTICE}{secrets.token_hex(8)}",
        title=f"Practice: {title}"[:100],
        composer=f"Part {first_section}, {round(speed * 100)}% speed",
        level=0,
        bpm=max(20, round(song.bpm * speed)),
        notes=notes,
        music=music,
        can_sing=song.can_sing,
        free_pitch=song.free_pitch,
        author=user,
    )
