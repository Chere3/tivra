#!/usr/bin/env python3
import json
import os
import struct
import sys
import time
import uuid
import hmac
import hashlib
import urllib.request
import urllib.error
from pathlib import Path

BOOTSTRAP_URL = os.environ.get("TIVRA_BOOTSTRAP_ENDPOINT", "http://127.0.0.1:4242/auth/bootstrap")
EVENTS_URL = os.environ.get("TIVRA_EVENTS_ENDPOINT", "http://127.0.0.1:4242/events")
SECRET_CACHE_PATH = Path(
    os.environ.get(
        "TIVRA_NATIVE_SECRET_CACHE",
        str(Path.home() / "Library/Application Support/Tivra/native-host-secret.json"),
    )
)


def read_message():
    raw_len = sys.stdin.buffer.read(4)
    if len(raw_len) == 0:
        return None
    if len(raw_len) < 4:
        raise EOFError("incomplete native message length")
    msg_len = struct.unpack("<I", raw_len)[0]
    data = sys.stdin.buffer.read(msg_len)
    if len(data) < msg_len:
        raise EOFError("incomplete native message body")
    return json.loads(data.decode("utf-8"))


def send_message(payload):
    encoded = json.dumps(payload).encode("utf-8")
    sys.stdout.buffer.write(struct.pack("<I", len(encoded)))
    sys.stdout.buffer.write(encoded)
    sys.stdout.buffer.flush()


def _load_cached_secret():
    try:
        if SECRET_CACHE_PATH.exists():
            data = json.loads(SECRET_CACHE_PATH.read_text())
            secret = data.get("secret")
            if isinstance(secret, str) and secret:
                return secret
    except Exception:
        pass
    return None


def _save_secret(secret):
    SECRET_CACHE_PATH.parent.mkdir(parents=True, exist_ok=True)
    SECRET_CACHE_PATH.write_text(json.dumps({"secret": secret, "savedAt": int(time.time())}))


def bootstrap_secret():
    req = urllib.request.Request(BOOTSTRAP_URL, method="GET")
    with urllib.request.urlopen(req, timeout=5) as resp:
        body = resp.read().decode("utf-8")
        payload = json.loads(body)
        secret = payload.get("secret")
        if not isinstance(secret, str) or not secret:
            raise RuntimeError("bootstrap did not return a secret")
        _save_secret(secret)
        return secret


def get_secret():
    cached = _load_cached_secret()
    if cached:
        return cached
    return bootstrap_secret()


def sign_event(secret, body):
    ts = str(int(time.time()))
    nonce = str(uuid.uuid4())
    path = "/events"
    payload = f"POST\n{path}\n{ts}\n{nonce}\n{body}".encode("utf-8")
    sig = hmac.new(secret.encode("utf-8"), payload, hashlib.sha256).hexdigest()
    return ts, nonce, sig


def post_event(event):
    body = json.dumps(event, separators=(",", ":"))
    secret = get_secret()
    ts, nonce, sig = sign_event(secret, body)

    req = urllib.request.Request(EVENTS_URL, data=body.encode("utf-8"), method="POST")
    req.add_header("Content-Type", "application/json")
    req.add_header("X-Tivra-Timestamp", ts)
    req.add_header("X-Tivra-Nonce", nonce)
    req.add_header("X-Tivra-Signature", sig)

    try:
        with urllib.request.urlopen(req, timeout=5) as resp:
            response_body = resp.read().decode("utf-8")
            payload = json.loads(response_body) if response_body else {"ok": True}
            if not payload.get("ok", False):
                raise RuntimeError(payload.get("error", "event_rejected"))
            return {"ok": True}
    except urllib.error.HTTPError as e:
        if e.code in (401, 403):
            # Secret may be stale (e.g., app rotated); clear cache and retry once.
            try:
                if SECRET_CACHE_PATH.exists():
                    SECRET_CACHE_PATH.unlink()
            except Exception:
                pass
            secret = bootstrap_secret()
            ts, nonce, sig = sign_event(secret, body)
            req = urllib.request.Request(EVENTS_URL, data=body.encode("utf-8"), method="POST")
            req.add_header("Content-Type", "application/json")
            req.add_header("X-Tivra-Timestamp", ts)
            req.add_header("X-Tivra-Nonce", nonce)
            req.add_header("X-Tivra-Signature", sig)
            with urllib.request.urlopen(req, timeout=5) as resp:
                response_body = resp.read().decode("utf-8")
                payload = json.loads(response_body) if response_body else {"ok": True}
                if not payload.get("ok", False):
                    raise RuntimeError(payload.get("error", "event_rejected"))
                return {"ok": True}

        try:
            err_body = e.read().decode("utf-8")
        except Exception:
            err_body = ""
        return {"ok": False, "error": f"http_{e.code}", "details": err_body}
    except Exception as e:
        return {"ok": False, "error": str(e)}


def main():
    while True:
        try:
            msg = read_message()
            if msg is None:
                break

            # Lightweight health check path used for debugging native messaging setup.
            if isinstance(msg, dict) and msg.get("ping") is True:
                send_message({"ok": True, "pong": True, "host": "com.tivra.host"})
                continue

            result = post_event(msg)
            send_message(result)
        except Exception as e:
            send_message({"ok": False, "error": str(e)})


if __name__ == "__main__":
    main()
