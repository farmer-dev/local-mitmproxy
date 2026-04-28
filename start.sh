#!/bin/sh
# Convenience launcher for local-proxy. Brings the stack up in the background,
# prints the host's LAN IP, the mitmweb URL (with auth token), and tails logs.
#
# Usage:
#   ./start.sh           # up + show URL + tail logs
#   ./start.sh down      # tear the stack down
#   ./start.sh restart   # restart the stack
#   ./start.sh logs      # follow logs (no up)
#   ./start.sh url       # just print the mitmweb URL with the current token

set -e

DIR=$(cd "$(dirname "$0")" && pwd)
cd "$DIR"

if ! command -v docker >/dev/null 2>&1; then
  echo "error: docker not found in PATH" >&2
  exit 1
fi

cmd=${1:-up}

case "$cmd" in
  down)
    exec docker compose down
    ;;
  logs)
    exec docker compose logs -f
    ;;
  url)
    url=$(docker compose logs --no-color mitmproxy 2>/dev/null \
      | grep -o 'http://0.0.0.0:8081/?token=[A-Za-z0-9]*' \
      | tail -1 \
      | sed 's|0\.0\.0\.0|localhost|')
    if [ -z "$url" ]; then
      echo "error: no mitmweb token found in logs (is the stack up?)" >&2
      exit 1
    fi
    echo "$url"
    exit 0
    ;;
  up|restart)
    if [ ! -f .env ]; then
      cp .env.example .env
      echo "local-proxy: created .env from .env.example — edit it to change UPSTREAMS"
    fi

    if [ "$cmd" = "restart" ]; then
      docker compose restart
    else
      docker compose up -d
    fi

    # mitmweb takes a moment to print the token line
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      url=$(docker compose logs --no-color mitmproxy 2>/dev/null \
        | grep -o 'http://0.0.0.0:8081/?token=[A-Za-z0-9]*' \
        | tail -1 \
        | sed 's|0\.0\.0\.0|localhost|')
      [ -n "$url" ] && break
      sleep 1
    done

    lan_ip=""
    if command -v ipconfig >/dev/null 2>&1; then
      lan_ip=$(ipconfig getifaddr en0 2>/dev/null || true)
      [ -z "$lan_ip" ] && lan_ip=$(ipconfig getifaddr en1 2>/dev/null || true)
    fi
    if [ -z "$lan_ip" ] && command -v hostname >/dev/null 2>&1; then
      lan_ip=$(hostname -I 2>/dev/null | awk '{print $1}')
    fi

    echo
    echo "local-proxy is up."
    [ -n "$url" ]    && echo "  mitmweb UI: $url"
    [ -n "$lan_ip" ] && echo "  LAN IP:     $lan_ip   (use this for a project's dev_proxy_host)"
    echo "  tail logs:  ./start.sh logs"
    echo "  stop:       ./start.sh down"
    echo

    exec docker compose logs -f
    ;;
  *)
    echo "usage: $0 [up|down|restart|logs|url]" >&2
    exit 2
    ;;
esac
