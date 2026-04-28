#!/bin/sh
set -e

ARGS="--web-host 0.0.0.0 --web-port 8081"

# Sort the flow list by start time so it reads top-to-bottom like a waterfall.
ARGS="$ARGS --set view_order=time"

# WEB_PASSWORD is an optional fixed token for the mitmweb UI. When empty,
# mitmweb generates a random token at startup (printed in the logs).
ARGS="$ARGS --set web_password=${WEB_PASSWORD:-}"

# Built-in HAR export: writes /logs/flows.har on shutdown. Open in Chrome
# DevTools (Network → "Import HAR file") for a waterfall view.
ARGS="$ARGS --set hardump=/logs/flows.har"

if [ -n "$UPSTREAMS" ]; then
  OLDIFS=$IFS
  IFS=','
  for entry in $UPSTREAMS; do
    host=${entry%%:*}
    port=${entry##*:}
    if [ -z "$host" ] || [ -z "$port" ] || [ "$host" = "$port" ]; then
      echo "local-proxy: skipping malformed UPSTREAMS entry '$entry' (expected host:port)" >&2
      continue
    fi
    echo "local-proxy: reverse https://$host -> 0.0.0.0:$port"
    ARGS="$ARGS --mode reverse:https://$host@$port"
  done
  IFS=$OLDIFS
else
  echo "local-proxy: UPSTREAMS is empty; mitmweb will run with no reverse listeners" >&2
fi

if [ -d /addons ]; then
  for f in /addons/*.py; do
    [ -e "$f" ] || continue
    echo "local-proxy: loading addon $f"
    ARGS="$ARGS -s $f"
  done
fi

echo "local-proxy: exec mitmweb $ARGS"
exec mitmweb $ARGS
