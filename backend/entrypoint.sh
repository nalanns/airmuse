#!/bin/sh
set -e
python manage.py migrate --no-input
python manage.py load_songs
exec uvicorn config.asgi:application --host 0.0.0.0 --port 8000 --workers 1
