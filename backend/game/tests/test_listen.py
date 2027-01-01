import io
import json
import wave
from unittest.mock import patch

from django.test import override_settings

from .test_api import ApiTestCase


def sound(seconds=1, rate=16000):
    file = io.BytesIO()
    with wave.open(file, "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(rate)
        out.writeframes(bytes(2 * seconds * rate))
    return file.getvalue()


class ListenTests(ApiTestCase):
    def send(self, client, data):
        return client.generic("POST", "/api/coach/listen", data, content_type="audio/wav")

    @override_settings(SPEECH_KEY="key", SPEECH_REGION="westeurope")
    def test_a_spoken_question_becomes_text(self):
        nalan = self.sign_up()
        heard = {"RecognitionStatus": "Success", "DisplayText": "Was I late?"}
        for answer, text in ((heard, "Was I late?"), ({"RecognitionStatus": "NoMatch"}, "")):
            with patch("urllib.request.urlopen") as urlopen:
                reply = urlopen.return_value.__enter__.return_value
                reply.read.return_value = json.dumps(answer).encode()
                self.assertEqual(self.send(nalan, sound()).data, {"text": text})
            request = urlopen.call_args.args[0]
            self.assertIn("westeurope.stt.speech.microsoft.com", request.full_url)
            self.assertEqual(request.data, sound())

    def test_wrong_sound_and_missing_keys(self):
        nalan = self.sign_up()
        for wrong in (b"", b"no sound", sound(rate=8000), sound(seconds=21)):
            self.assertEqual(self.send(nalan, wrong).status_code, 400)
        self.assertEqual(self.send(nalan, sound()).status_code, 503)
        self.assertEqual(self.send(self.client, sound()).status_code, 401)
