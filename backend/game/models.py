import hashlib
import secrets
from datetime import timedelta

from django.conf import settings
from django.db import models
from django.utils import timezone

LOGIN_CODE_LIFETIME = timedelta(minutes=3)


def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()


class Mode(models.TextChoices):
    PLAY = "play"
    SING = "sing"
    TILES = "tiles"


class SessionToken(models.Model):
    user = models.ForeignKey(settings.AUTH_USER_MODEL, models.CASCADE, related_name="tokens")
    key_hash = models.CharField(max_length=64, unique=True)
    created_at = models.DateTimeField(auto_now_add=True)

    @classmethod
    def issue(cls, user):
        key = secrets.token_urlsafe(32)
        cls.objects.create(user=user, key_hash=digest(key))
        return key

    @classmethod
    def find(cls, key):
        return cls.objects.select_related("user").filter(key_hash=digest(key)).first()


class LoginCode(models.Model):
    code = models.CharField(max_length=32, unique=True)
    secret_hash = models.CharField(max_length=64)
    user = models.ForeignKey(settings.AUTH_USER_MODEL, models.CASCADE, null=True)
    expires_at = models.DateTimeField()

    @classmethod
    def issue(cls):
        cls.objects.filter(expires_at__lt=timezone.now()).delete()
        secret = secrets.token_urlsafe(32)
        login_code = cls.objects.create(
            code=secrets.token_urlsafe(12),
            secret_hash=digest(secret),
            expires_at=timezone.now() + LOGIN_CODE_LIFETIME,
        )
        return login_code, secret

    @property
    def expired(self):
        return self.expires_at <= timezone.now()


class Song(models.Model):
    OWN = "own-"
    PRACTICE = "practice-"

    slug = models.SlugField(unique=True)
    title = models.CharField(max_length=100)
    composer = models.CharField(max_length=100, blank=True)
    level = models.PositiveSmallIntegerField(default=1)
    bpm = models.PositiveSmallIntegerField()
    position = models.PositiveSmallIntegerField(default=0)
    notes = models.JSONField()
    music = models.JSONField(default=dict)
    can_sing = models.BooleanField(default=True)
    free_pitch = models.BooleanField(default=False)
    author = models.ForeignKey(
        settings.AUTH_USER_MODEL, models.CASCADE, related_name="songs", null=True
    )

    class Meta:
        ordering = ["position", "title"]

    @property
    def duration(self):
        return max(note["start"] + note["length"] for note in self.notes)


class Score(models.Model):
    user = models.ForeignKey(settings.AUTH_USER_MODEL, models.CASCADE, related_name="scores")
    song = models.ForeignKey(Song, models.CASCADE, related_name="scores")
    mode = models.CharField(max_length=8, choices=Mode)
    points = models.PositiveIntegerField()
    accuracy = models.PositiveSmallIntegerField()
    results = models.JSONField(default=list)
    wrong_taps = models.PositiveSmallIntegerField(default=0, db_default=0)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [models.Index(fields=["song", "mode", "-points"])]


class CoachTip(models.Model):
    score = models.ForeignKey(Score, models.CASCADE, related_name="tips")
    question = models.CharField(max_length=300, blank=True)
    text = models.TextField()
    practice = models.ForeignKey(Song, models.SET_NULL, null=True, related_name="+")
    steps = models.JSONField(default=list)
    by_agent = models.BooleanField()
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        constraints = [
            models.UniqueConstraint("score", condition=models.Q(question=""), name="one_first_tip")
        ]
