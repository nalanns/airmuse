#!/bin/sh
set -e

address="$1"
key="$2"
user="${3:-azureuser}"
if [ -z "$address" ] || [ -z "$key" ]; then
  echo "Usage: sh deploy.sh <server address> <ssh key file> [user]"
  exit 1
fi

cd "$(dirname "$0")"
echo "Sending the code to $address"
COPYFILE_DISABLE=1 tar czf - --exclude '*.bak' --exclude 'backend/songs/words.txt' --exclude .venv --exclude __pycache__ --exclude '*.sqlite3*' \
  backend web compose.yaml Caddyfile .dockerignore |
  ssh -i "$key" "$user@$address" "
    set -e
    mkdir -p airmuse
    cd airmuse
    rm -rf backend web
    tar xzf -
    chmod -R u=rwX,go=rX backend web
    if [ ! -f .env ]; then
      echo DJANGO_SECRET_KEY=\$(openssl rand -hex 32) > .env
      chmod 600 .env
    fi
    sed -i '/^SITE_ADDRESS=/d' .env
    echo SITE_ADDRESS=$address >> .env
    docker compose up --build --detach --wait
    docker image prune --force > /dev/null
  "

if [ -f keys.env ]; then
  echo "Sending the keys"
  ssh -i "$key" "$user@$address" "umask 077; cat > airmuse/keys.env; cd airmuse; docker compose up --detach --wait" < keys.env
fi

echo "Waiting for https://$address"
for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do
  if curl --fail --silent --max-time 10 "https://$address/api/health"; then
    echo
    echo "Ready: https://$address"
    exit 0
  fi
  sleep 5
done
echo "The server runs, but https is not ready. Check that ports 80 and 443 are open."
exit 1
