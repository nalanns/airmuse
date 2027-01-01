import io
import json
import logging
import wave

from django.conf import settings
from django.contrib.auth import authenticate, get_user_model
from django.db import IntegrityError, transaction
from django.db.models import Max, Q
from django.http import HttpResponse
from django.shortcuts import get_object_or_404
from rest_framework import status
from rest_framework.decorators import (
    api_view,
    parser_classes,
    permission_classes,
    throttle_classes,
)
from rest_framework.exceptions import AuthenticationFailed, NotFound, ValidationError
from rest_framework.parsers import BaseParser
from rest_framework.permissions import AllowAny, IsAuthenticatedOrReadOnly
from rest_framework.response import Response
from rest_framework.throttling import ScopedRateThrottle
from rest_framework.views import APIView

from .coach.agent import CoachError, answer, coach
from .coach.speech import SpeechError, listen, speak
from .models import (
    LOGIN_CODE_LIFETIME,
    CoachTip,
    LoginCode,
    Mode,
    Score,
    SessionToken,
    Song,
    digest,
)
from .scoring import summarize
from .serializers import (
    CoachTipSerializer,
    HandRecordingSerializer,
    PlayRecordingSerializer,
    QuestionSerializer,
    RecordedSongSerializer,
    RegisterSerializer,
    ScoreSerializer,
    SongSerializer,
    SubmitScoreSerializer,
    WordsSerializer,
)

LEADERBOARD_SIZE = 20
MAX_RECORDINGS = 20
VOICE_RATE = 16000
LONGEST_VOICE = 20

log = logging.getLogger(__name__)


class AuthThrottle(ScopedRateThrottle):
    scope = "auth"

    def allow_request(self, request, view):
        view.throttle_scope = self.scope
        return super().allow_request(request, view)


class CoachThrottle(ScopedRateThrottle):
    scope = "coach"

    def allow_request(self, request, view):
        view.throttle_scope = self.scope
        return super().allow_request(request, view)


def session(user):
    return {"token": SessionToken.issue(user), "username": user.username}


@api_view(["GET"])
@permission_classes([AllowAny])
def health(request):
    return Response({"status": "ok", "version": settings.VERSION, "songs": Song.objects.count()})


@api_view(["GET"])
@permission_classes([AllowAny])
def config(request):
    return Response({"public_url": settings.PUBLIC_URL})


@api_view(["POST"])
@permission_classes([AllowAny])
@throttle_classes([AuthThrottle])
def register(request):
    form = RegisterSerializer(data=request.data)
    form.is_valid(raise_exception=True)
    try:
        with transaction.atomic():
            user = get_user_model().objects.create_user(**form.validated_data)
    except IntegrityError as error:
        raise ValidationError({"username": ["This username is taken."]}) from error
    return Response(session(user), status=status.HTTP_201_CREATED)


@api_view(["POST"])
@permission_classes([AllowAny])
@throttle_classes([AuthThrottle])
def login(request):
    username, password = request.data.get("username"), request.data.get("password")
    if not isinstance(username, str) or not isinstance(password, str):
        raise ValidationError({"detail": "Enter your username and password."})
    user = authenticate(request, username=username, password=password)
    if user is None:
        raise AuthenticationFailed("Wrong username or password.")
    return Response(session(user))


@api_view(["POST"])
def logout(request):
    request.auth.delete()
    return Response(status=status.HTTP_204_NO_CONTENT)


@api_view(["POST"])
@permission_classes([AllowAny])
@throttle_classes([AuthThrottle])
def create_login_code(request):
    login_code, secret = LoginCode.issue()
    return Response(
        {
            "code": login_code.code,
            "secret": secret,
            "expires_in": int(LOGIN_CODE_LIFETIME.total_seconds()),
        },
        status=status.HTTP_201_CREATED,
    )


@api_view(["POST"])
def approve_login_code(request, code):
    login_code = LoginCode.objects.filter(code=code).first()
    if login_code is None or login_code.expired:
        return Response({"detail": "This QR code has expired."}, status=status.HTTP_410_GONE)
    approved = LoginCode.objects.filter(pk=login_code.pk, user=None).update(user=request.user)
    if not approved:
        return Response(
            {"detail": "This QR code was already used."}, status=status.HTTP_409_CONFLICT
        )
    return Response({"status": "approved"})


