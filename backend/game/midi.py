import math
import re
import statistics

import mido

LOWEST = 48
HIGHEST = 84
LYRIC_GAP = 0.15
DRUMS = 9
KICK, SNARE, HAT = 0, 1, 2
BASS, CHORD = 0, 1
BASS_PROGRAMS = range(32, 40)
FIRST_EFFECT = 112
INTRO = 3
COVERED = 0.08
SHORTEST = 0.085
LONGEST_WORD = 0.9
DRUM_KINDS = {
    **dict.fromkeys((35, 36), KICK),
    **dict.fromkeys((37, 38, 39, 40), SNARE),
    **dict.fromkeys((42, 44, 46, 51, 53, 59), HAT),
}
VOICE_NAME = re.compile(r"melod|vocal|voice|vox|lead|sing|karaoke|solist|\bşan\b|\bses\b", re.I)
CHARSETS = ("utf-8", "cp1254", "latin-1")


def open_midi(path):
    for charset in CHARSETS:
        try:
            return mido.MidiFile(path, charset=charset)
        except UnicodeDecodeError:
            continue
    raise ValueError("The words in the MIDI file cannot be read.")


def clock(midi):
    tempo_changes = []
    for track in midi.tracks:
        tick = 0
        for message in track:
            tick += message.time
            if message.type == "set_tempo":
                tempo_changes.append((tick, message.tempo))
    tempo_changes.sort()
    if not tempo_changes or tempo_changes[0][0] > 0:
        tempo_changes.insert(0, (0, 500000))

    def seconds(tick):
        total = 0.0
        for index, (start, tempo) in enumerate(tempo_changes):
            if start >= tick:
                break
            is_last = index + 1 == len(tempo_changes)
            end = tick if is_last else min(tick, tempo_changes[index + 1][0])
            total += mido.tick2second(end - start, midi.ticks_per_beat, tempo)
        return total

    return seconds


def track_notes(midi, track_index, channel=None):
    seconds = clock(midi)
    notes, sounding, tick = [], {}, 0
    for message in midi.tracks[track_index]:
        tick += message.time
        if channel is not None and getattr(message, "channel", channel) != channel:
            continue
        if message.type == "note_on" and message.velocity > 0:
            sounding.setdefault(message.note, tick)
        elif message.type in ("note_off", "note_on") and message.note in sounding:
            start = seconds(sounding.pop(message.note))
            notes.append({"midi": message.note, "start": start, "length": seconds(tick) - start})
    return sorted(notes, key=lambda note: (note["start"], -note["midi"]))


def single_voice(notes):
    melody = []
    for note in notes:
        if melody:
            previous = melody[-1]
            if note["start"] - previous["start"] < 0.03:
                continue
            same_voice = note.get("voice") == previous.get("voice")
            covered = note["start"] < previous["start"] + previous["length"] - COVERED
            if same_voice and covered and note["midi"] < previous["midi"] - 4:
                continue
            previous["length"] = min(previous["length"], note["start"] - previous["start"])
        melody.append(dict(note))
    return [note for note in melody if note["length"] >= SHORTEST] or melody


def fit_range(notes):
    low = min(note["midi"] for note in notes)
    high = max(note["midi"] for note in notes)
    shift = 0
    if high - low > HIGHEST - LOWEST:
        middle = statistics.median(note["midi"] for note in notes)
        shift = 12 * round(((LOWEST + HIGHEST) / 2 - middle) / 12)
    else:
        while low + shift < LOWEST:
            shift += 12
        while high + shift > HIGHEST:
            shift -= 12
    return [{**note, "midi": fold(note["midi"] + shift)} for note in notes]


def fold(midi):
    while midi < LOWEST:
        midi += 12
    while midi > HIGHEST:
        midi -= 12
    return midi


def read_lyrics(midi):
    seconds = clock(midi)
    found = {"lyrics": [], "text": []}
    for track in midi.tracks:
        tick = 0
        for message in track:
            tick += message.time
            if message.type not in found or not message.text or message.text.startswith("@"):
                continue
            text = message.text.replace("\r", "\n")
            new_line = text[0] in "/\\\n"
            found[message.type].append((seconds(tick), text.lstrip("/\\\n"), new_line))
    return found["lyrics"] or (found["text"] if len(found["text"]) > 5 else [])


def add_lyrics(notes, lyrics):
    previous, matched = None, 0
    for time, text, new_line in lyrics:
        if new_line and previous is not None:
            previous["text"] = previous["text"].rstrip() + "\n"
        if not text:
            continue
        note = min(notes, key=lambda note: abs(note["start"] - time))
        if abs(note["start"] - time) > LYRIC_GAP:
            continue
        note["text"] = note.get("text", "") + text
        previous = note
        matched += 1
    return matched


