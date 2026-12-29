from django.conf import settings
from django.core.management.base import BaseCommand

from game.coach.agent import CoachError, ask
from game.coach.speech import SpeechError, speak


class Command(BaseCommand):
    help = "Check the keys of the AI coach and its voice."

    def handle(self, *args, **options):
        if settings.COACH_KEY:
            try:
                ask([{"role": "user", "content": "Say hello in one word."}])
                self.stdout.write(f"AI coach: OK ({settings.COACH_MODEL})")
            except CoachError as error:
                self.stdout.write(f"AI coach: {error}")
        else:
            self.stdout.write("AI coach: no key")
        try:
            self.stdout.write(f"Azure Speech: OK ({len(speak('Hello.'))} bytes of sound)")
        except SpeechError as error:
            self.stdout.write(f"Azure Speech: {error}")
