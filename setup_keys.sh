#!/bin/sh
set -e
cd "$(dirname "$0")"
umask 077
: > keys.env

if [ -f ../mp-2/.env ] && grep -q '^SPEECH_KEY=.' ../mp-2/.env; then
  grep '^SPEECH_[A-Z]*=' ../mp-2/.env >> keys.env
  echo "Azure Speech: using the key from Mini Project 2."
fi

echo "NVIDIA key from build.nvidia.com (starts with nvapi-). You will not see it while you paste."
printf "Key: "
stty -echo
read -r key
stty echo
echo
if [ -n "$key" ]; then
  echo "COACH_KEY=$key" >> keys.env
fi

echo "Checking the keys"
set -a
. ./keys.env
set +a
cd backend
DJANGO_DEBUG=1 .venv/bin/python manage.py check_keys
