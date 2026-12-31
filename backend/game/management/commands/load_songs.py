import json
import math
from pathlib import Path

from django.conf import settings
from django.core.management.base import BaseCommand, CommandError

from game.midi import first_bpm, read_song
from game.models import Song


class Command(BaseCommand):
    help = "Load the songs listed in songs/songs.json."

    def add_arguments(self, parser):
        parser.add_argument("--folder", type=Path, default=settings.BASE_DIR / "songs")

    def handle(self, *args, folder, **options):
        entries = json.loads((folder / "songs.json").read_text(encoding="utf-8"))
        for position, entry in enumerate(entries, start=1):
            try:
                self.load(folder / entry["file"], entry, position)
            except (OSError, ValueError, IndexError) as error:
                raise CommandError(f"{entry['file']}: {error}") from error

    def load(self, path, entry, position):
        notes, music = read_song(
            path,
            entry.get("voices"),
            entry.get("octaves", 0),
            entry.get("from", 0),
            entry.get("to", math.inf),
            entry.get("lowest", 0),
            entry.get("free_pitch", False),
        )
        texts = entry.get("texts")
        if texts is None:
            old = Song.objects.filter(slug=entry["slug"]).first()
            texts = [note.get("text") for note in old.notes] if old else []
        if len(texts) == len(notes) and not any("text" in note for note in notes):
            for note, text in zip(notes, texts, strict=True):
                if text:
                    note["text"] = text
        song, created = Song.objects.update_or_create(
            slug=entry["slug"],
            defaults={
                "title": entry["title"],
                "composer": entry.get("composer", ""),
                "level": entry.get("level", 1),
                "bpm": first_bpm(path),
                "position": position,
                "can_sing": entry.get("sing", True),
                "free_pitch": entry.get("free_pitch", False),
                "notes": notes,
                "music": music,
            },
        )
        action = "Added" if created else "Updated"
        words = "with words" if any("text" in note for note in notes) else "no words"
        self.stdout.write(
            f"{action} {song.title}: {len(notes)} notes, {song.duration:.0f} s, {words}"
        )