def read_drums(midi):
    seconds = clock(midi)
    hits = set()
    for track in midi.tracks:
        tick = 0
        for message in track:
            tick += message.time
            if message.type != "note_on" or message.channel != DRUMS or not message.velocity:
                continue
            if message.note in DRUM_KINDS:
                hits.add((round(seconds(tick), 3), DRUM_KINDS[message.note]))
    return sorted(hits)


def voices(midi):
    for index, track in enumerate(midi.tracks):
        channels = {message.channel for message in track if message.type == "note_on"}
        for channel in sorted(channels - {DRUMS}):
            notes = track_notes(midi, index, channel)
            if notes:
                yield (index, channel), track.name, notes


def find_melody(midi, lyrics):
    best, best_fit = None, -1
    for voice, name, chords in voices(midi):
        notes = single_voice(chords)
        fit = len(notes)
        if lyrics:
            matched = add_lyrics([dict(note) for note in notes], lyrics)
            fit = matched / max(len(notes), len(lyrics))
        elif VOICE_NAME.search(name):
            fit += 1_000_000
        if fit > best_fit:
            best, best_fit = voice, fit
    if best is None:
        raise ValueError("The MIDI file has no melody.")
    return [best]


def first_program(track, channel):
    for message in track:
        if message.type == "program_change" and message.channel == channel:
            return message.program
    return 0


def repeats(notes, melody):
    sung = {(round(note["start"], 1), note["midi"] % 12) for note in melody}
    same = sum((round(note["start"], 1), note["midi"] % 12) in sung for note in notes)
    return same > 0.6 * len(notes)


def read_band(midi, chosen, melody):
    band = {}
    for voice, _, notes in voices(midi):
        track, channel = voice
        program = first_program(midi.tracks[track], channel)
        doubled = chosen and repeats(notes, melody)
        if voice in chosen or program >= FIRST_EFFECT or doubled:
            continue
        low = statistics.median(note["midi"] for note in notes) < LOWEST
        kind = BASS if low or program in BASS_PROGRAMS else CHORD
        for note in notes:
            band.setdefault((round(note["start"], 2), note["midi"]), (note, kind))
    return [band[key] for key in sorted(band)]


def spoken_notes(lyrics, notes):
    times = [time for time, text, _ in lyrics if text.strip()]
    spoken = []
    for time, following in zip(times, [*times[1:], math.inf], strict=True):
        nearest = min(notes, key=lambda note: abs(note["start"] - time))
        length = min(LONGEST_WORD, following - time)
        if length > 0.03:
            spoken.append({"midi": nearest["midi"], "start": time, "length": length})
    return spoken


def read_song(path, chosen=None, octaves=0, start=0, end=math.inf, lowest=0, free_pitch=False):
    midi = open_midi(path)
    lyrics = read_lyrics(midi)
    chosen = [tuple(voice) for voice in chosen or find_melody(midi, lyrics)]
    sung = [
        {**note, "voice": voice}
        for voice in chosen
        for note in track_notes(midi, *voice)
        if start <= note["start"] < end and note["midi"] >= lowest
    ]
    if not sung:
        raise ValueError("The chosen part of the MIDI file has no notes.")
    if free_pitch:
        lyrics = [line for line in lyrics if start <= line[0] < end]
        if not lyrics:
            raise ValueError("The chosen part of the MIDI file has no words.")
        melody = spoken_notes(lyrics, sung)
        chosen = []
    else:
        melody = single_voice(sorted(sung, key=lambda note: (note["start"], -note["midi"])))
    offset = melody[0]["start"]
    finish = melody[-1]["start"] + melody[-1]["length"] + 0.01
    band = [
        [round(note["start"] - offset, 3), round(note["length"], 3), note["midi"], kind]
        for note, kind in read_band(midi, chosen, melody)
        if offset - INTRO <= note["start"] < finish - 0.02
    ]
    drums = [
        [round(time - offset, 3), kind]
        for time, kind in read_drums(midi)
        if offset - INTRO <= time < finish
    ]
    melody = fit_range([{**note, "midi": note["midi"] + 12 * octaves} for note in melody])
    add_lyrics(melody, lyrics)
    notes = [
        {
            "midi": note["midi"],
            "start": round(note["start"] - offset, 3),
            "length": round(note["length"], 3),
            **({"text": note["text"]} if "text" in note else {}),
        }
        for note in melody
    ]
    return notes, {"drums": drums, "band": band}


def read_melody(path, chosen=None, octaves=0):
    return read_song(path, chosen, octaves)[0]


def first_bpm(path):
    for track in open_midi(path).tracks:
        for message in track:
            if message.type == "set_tempo":
                return round(mido.tempo2bpm(message.tempo))
    return 120
