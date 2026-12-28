import json
import math
from pathlib import Path

from django.conf import settings
from django.core.management.base import BaseCommand, CommandError
from django.utils.text import slugify

from game.midi import first_bpm, read_song
from game.models import Song


class Command(BaseCommand):
    help = "Load the songs listed in songs/songs.json and the MIDI files in my_songs."

    def add_arguments(self, parser):
        parser.add_argument("--folder", type=Path, default=settings.BASE_DIR / "songs")
        parser.add_argument("--own", type=Path, default=settings.BASE_DIR.parent / "my_songs")

    def handle(self, *args, folder, own, **options):
        entries = json.loads((folder / "songs.json").read_text(encoding="utf-8"))
        for position, entry in enumerate(entries, start=1):
            try:
                self.load(folder / entry["file"], entry, position)
            except (OSError, ValueError, IndexError) as error:
                raise CommandError(f"{entry['file']}: {error}") from error
        self.load_own(own)

    def load_own(self, folder):
        slugs = []
        files = sorted(folder.iterdir()) if folder.is_dir() else []
        settings_file = folder / "songs.json"
        chosen = {}
        if settings_file.is_file():
            chosen = json.loads(settings_file.read_text(encoding="utf-8"))
        words_file = folder / "new_words.json"
        new_words = {}
        if words_file.is_file():
            new_words = json.loads(words_file.read_text(encoding="utf-8"))
        for path in files:
            if path.suffix.lower() not in (".mid", ".midi", ".kar"):
                continue
            composer, _, title = path.stem.replace("_", " ").rpartition(" - ")
            slug = f"{Song.OWN}{slugify(path.stem)}"[:50]
            entry = {"title": title[:100], "composer": composer[:100], **chosen.get(path.name, {})}
            try:
                entry |= {"slug": slug, "level": 0, "texts": new_words.get(path.name)}
                self.load(path, entry, position=0)
            except (OSError, ValueError, IndexError, EOFError) as error:
                self.stderr.write(f"Skipped {path.name}: {error}")
                continue
            slugs.append(slug)
        words_file.unlink(missing_ok=True)
        Song.objects.filter(slug__startswith=Song.OWN).exclude(slug__in=slugs).delete()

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
