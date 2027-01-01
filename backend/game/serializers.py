import secrets

from django.contrib.auth import get_user_model, password_validation
from rest_framework import serializers

from .midi import fit_range
from .models import CoachTip, Mode, Score, Song
from .scoring import WINDOW_MS

User = get_user_model()
MAX_SECONDS = 300
HAND_POINTS = 21


class RegisterSerializer(serializers.Serializer):
    username = serializers.RegexField(
        r"^[\w.-]+$",
        min_length=2,
        max_length=20,
        error_messages={"invalid": "Use only letters, numbers, dots, dashes and underscores."},
    )
    password = serializers.CharField(max_length=128, trim_whitespace=False)

    def validate_username(self, value):
        if User.objects.filter(username__iexact=value).exists():
            raise serializers.ValidationError("This username is taken.")
        return value

    def validate_password(self, value):
        password_validation.validate_password(value)
        return value


class SongSerializer(serializers.ModelSerializer):
    duration = serializers.FloatField(read_only=True)
    author = serializers.SlugRelatedField("username", read_only=True)
    has_music = serializers.SerializerMethodField()

    class Meta:
        model = Song
        fields = [
            "id",
            "slug",
            "title",
            "composer",
            "level",
            "bpm",
            "duration",
            "notes",
            "can_sing",
            "free_pitch",
            "has_music",
            "author",
        ]

    def get_has_music(self, song):
        return any(song.music.values())


class WordsSerializer(serializers.Serializer):
    texts = serializers.ListField(
        child=serializers.CharField(max_length=60, allow_null=True, trim_whitespace=False),
        max_length=2000,
    )

    def validate_texts(self, texts):
        if len(texts) != len(self.instance.notes):
            raise serializers.ValidationError("Send one text for each note of the song.")
        return texts

    def update(self, song, data):
        for note, text in zip(song.notes, data["texts"], strict=True):
            note.pop("text", None)
            if text:
                note["text"] = text
        song.save(update_fields=["notes"])
        return song


class NoteSerializer(serializers.Serializer):
    midi = serializers.IntegerField(min_value=0, max_value=127)
    start = serializers.FloatField(min_value=0, max_value=MAX_SECONDS)
    length = serializers.FloatField(min_value=0.05, max_value=30)
    text = serializers.CharField(max_length=60, required=False, trim_whitespace=False)


class RecordedSongSerializer(serializers.Serializer):
    title = serializers.CharField(max_length=100)
    notes = NoteSerializer(many=True, max_length=1000)

    def validate_notes(self, notes):
        if len(notes) < 3:
            raise serializers.ValidationError("Sing at least three notes.")
        for note, following in zip(notes, notes[1:], strict=False):
            if following["start"] < note["start"] + note["length"] - 0.002:
                raise serializers.ValidationError("The notes must follow each other.")
        return fit_range(notes)

    def create(self, data):
        return Song.objects.create(slug=f"rec-{secrets.token_hex(8)}", level=0, bpm=120, **data)


class ScoreSerializer(serializers.ModelSerializer):
    song = serializers.SlugRelatedField("title", read_only=True)

    class Meta:
        model = Score
        fields = ["id", "song", "mode", "points", "accuracy", "created_at"]


class SubmitScoreSerializer(serializers.Serializer):
    song = serializers.PrimaryKeyRelatedField(queryset=Song.objects.all())
    mode = serializers.ChoiceField(Mode.choices)
    results = serializers.ListField(child=serializers.FloatField(allow_null=True), max_length=2000)
    wrong_taps = serializers.IntegerField(min_value=0, max_value=10000, default=0)

    def validate(self, data):
        if len(data["results"]) != len(data["song"].notes):
            raise serializers.ValidationError("Send one result for each note of the song.")
        low, high = (0, 1) if data["mode"] == Mode.SING else (-WINDOW_MS, WINDOW_MS)
        if any(value is not None and not low <= value <= high for value in data["results"]):
            raise serializers.ValidationError(f"Results must be between {low} and {high}.")
        return data


class PointsField(serializers.ListField):
    child = serializers.FloatField()

    def __init__(self, **options):
        super().__init__(min_length=2 * HAND_POINTS, max_length=2 * HAND_POINTS, **options)


class HandSampleSerializer(serializers.Serializer):
    sign = serializers.CharField(max_length=20)
    round = serializers.IntegerField()
    split = serializers.ChoiceField(["train", "test"])
    side = serializers.ChoiceField(["left", "right"])
    time = serializers.FloatField()
    points = PointsField()


class HandFrameSerializer(serializers.Serializer):
    time = serializers.FloatField()
    points = PointsField(allow_null=True)


class TapsSerializer(serializers.Serializer):
    beeps = serializers.ListField(child=serializers.FloatField())
    frames = HandFrameSerializer(many=True)


class HandRecordingSerializer(serializers.Serializer):
    aspect = serializers.FloatField(min_value=0.3, max_value=4)
    samples = HandSampleSerializer(many=True, allow_empty=False)
    taps = TapsSerializer()


class PinchSerializer(serializers.Serializer):
    time = serializers.FloatField()
    lane = serializers.IntegerField()


class PlayedNoteSerializer(serializers.Serializer):
    start = serializers.FloatField()
    lane = serializers.IntegerField()
    state = serializers.CharField(max_length=10)
    error = serializers.IntegerField(allow_null=True)


class PlayRecordingSerializer(serializers.Serializer):
    song = serializers.CharField(max_length=50)
    aspect = serializers.FloatField(min_value=0.3, max_value=4)
    frames = HandFrameSerializer(many=True)
    pinches = PinchSerializer(many=True)
    notes = PlayedNoteSerializer(many=True)


class CoachTipSerializer(serializers.ModelSerializer):
    practice = SongSerializer(read_only=True)

    class Meta:
        model = CoachTip
        fields = ["id", "question", "text", "practice", "steps", "by_agent"]


class QuestionSerializer(serializers.Serializer):
    question = serializers.CharField(max_length=300)
