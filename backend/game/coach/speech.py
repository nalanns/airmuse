import json
import urllib.error
import urllib.parse
import urllib.request
from xml.sax.saxutils import escape

from django.conf import settings

VOICE = "en-US-JennyNeural"
FORMAT = "audio-16khz-128kbitrate-mono-mp3"
LANGUAGE = "en-US"


class SpeechError(Exception):
    pass


def send(request):
    try:
        with urllib.request.urlopen(request, timeout=15) as response:
            return response.read()
    except urllib.error.HTTPError as error:
        raise SpeechError(f"Azure Speech answered {error.code}.") from error
    except OSError as error:
        raise SpeechError(f"Azure Speech could not be reached: {error}") from error


def check_keys():
    if not settings.SPEECH_KEY or not settings.SPEECH_REGION:
        raise SpeechError("Azure Speech is not set up.")


def listen(sound):
    check_keys()
    host = f"https://{settings.SPEECH_REGION}.stt.speech.microsoft.com"
    query = urllib.parse.urlencode({"language": LANGUAGE, "format": "simple"})
    request = urllib.request.Request(
        f"{host}/speech/recognition/conversation/cognitiveservices/v1?{query}",
        data=sound,
        headers={
            "Ocp-Apim-Subscription-Key": settings.SPEECH_KEY,
            "Content-Type": "audio/wav; codecs=audio/pcm; samplerate=16000",
            "Accept": "application/json",
        },
    )
    try:
        answer = json.loads(send(request))
    except ValueError as error:
        raise SpeechError("Azure Speech gave no useful answer.") from error
    return answer.get("DisplayText", "") if answer.get("RecognitionStatus") == "Success" else ""


def speak(text):
    check_keys()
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
    return send(request)