@api_view(["POST"])
@permission_classes([AllowAny])
def claim_login_code(request, code):
    secret = request.data.get("secret")
    login_code = LoginCode.objects.filter(
        code=code, secret_hash=digest(secret if isinstance(secret, str) else "")
    ).first()
    if login_code is None or login_code.expired:
        return Response({"detail": "This QR code has expired."}, status=status.HTTP_410_GONE)
    if login_code.user is None:
        return Response({"status": "pending"})
    deleted, _ = LoginCode.objects.filter(pk=login_code.pk).delete()
    if not deleted:
        return Response({"detail": "This QR code was already used."}, status=status.HTTP_410_GONE)
    return Response({"status": "approved", **session(login_code.user)})


@api_view(["GET"])
def me(request):
    return Response({"username": request.user.username})


class SongList(APIView):
    permission_classes = [IsAuthenticatedOrReadOnly]

    def get(self, request):
        others = Q(slug__startswith=Song.PRACTICE)
        if request.user.is_authenticated:
            others &= ~Q(author=request.user)
        songs = Song.objects.exclude(others).select_related("author")
        return Response(SongSerializer(songs, many=True).data)

    def post(self, request):
        form = RecordedSongSerializer(data=request.data)
        form.is_valid(raise_exception=True)
        if request.user.songs.exclude(slug__startswith=Song.PRACTICE).count() >= MAX_RECORDINGS:
            raise ValidationError({"detail": f"You can keep {MAX_RECORDINGS} recordings."})
        song = form.save(author=request.user)
        return Response(SongSerializer(song).data, status=status.HTTP_201_CREATED)


@api_view(["GET"])
@permission_classes([AllowAny])
def song_music(request, song_id):
    return Response(get_object_or_404(Song, pk=song_id).music)


@api_view(["PUT"])
def song_words(request, song_id):
    editable = Q(author=request.user) | Q(slug__startswith=Song.OWN)
    song = get_object_or_404(Song.objects.filter(editable), pk=song_id)
    form = WordsSerializer(song, data=request.data)
    form.is_valid(raise_exception=True)
    return Response(SongSerializer(form.save()).data)


@api_view(["DELETE"])
def delete_song(request, song_id):
    get_object_or_404(request.user.songs, pk=song_id).delete()
    return Response(status=status.HTTP_204_NO_CONTENT)


@api_view(["GET"])
@permission_classes([AllowAny])
def leaderboard(request, song_id):
    song = get_object_or_404(Song, pk=song_id)
    mode = request.query_params.get("mode", Mode.PLAY)
    if mode not in Mode.values:
        raise ValidationError({"mode": "Unknown mode."})
    best = (
        song.scores.filter(mode=mode)
        .order_by()
        .values("user_id", "user__username")
        .annotate(points=Max("points"))
        .order_by("-points", "user__username")
    )
    rows = [
        {"rank": rank, "username": row["user__username"], "points": row["points"]}
        for rank, row in enumerate(best, start=1)
    ]
    user = request.user
    own = next((row for row in rows if row["username"] == user.username), None)
    return Response({"rows": rows[:LEADERBOARD_SIZE], "me": own})


@api_view(["POST"])
def submit_score(request):
    form = SubmitScoreSerializer(data=request.data)
    form.is_valid(raise_exception=True)
    song, mode = form.validated_data["song"], form.validated_data["mode"]
    results = form.validated_data["results"]
    wrong_taps = form.validated_data["wrong_taps"] if mode == Mode.TILES else 0
    points, accuracy = summarize(mode, results, wrong_taps)
    previous = Score.objects.filter(user=request.user, song=song, mode=mode)
    best = previous.aggregate(best=Max("points"))["best"]
    score = Score.objects.create(
        user=request.user,
        song=song,
        mode=mode,
        points=points,
        accuracy=accuracy,
        results=results,
        wrong_taps=wrong_taps,
    )
    return Response(
        {**ScoreSerializer(score).data, "personal_best": best is None or points > best},
        status=status.HTTP_201_CREATED,
    )


