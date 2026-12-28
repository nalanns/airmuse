from rest_framework import authentication, exceptions

from .models import SessionToken


class SessionTokenAuthentication(authentication.BaseAuthentication):
    keyword = "Bearer"

    def authenticate(self, request):
        parts = request.headers.get("Authorization", "").split()
        if len(parts) != 2 or parts[0] != self.keyword:
            return None
        token = SessionToken.find(parts[1])
        if token is None or not token.user.is_active:
            raise exceptions.AuthenticationFailed("Please sign in again.")
        return token.user, token

    def authenticate_header(self, request):
        return self.keyword
