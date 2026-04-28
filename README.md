# local-proxy

A self-contained, Docker-based developer proxy that captures and decodes HTTP(S)
traffic from any client that can be pointed at a different hostname (e.g. a Roku
device, a mobile app on a debug build, a CLI under test). Built around
[mitmproxy](https://mitmproxy.org/) running in reverse mode behind
`docker compose`.

The folder is intended to be **dropped into any project** as `local-proxy/`. The
only project-specific file is `.env`.

## Why reverse mode

A standard MITM proxy needs the client to trust a custom CA so it can decrypt
HTTPS. Some clients (notably Roku) do not allow installing a custom CA, so
transparent interception fails. Reverse mode sidesteps the CA problem: the
client speaks plain HTTP to the proxy, and the proxy re-encrypts to the real
upstream over HTTPS using the system trust store. The tradeoff is that the
client app must know about the proxy and rewrite its outbound URLs.

## Prerequisites

- Docker Desktop (or any Docker Engine that supports `docker compose`).
- The client device on the same LAN as the host running Docker.

## Quick start

```sh
cd local-proxy
./start.sh
```

`start.sh` is a thin wrapper around `docker compose`. It seeds `.env` from
`.env.example` on first run, brings the stack up in the background, prints the
mitmweb URL with the current auth token, and then tails the logs. Subcommands:

- `./start.sh` — up + tail (default).
- `./start.sh down` — stop and remove containers.
- `./start.sh restart` — restart the stack.
- `./start.sh logs` — follow logs (no up).
- `./start.sh url` — print just the mitmweb URL with the current token.

If you'd rather drive `docker compose` yourself, the long form is:

```sh
cp .env.example .env
docker compose up -d
docker compose logs mitmproxy | grep -o 'http://0.0.0.0:8081/?token=[A-Za-z0-9]*'
```

To skip the token grab on every restart, set a stable `WEB_PASSWORD=<value>`
in `.env` and open `http://localhost:8081/?token=<value>`.

Smoke-test from the host (replace `8001` with whatever port you mapped):

```sh
curl -v http://localhost:8001/
```

The request shows up in mitmweb decoded as plain HTTP, and mitmweb forwards it
to the upstream over HTTPS. A JSONL summary is appended to `logs/requests.jsonl`.

## Pointing a client at the proxy

1. Find the host's LAN IP, e.g. on macOS:

   ```sh
   ipconfig getifaddr en0
   ```

2. In the client app, replace `https://<upstream-host>/...` with
   `http://<host-lan-ip>:<listen-port>/...` for each upstream you want to
   capture. Other URLs are unaffected.
3. Run the client. mitmweb shows the decoded flows.

For the AMASIAN-ROKU project specifically, the client-side toggle is the
`dev_proxy_host` flag in `manifest`. Set it to the host's LAN IP and sideload.

## Configuration reference

`.env`:

- `UPSTREAMS` — comma-separated `host:port` list. Each entry creates a reverse
  listener on `0.0.0.0:port` that forwards to `https://host`.
- `WEB_PORT` — host-side port for the mitmweb UI (default `8081`).
- `WEB_PASSWORD` — optional shared secret for the mitmweb UI. Empty leaves the
  default behaviour (a random token printed at startup).

Listen ports must fit inside the `8001-8010` range published by
`docker-compose.yml`. To use ports outside that range, edit the `ports` block in
`docker-compose.yml` to match.

## What you get out of the box

- **Decoded request/response in mitmweb's UI** at `http://localhost:8081`.
- **Flow list sorted by start time** (waterfall-ish ordering). Set via
  `view_order=time` in `entrypoint.sh`. Click any column header in the UI to
  re-sort live, or press `z` to clear the list.
- **Continuous JSONL log** of every flow at `logs/requests.jsonl` (one line per
  response, written by `addons/request_logger.py`).
- **HAR export** at `logs/flows.har`, written when the container shuts down
  (`docker compose stop` / `./start.sh down`). Open it in Chrome DevTools →
  Network → "Import HAR file" for a real waterfall view.

## Adding a custom mitmproxy addon

Drop a Python file into `addons/`. The entrypoint auto-loads every `*.py` it
finds via `mitmweb -s`. See `addons/request_logger.py` for a minimal example
that writes a JSONL summary of each request/response pair.

## Files

| Path                       | Purpose                                                                       |
| -------------------------- | ----------------------------------------------------------------------------- |
| `docker-compose.yml`       | Single `mitmproxy` service, port mappings, named volume for the generated CA. |
| `entrypoint.sh`            | Builds `--mode reverse:...` args from `UPSTREAMS`, auto-loads addons.         |
| `addons/`                  | Mounted read-only at `/addons`. Drop `*.py` files here.                       |
| `addons/request_logger.py` | Example addon: appends a JSON line per response to `/logs/requests.jsonl`.    |
| `logs/`                    | Mounted at `/logs`. Output destination for addons; gitignored.                |
| `logs/requests.jsonl`      | Continuous JSONL log written by `request_logger.py` (one line per response).  |
| `logs/flows.har`           | HAR export written by mitmproxy on shutdown; import into Chrome DevTools.     |
| `.env.example`             | Template config; copy to `.env` and edit.                                     |

## Reusing in another project

1. Copy the `local-proxy/` folder into the new project's repo.
2. `cp .env.example .env` and edit `UPSTREAMS` for the new project.
3. Wire the new client app to call `http://<host-lan-ip>:<port>` instead of
   `https://<upstream-host>` whenever a developer wants to inspect traffic.

There is nothing AMASIAN-ROKU-specific inside `local-proxy/`.

## Limits

- Clients that pin certificates won't work even with reverse mode (the client
  expects the original cert chain).
- Clients that refuse plain HTTP (e.g. HSTS-locked browsers) won't work without
  additional setup.
- Domains not listed in `UPSTREAMS` are not captured. Use multiple entries to
  cover staging variants and additional hostnames.
