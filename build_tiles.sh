#!/bin/sh
set -e
cd "$(dirname "$0")/mobile"
flutter pub get
flutter build web --release --target lib/tiles_main.dart --base-href /tiles/ \
  --no-web-resources-cdn --output ../web/tiles
cd ../web/tiles
rm -f canvaskit/*.symbols canvaskit/*/*.symbols canvaskit/skwasm* canvaskit/wimp* flutter.js.map
find . -name '*.gz' -delete
find . \( -name '*.js' -o -name '*.wasm' -o -name '*.ttf' -o -name '*.otf' \) -exec gzip -9 -k -n {} +
