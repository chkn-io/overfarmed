#!/bin/sh
# Writes public/config.js from the settings in Coolify, and refuses secret keys.
set -e
URL="${SUPABASE_URL:-https://supabase-game.sanmigueldeorion.com}"
KEY="${SUPABASE_ANON_KEY:-}"

if [ -z "$KEY" ]; then
  echo "SUPABASE_ANON_KEY is not set. The game will run without online play."
fi
case "$URL$KEY" in
  *[!A-Za-z0-9._:/-]*) echo "SUPABASE_URL or SUPABASE_ANON_KEY has unexpected characters."; exit 1 ;;
esac
case "$KEY" in
  sb_secret_*) echo "That is a SECRET key. Use the anon (public) key."; exit 1 ;;
  *.*.*)
    BODY=$(printf '%s' "$KEY" | cut -d. -f2 | tr '_-' '/+')
    while [ $(( ${#BODY} % 4 )) -ne 0 ]; do BODY="${BODY}="; done
    if printf '%s' "$BODY" | base64 -d 2>/dev/null | grep -Eq 'service_role|supabase_admin'; then
      echo "That is the SERVICE ROLE key. Use the anon (public) key."; exit 1
    fi ;;
esac
printf "window.GAME_CONFIG = { url: '%s', anonKey: '%s' };\n" "$URL" "$KEY" > "${CONFIG_OUT:-/usr/share/nginx/html/config.js}"
