#!/usr/bin/env python3
"""Zero-dependency streaming backend for Gemma 4 Offline Voice.

Exposes a lightweight HTTP API backed by a local Ollama instance so iPhone,
Desktop, and Web participants can run the same Flutter app without Android ADB
or on-device .litertlm sideloading.

Usage:
    ollama pull gemma4:e2b
    python3 backend/server.py
"""

from __future__ import annotations

import json
import os
import socket
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HOST = os.environ.get("HOST", "0.0.0.0")
PORT = int(os.environ.get("PORT", "8000"))
OLLAMA_URL = os.environ.get("OLLAMA_URL", "http://127.0.0.1:11434").rstrip("/")
GEMMA_MODEL = os.environ.get("GEMMA_MODEL", "gemma4:e2b")


def get_lan_ip() -> str:
    """Return the machine's best-effort LAN IP for local Wi-Fi testing."""
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
            sock.connect(("8.8.8.8", 80))
            return sock.getsockname()[0]
    except OSError:
        return "127.0.0.1"


class GemmaBackendHandler(BaseHTTPRequestHandler):
    """HTTP handler providing /health and streaming /chat endpoints."""

    server_version = "Gemma4WorkshopBackend/1.0"

    def _send_cors_headers(self) -> None:
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")

    def _send_json(self, status: int, payload: dict) -> None:
        body = json.dumps(payload).encode("utf-8")
        self.send_response(status)
        self._send_cors_headers()
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_OPTIONS(self) -> None:  # noqa: N802
        self.send_response(204)
        self._send_cors_headers()
        self.end_headers()

    def do_GET(self) -> None:  # noqa: N802
        if self.path.rstrip("/") == "/health" or self.path == "/":
            self._handle_health()
            return
        self._send_json(404, {"error": "Not found"})

    def do_POST(self) -> None:  # noqa: N802
        if self.path.rstrip("/") == "/chat":
            self._handle_chat()
            return
        self._send_json(404, {"error": "Not found"})

    def _handle_health(self) -> None:
        try:
            req = urllib.request.Request(f"{OLLAMA_URL}/api/tags", method="GET")
            with urllib.request.urlopen(req, timeout=5) as resp:
                data = json.loads(resp.read().decode("utf-8"))
        except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as exc:
            self._send_json(
                503,
                {
                    "status": "error",
                    "model": GEMMA_MODEL,
                    "ollama_reachable": False,
                    "error": f"Cannot reach Ollama at {OLLAMA_URL}: {exc}",
                },
            )
            return

        installed_models = [m.get("name", "") for m in data.get("models", [])]
        model_installed = any(
            name == GEMMA_MODEL or name.startswith(f"{GEMMA_MODEL}:")
            for name in installed_models
        )
        self._send_json(
            200,
            {
                "status": "ok" if model_installed else "missing_model",
                "model": GEMMA_MODEL,
                "ollama_reachable": True,
                "model_installed": model_installed,
            },
        )

    def _handle_chat(self) -> None:
        try:
            content_length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            self._send_json(400, {"error": "Invalid Content-Length"})
            return

        if content_length <= 0:
            self._send_json(400, {"error": "Empty request body"})
            return

        try:
            raw_body = self.rfile.read(content_length)
            payload = json.loads(raw_body.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            self._send_json(400, {"error": "Invalid JSON body"})
            return

        prompt = str(payload.get("prompt", "")).strip()
        if not prompt:
            self._send_json(400, {"error": "Missing 'prompt'"})
            return

        temperature = float(payload.get("temperature", 0.4))
        ollama_payload = json.dumps(
            {
                "model": GEMMA_MODEL,
                "messages": [{"role": "user", "content": prompt}],
                "stream": True,
                "options": {
                    "temperature": temperature,
                    "num_predict": 512,
                },
            }
        ).encode("utf-8")

        req = urllib.request.Request(
            f"{OLLAMA_URL}/api/chat",
            data=ollama_payload,
            headers={"Content-Type": "application/json"},
            method="POST",
        )

        try:
            ollama_resp = urllib.request.urlopen(req, timeout=120)
        except urllib.error.HTTPError as exc:
            detail = exc.read().decode("utf-8", errors="replace")
            self._send_json(
                502,
                {"error": f"Ollama returned HTTP {exc.code}: {detail}"},
            )
            return
        except (urllib.error.URLError, TimeoutError) as exc:
            self._send_json(
                503,
                {"error": f"Cannot reach Ollama at {OLLAMA_URL}: {exc}"},
            )
            return

        self.send_response(200)
        self._send_cors_headers()
        self.send_header("Content-Type", "application/x-ndjson; charset=utf-8")
        self.send_header("Cache-Control", "no-cache")
        self.send_header("X-Accel-Buffering", "no")
        self.end_headers()

        try:
            with ollama_resp:
                for raw_line in ollama_resp:
                    line = raw_line.decode("utf-8", errors="replace").strip()
                    if not line:
                        continue
                    chunk = json.loads(line)
                    token = chunk.get("message", {}).get("content", "")
                    if token:
                        out = json.dumps({"token": token}) + "\n"
                        self.wfile.write(out.encode("utf-8"))
                        self.wfile.flush()
                    if chunk.get("done"):
                        done_out = json.dumps({"done": True}) + "\n"
                        self.wfile.write(done_out.encode("utf-8"))
                        self.wfile.flush()
                        break
        except (BrokenPipeError, ConnectionResetError):
            # Client disconnected mid-stream.
            return


def main() -> None:
    lan_ip = get_lan_ip()
    server = ThreadingHTTPServer((HOST, PORT), GemmaBackendHandler)
    print("Gemma 4 Workshop Backend running!")
    print(f"  Model:      {GEMMA_MODEL}")
    print(f"  Ollama:     {OLLAMA_URL}")
    print(f"  Local URL:  http://127.0.0.1:{PORT}")
    print(f"  LAN URL:    http://{lan_ip}:{PORT}  (use this on iPhone on same Wi-Fi)")
    print("Press Ctrl+C to stop.")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nShutting down backend...")
        server.server_close()


if __name__ == "__main__":
    main()
