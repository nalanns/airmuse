#!/bin/sh
set -e
cd "$(dirname "$0")/backend"

if [ ! -d .venv ]; then
  python=""
  for candidate in python3.14 python3.13 python3.12 python3; do
    if command -v "$candidate" >/dev/null && "$candidate" -c 'import sys; sys.exit(sys.version_info < (3, 12))'; then
      python="$candidate"
      break
    fi
  done
  if [ -z "$python" ]; then
    echo "Python 3.12 or newer is needed. With conda: conda activate ee471-django"
    exit 1
  fi
  "$python" -m venv .venv
fi
.venv/bin/pip install --quiet --disable-pip-version-check -r requirements.txt

mkdir -p ../my_songs
if [ -f ../keys.env ]; then
  set -a
  . ../keys.env
  set +a
fi
if command -v flutter >/dev/null; then
  if [ ! -f ../web/tiles/index.html ] || [ -n "$(find ../mobile/lib ../mobile/web ../mobile/pubspec.yaml -newer ../web/tiles/index.html | head -1)" ]; then
    echo "Building the tile game for the phones. This takes a minute or two."
    sh ../build_tiles.sh || echo "The tile game could not be built. The live room uses the old phone page."
  fi
else
  echo "Flutter is not here, so the live room uses the old phone page."
fi
export DJANGO_DEBUG=1
address=$(ipconfig getifaddr en0 2>/dev/null || true)
if [ -n "$address" ]; then
  export PUBLIC_URL="http://$address:8000"
fi

.venv/bin/python manage.py migrate --no-input -v 0
.venv/bin/python manage.py load_songs
echo
echo "Open http://localhost:8000 on this computer."
echo "Phones on the same Wi-Fi use ${PUBLIC_URL:-the network address of this computer}."
echo "Press Ctrl+C to stop."
exec .venv/bin/uvicorn config.asgi:application --host 0.0.0.0 --port 8000 --log-level warning
