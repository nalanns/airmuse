FROM python:3.13-slim

ENV PYTHONUNBUFFERED=1 WEB_ROOT=/app/web DJANGO_DB_PATH=/data/db.sqlite3

WORKDIR /app/backend

COPY backend/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY backend .
COPY web /app/web

RUN useradd --create-home airmuse && mkdir /data && chown airmuse /data
USER airmuse
VOLUME /data
EXPOSE 8000

HEALTHCHECK --interval=10s --timeout=3s --start-period=20s CMD ["python", "-c", "import urllib.request; urllib.request.urlopen(urllib.request.Request('http://127.0.0.1:8000/api/health', headers={'Host': 'localhost'}))"]

CMD ["sh", "entrypoint.sh"]
