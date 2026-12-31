import json

import mido
from django.conf import settings
from django.core.management.base import BaseCommand, CommandError

TICKS = 480
DRUMS = 9
KICK, SNARE, HAT = 36, 38, 42
BASS, GUITAR = 1, 2
BASS_PROGRAM, GUITAR_PROGRAM = 33, 25
SLOW = 100
ROOTS = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def syllables(lyrics):
    result = []
    for line in lyrics.split(" / "):
        for word in line.split():
            parts = word.replace("=", "\0-").split("-")
            result += [part.replace("~", "").replace("\0", "-") for part in parts[:-1]]
            result.append("" if parts[-1] == "~" else f"{parts[-1]} ")
        result[-1] = result[-1].rstrip() + "\n"
    return result


def drum_pattern(melody):
    total = sum(abs(beats) for _, beats in melody["notes"])
    meter, pickup, grid = melody["meter"], melody["pickup"], melody["grid"]
    steps = round(1 / grid)
    hits = []
    for step in range(round((total - pickup) * steps)):
        beat, part = divmod(step, steps)
        tick = round((pickup + beat + part / steps) * TICKS)
        hits.append((tick, HAT))
        if part == 0:
            place = beat % meter
            if place == 0 or (meter == 4 and place == 2):
                hits.append((tick, KICK))
            elif meter != 3:
                hits.append((tick, SNARE))
    return hits


def band_notes(melody):
    slow = melody["bpm"] < SLOW
    bass, guitar, beat = [], [], 0
    for name, beats in melody["chords"]:
        root = ROOTS[name[0]]
        third = [] if name.endswith("5") else [3 if name.endswith("m") else 4]
        chord = [48 + (root + step) % 12 for step in (0, *third, 7)]
        for part in range(beats):
            here = beat + part
            if slow and part % 2 == 0:
                length = min(2, beats - part) - 0.1
                bass.append((here, length, 28 + (root - 4) % 12))
                guitar += [(here, length, 12 + note) for note in chord]
            elif not slow:
                bass.append((here, 0.45, 28 + (root - 4) % 12))
                bass.append((here + 0.5, 0.4, 28 + (root - 4) % 12))
                guitar += [(here + 0.5, 0.35, 12 + note) for note in chord]
        beat += beats
    return bass, guitar


def write_notes(track, channel, program, notes):
    track.append(mido.Message("program_change", channel=channel, program=program))
    events = []
    for beat, length, note in notes:
        events.append((round(beat * TICKS), 1, note))
        events.append((round((beat + length) * TICKS), 0, note))
    last = 0
    for tick, is_on, note in sorted(events):
        kind = "note_on" if is_on else "note_off"
        track.append(mido.Message(kind, channel=channel, note=note, time=tick - last))
        last = tick


class Command(BaseCommand):
    help = "Write the melodies in songs/melodies.json as MIDI files with words and drums."

    def handle(self, *args, **options):
        folder = settings.BASE_DIR / "songs"
        for name, melody in json.loads((folder / "melodies.json").read_text("utf-8")).items():
            self.write(folder / f"{name}.mid", melody)
            self.stdout.write(f"Wrote {name}.mid")

    def write(self, path, melody):
        midi = mido.MidiFile(ticks_per_beat=TICKS, charset="utf-8")
        track = midi.add_track("Melody")
        track.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(melody["bpm"])))
        count = sum(note is not None for note, _ in melody["notes"])
        words = syllables(melody["lyrics"]) if "lyrics" in melody else [""] * count
        if len(words) != count:
            raise CommandError(f"{path.name}: {len(words)} syllables, {count} notes")
        texts, wait = iter(words), 0
        for note, beats in melody["notes"]:
            ticks = round(abs(beats) * TICKS)
            if note is None:
                wait += ticks
                continue
            if text := next(texts):
                track.append(mido.MetaMessage("lyrics", text=text, time=wait))
                wait = 0
            track.append(mido.Message("note_on", note=note, velocity=90, time=wait))
            track.append(mido.Message("note_off", note=note, time=ticks))
            wait = 0
        if "chords" in melody:
            bass, guitar = band_notes(melody)
            write_notes(midi.add_track("Bass"), BASS, BASS_PROGRAM, bass)
            write_notes(midi.add_track("Guitar"), GUITAR, GUITAR_PROGRAM, guitar)
        if "meter" in melody:
            drums, last = midi.add_track("Drums"), 0
            for tick, drum in drum_pattern(melody):
                drums.append(
                    mido.Message("note_on", channel=DRUMS, note=drum, velocity=90, time=tick - last)
                )
                last = tick
        midi.save(path)
