"""Append a JSONL summary of every request/response pair to /logs/requests.jsonl."""

import json
import time
from pathlib import Path

from mitmproxy import http

LOG_PATH = Path("/logs/requests.jsonl")


def response(flow: http.HTTPFlow) -> None:
    entry = {
        "ts": time.time(),
        "host": flow.request.pretty_host,
        "method": flow.request.method,
        "path": flow.request.path,
        "status": flow.response.status_code if flow.response else None,
        "req_len": len(flow.request.raw_content or b""),
        "res_len": len(flow.response.raw_content or b"") if flow.response else 0,
    }
    LOG_PATH.parent.mkdir(parents=True, exist_ok=True)
    with LOG_PATH.open("a", encoding="utf-8") as fh:
        fh.write(json.dumps(entry, ensure_ascii=False) + "\n")
