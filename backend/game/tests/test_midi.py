import tempfile
from pathlib import Path
from unittest import TestCase

import mido

from game.midi import first_bpm, read_melody, read_song


def write_midi(tracks, tempos=((0, 120),)):
    midi = mido.MidiFile(ticks_per_beat=480)
    conductor = midi.add_track()
    last = 0
    for tick, bpm in tempos:
        conductor.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(bpm), time=tick - last))
        last = tick
    for notes in tracks:
        events = []
        for note, start, length in notes:
            events.append((start, 1, "note_on", note))
            events.append((start + length, 0, "note_off", note))
        track, last = midi.add_track(), 0
        for tick, _, kind, note in sorted(events):
            track.append(mido.Message(kind, note=note, velocity=80, time=tick - last))
            last = tick
    path = Path(tempfile.mkdtemp()) / "song.mid"
    midi.save(path)
    return path


class MidiTests(TestCase):
    def test_reads_times_in_seconds(self):
        path = write_midi([[(60, 0, 480), (62, 480, 960)]])
        self.assertEqual(
            read_melody(path),
            [
                {"midi": 60, "start": 0.0, "length": 0.5},
                {"midi": 62, "start": 0.5, "length": 1.0},
            ],
        )
        self.assertEqual(first_bpm(path), 120)

    def test_follows_tempo_changes(self):
        path = write_midi([[(60, 0, 480), (62, 480, 480)]], tempos=((0, 120), (480, 60)))
        self.assertEqual([note["length"] for note in read_melody(path)], [0.5, 1.0])

    def test_picks_the_track_with_the_most_notes(self):
        path = write_midi([[(40, 0, 480)], [(60, 0, 240), (62, 240, 240)]])
        self.assertEqual([note["midi"] for note in read_melody(path)], [60, 62])

    def test_keeps_the_top_note_of_a_chord(self):
        path = write_midi([[(60, 0, 480), (64, 0, 480), (67, 0, 480), (65, 480, 480)]])
        self.assertEqual([note["midi"] for note in read_melody(path)], [67, 65])

    def test_shortens_overlapping_notes(self):
        path = write_midi([[(60, 0, 960), (62, 480, 480)]])
        self.assertEqual(read_melody(path)[0]["length"], 0.5)

    def test_moves_the_melody_into_the_playable_octaves(self):
        path = write_midi([[(96, 0, 480), (98, 480, 480)]])
        self.assertEqual([note["midi"] for note in read_melody(path)], [72, 74])

    def test_folds_a_melody_that_is_too_wide(self):
        path = write_midi([[(24, 0, 480), (60, 480, 480), (62, 960, 480), (96, 1440, 480)]])
        self.assertEqual([note["midi"] for note in read_melody(path)], [48, 60, 62, 84])

    def test_finds_the_singer_in_a_karaoke_file_with_one_track(self):
        midi = mido.MidiFile(type=0, ticks_per_beat=480)
        events = []
        for step in range(64):
            events.append((step * 120, mido.Message("note_on", note=38, channel=9)))
            events.append((step * 120 + 60, mido.Message("note_off", note=38, channel=9)))
            events.append((step * 120, mido.Message("note_on", note=45, channel=1)))
            events.append((step * 120 + 60, mido.Message("note_off", note=45, channel=1)))
        for step, (note, text) in enumerate(
            [(60, "La "), (62, "la "), (64, "la"), (65, "\r"), (65, "la "), (67, "la")]
        ):
            tick = 480 * (step if step < 3 else step - 1)
            events.append((tick, mido.MetaMessage("lyrics", text=text)))
            if text != "\r":
                events.append((tick, mido.Message("note_on", note=note, channel=3)))
                events.append((tick + 400, mido.Message("note_off", note=note, channel=3)))
        track, last = midi.add_track(), 0
        for tick, message in sorted(events, key=lambda event: event[0]):
            track.append(message.copy(time=tick - last))
            last = tick
        path = Path(tempfile.mkdtemp()) / "song.mid"
        midi.save(path)
        notes = read_melody(path)
        self.assertEqual([note["midi"] for note in notes], [60, 62, 64, 65, 67])
        self.assertEqual("".join(note["text"] for note in notes), "La la la\nla la")

    def test_prefers_a_track_named_like_a_voice_and_skips_drums(self):
        midi = mido.MidiFile(ticks_per_beat=480)
        for name, channel, note, count in (
            ("Drums", 9, 38, 50),
            ("Guitar", 1, 50, 30),
            ("Lead Vocal", 2, 64, 10),
        ):
            track = midi.add_track(name)
            for _ in range(count):
                track.append(mido.Message("note_on", note=note, channel=channel))
                track.append(mido.Message("note_off", note=note, channel=channel, time=240))
        path = Path(tempfile.mkdtemp()) / "song.mid"
        midi.save(path)
        self.assertEqual({note["midi"] for note in read_melody(path)}, {64})

    def test_reads_the_drums(self):
        midi = mido.MidiFile(ticks_per_beat=480)
        voice, drums = midi.add_track(), midi.add_track()
        voice.append(mido.Message("note_on", note=60, time=480))
        voice.append(mido.Message("note_off", note=60, time=960))
        for note in (36, 42, 38, 80):
            drums.append(mido.Message("note_on", channel=9, note=note, time=240))
        path = Path(tempfile.mkdtemp()) / "song.mid"
        midi.save(path)
        self.assertEqual(read_song(path)[1]["drums"], [[-0.25, 0], [0.0, 2], [0.25, 1]])

    def test_a_part_of_a_song_with_its_band(self):
        midi = mido.MidiFile(ticks_per_beat=480)
        voice, bass, guitar = (midi.add_track(name) for name in ("Vocals", "Bass", "Guitar"))
        bass.append(mido.Message("program_change", channel=1, program=33))
        for step in range(8):
            for track, channel, note in ((voice, 0, 60 + step), (bass, 1, 36), (guitar, 2, 64)):
                track.append(mido.Message("note_on", channel=channel, note=note, time=0))
                track.append(mido.Message("note_off", channel=channel, note=note, time=480))
        path = Path(tempfile.mkdtemp()) / "song.mid"
        midi.save(path)
        notes, music = read_song(path, start=1, end=2)
        self.assertEqual([note["midi"] for note in notes], [62, 63])
        self.assertEqual(notes[0]["start"], 0)
        self.assertEqual(music["band"][0], [-1.0, 0.5, 36, 0])
        self.assertEqual(music["band"][-1], [0.5, 0.5, 64, 1])
        self.assertEqual(len(read_song(path, [[0, 0]], lowest=64)[0]), 4)

    def test_words_without_a_melody_give_the_rhythm(self):
        midi = mido.MidiFile(ticks_per_beat=480)
        words, guitar = midi.add_track("Words"), midi.add_track("Guitar")
        for text, time in (("Title", 0), ("\\one ", 960), ("two ", 480), ("/three", 480)):
            words.append(mido.MetaMessage("text", text=text, time=time))
        words.append(mido.MetaMessage("text", text="/four", time=2400))
        words.append(mido.MetaMessage("text", text="/five", time=2400))
        for _ in range(16):
            guitar.append(mido.Message("note_on", note=55, time=0))
            guitar.append(mido.Message("note_off", note=55, time=480))
        path = Path(tempfile.mkdtemp()) / "song.kar"
        midi.save(path)
        notes, music = read_song(path, [[1, 0]], start=0.5, end=3, free_pitch=True)
        self.assertEqual([note["text"] for note in notes], ["one ", "two\n", "three"])
        self.assertEqual([note["start"] for note in notes], [0, 0.5, 1])
        self.assertEqual({note["midi"] for note in notes}, {55})
        self.assertTrue(music["band"])

    def test_chords_under_the_melody_are_left_out(self):
        midi = mido.MidiFile(ticks_per_beat=480)
        track = midi.add_track()
        for kind, note, time in (
            ("note_on", 72, 0),
            ("note_on", 48, 240),
            ("note_off", 48, 120),
            ("note_off", 72, 120),
            ("note_on", 74, 0),
            ("note_off", 74, 480),
        ):
            track.append(mido.Message(kind, note=note, time=time))
        path = Path(tempfile.mkdtemp()) / "song.mid"
        midi.save(path)
        self.assertEqual([note["midi"] for note in read_melody(path)], [72, 74])

    def test_starts_at_the_first_note(self):
        path = write_midi([[(60, 960, 480)]])
        self.assertEqual(read_melody(path)[0]["start"], 0.0)

    def test_words_follow_their_notes(self):
        midi = mido.MidiFile(ticks_per_beat=480, charset="utf-8")
        accompaniment, voice, words = midi.add_track(), midi.add_track(), midi.add_track()
        for _ in range(12):
            accompaniment.append(mido.Message("note_on", note=40, time=0))
            accompaniment.append(mido.Message("note_off", note=40, time=200))
        for note in (60, 62, 64):
            voice.append(mido.Message("note_on", note=note, time=0))
            voice.append(mido.Message("note_off", note=note, time=480))
        for text, wait in (("Üs", 0), ("kü", 480), ("dar\r", 480)):
            words.append(mido.MetaMessage("lyrics", text=text, time=wait))
        path = Path(tempfile.mkdtemp()) / "song.mid"
        midi.save(path)
        self.assertEqual(
            [(note["midi"], note["text"]) for note in read_melody(path)],
            [(60, "Üs"), (62, "kü"), (64, "dar\n")],
        )

    def test_karaoke_text_with_slashes_starts_new_lines(self):
        midi = mido.MidiFile(ticks_per_beat=480)
        track = midi.add_track()
        track.append(mido.MetaMessage("text", text="@Title"))
        for text in ("\\La ", "la ", "la", "/la ", "la ", "la"):
            track.append(mido.MetaMessage("text", text=text))
            track.append(mido.Message("note_on", note=60))
            track.append(mido.Message("note_off", note=60, time=480))
        path = Path(tempfile.mkdtemp()) / "song.kar"
        midi.save(path)
        words = "".join(note["text"] for note in read_melody(path))
        self.assertEqual(words, "La la la\nla la la")

    def test_rejects_a_file_without_notes(self):
        with self.assertRaises(ValueError):
            read_melody(write_midi([]))
