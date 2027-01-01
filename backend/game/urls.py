from django.urls import path

from . import views

urlpatterns = [
    path("health", views.health),
    path("config", views.config),
    path("auth/register", views.register),
    path("auth/login", views.login),
    path("auth/logout", views.logout),
    path("auth/qr", views.create_login_code),
    path("auth/qr/<str:code>/approve", views.approve_login_code),
    path("auth/qr/<str:code>/claim", views.claim_login_code),
    path("me", views.me),
    path("me/scores", views.my_scores),
    path("songs", views.SongList.as_view()),
    path("songs/<int:song_id>", views.delete_song),
    path("songs/<int:song_id>/music", views.song_music),
    path("songs/<int:song_id>/words", views.song_words),
    path("songs/<int:song_id>/leaderboard", views.leaderboard),
    path("scores", views.submit_score),
    path("scores/<int:score_id>/coach", views.coach_tip),
    path("scores/<int:score_id>/questions", views.ask_coach),
    path("coach/listen", views.write_question),
    path("coach/<int:tip_id>/voice", views.coach_voice),
    path("hand-recordings", views.save_hand_recording),
    path("play-recordings", views.save_play_recording),
]
