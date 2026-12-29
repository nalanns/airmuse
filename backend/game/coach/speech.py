import urllib.error
import urllib.request
from xml.sax.saxutils import escape

from django.conf import settings

VOICE = "en-US-JennyNeural"
FORMAT = "audio-16khz-128kbitrate-mono-mp3"


class SpeechError(Exception):
    pass


def speak(text):
    if not settings.SPEECH_KEY or not settings.SPEECH_REGION:
        raise SpeechError("Azure Speech is not set up.")
    ssml = (
        '<speak version="1.0" xml:lang="en-US">'
        f'<voice name="{VOICE}">{escape(text)}</voice></speak>'
    )
    request = urllib.request.Request(
        f"https://{settings.SPEECH_REGION}.tts.speech.microsoft.com/cognitiveservices/v1",
        data=ssml.encode(),
        headers={
            "Ocp-Apim-Subscription-Key": settings.SPEECH_KEY,
            "Content-Type": "application/ssml+xml",
            "X-Microsoft-OutputFormat": FORMAT,
            "User-Agent": "AirMuse",
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=15) as response:
            return response.read()
    except urllib.error.HTTPError as error:
        raise SpeechError(f"Azure Speech answered {error.code}.") from error
    except OSError as error:
        raise SpeechError(f"Azure Speech could not be reached: {error}") from error