@api_view(["GET"])
def my_scores(request):
    scores = request.user.scores.select_related("song")[:50]
    return Response(ScoreSerializer(scores, many=True).data)


@api_view(["POST"])
@throttle_classes([CoachThrottle])
def coach_tip(request, score_id):
    score = get_object_or_404(request.user.scores.select_related("song", "user"), pk=score_id)
    if len(score.results) != len(score.song.notes):
        raise ValidationError({"detail": "Play the song again to get a tip."})
    tip = score.tips.filter(question="").select_related("practice__author").first()
    if tip is None:
        text, toolbox, by_agent = coach(score)
        tip, _ = CoachTip.objects.update_or_create(
            score=score,
            question="",
            defaults={
                "text": text,
                "practice": toolbox.practice,
                "steps": toolbox.used,
                "by_agent": by_agent,
            },
        )
    return Response(CoachTipSerializer(tip).data)


@api_view(["POST"])
@throttle_classes([CoachThrottle])
def ask_coach(request, score_id):
    score = get_object_or_404(request.user.scores.select_related("song", "user"), pk=score_id)
    form = QuestionSerializer(data=request.data)
    form.is_valid(raise_exception=True)
    question = form.validated_data["question"]
    try:
        text, toolbox = answer(score, question)
    except CoachError as error:
        log.warning("%s", error)
        return Response(
            {"detail": "The coach cannot answer questions right now."},
            status=status.HTTP_503_SERVICE_UNAVAILABLE,
        )
    tip = CoachTip.objects.create(
        score=score,
        question=question,
        text=text,
        practice=toolbox.practice,
        steps=toolbox.used,
        by_agent=True,
    )
    return Response(CoachTipSerializer(tip).data, status=status.HTTP_201_CREATED)


@api_view(["GET"])
@throttle_classes([CoachThrottle])
def coach_voice(request, tip_id):
    tip = get_object_or_404(CoachTip, pk=tip_id, score__user=request.user)
    try:
        return HttpResponse(speak(tip.text), content_type="audio/mpeg")
    except SpeechError as error:
        return Response({"detail": str(error)}, status=status.HTTP_503_SERVICE_UNAVAILABLE)


class WavParser(BaseParser):
    media_type = "audio/wav"

    def parse(self, stream, media_type=None, parser_context=None):
        return stream.read(2 * VOICE_RATE * LONGEST_VOICE + 1000)


@api_view(["POST"])
@parser_classes([WavParser])
@throttle_classes([CoachThrottle])
def write_question(request):
    try:
        with wave.open(io.BytesIO(request.data or b"")) as sound:
            shape = sound.getnchannels(), sound.getsampwidth(), sound.getframerate()
            seconds = sound.getnframes() / sound.getframerate()
    except (wave.Error, EOFError) as error:
        raise ValidationError({"detail": "Send the question as a wav file."}) from error
    if shape != (1, 2, VOICE_RATE) or seconds > LONGEST_VOICE:
        raise ValidationError({"detail": "Send at most 20 seconds of 16 kHz mono sound."})
    try:
        return Response({"text": listen(request.data)})
    except SpeechError as error:
        log.warning("%s", error)
        return Response(
            {"detail": "The coach cannot hear you right now. Type the question."},
            status=status.HTTP_503_SERVICE_UNAVAILABLE,
        )


def save_recording(folder, name, form):
    form.is_valid(raise_exception=True)
    folder.mkdir(parents=True, exist_ok=True)
    number = 1 + len(list(folder.glob(f"{name}*.json")))
    path = folder / f"{name}{number}.json"
    path.write_text(json.dumps(form.validated_data, separators=(",", ":")))
    return Response({"file": path.name}, status=status.HTTP_201_CREATED)


@api_view(["POST"])
@permission_classes([AllowAny])
def save_hand_recording(request):
    folder = settings.HAND_RECORDINGS
    if folder is None:
        raise NotFound
    return save_recording(folder, "player", HandRecordingSerializer(data=request.data))


@api_view(["POST"])
def save_play_recording(request):
    folder = settings.HAND_RECORDINGS
    if folder is None:
        raise NotFound
    return save_recording(folder / "plays", "play", PlayRecordingSerializer(data=request.data))
