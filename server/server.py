"""Read-only MMCARDS1 service. Place behind an HTTPS reverse proxy."""
import argparse
import collections
import getpass
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
import re
from contextlib import ExitStack
from pathlib import Path
import secrets
import threading
import time

LIMIT = 97 * 1024 * 1024


def inspect_pack(stream):
    stat = os.fstat(stream.fileno())
    head = stream.read(28)
    size = int.from_bytes(head[24:28], "big")
    chunks = (size + 524287) // 524288
    if (not head.startswith(b"MMCARDS1") or not 0 < size <= 96 * 1024 * 1024
            or stat.st_size != 28 + size + 16 * chunks or stat.st_size > LIMIT):
        raise ValueError("Expected an exported .mmcards package")
    stream.seek(0)
    return stat


class Service(ThreadingHTTPServer):
    def __init__(self, package, password, port):
        self.package = Path(package)
        if self.package.suffix.lower() != ".mmcards" or not self.package.is_file():
            raise ValueError("Choose one exported .mmcards file")
        with self.package.open("rb") as stream:
            inspect_pack(stream)
        if not password or len(password.encode("utf-16-le")) > 256:
            raise ValueError("Use a non-empty password of at most 128 characters")
        self.secret = password.encode()
        self.lock = threading.Lock()
        self.failures = collections.deque()
        self.last = None
        self.slots = threading.BoundedSemaphore(12)
        super().__init__(("127.0.0.1", port), Handler)

    def process_request(self, request, client_address):
        if not self.slots.acquire(blocking=False):
            self.shutdown_request(request)
            return
        super().process_request(request, client_address)

    def process_request_thread(self, *args):
        try:
            super().process_request_thread(*args)
        finally:
            self.slots.release()

    def authorize(self, password):
        with self.lock:
            now = time.monotonic()
            while self.failures and self.failures[0] < now - 60:
                self.failures.popleft()
            if len(self.failures) >= 30:
                return 429
            if secrets.compare_digest(password.encode(), self.secret):
                return 200
            self.failures.append(now)
            return 401

    def digest(self, stream, stat):
        key = stat.st_dev, stat.st_ino, stat.st_mtime_ns, stat.st_size
        with self.lock:
            if not self.last or self.last[0] != key:
                digest = hashlib.sha256()
                for block in iter(lambda: stream.read(262144), b""):
                    digest.update(block)
                self.last = key, digest.hexdigest()
                stream.seek(0)
            return self.last[1]


class Handler(BaseHTTPRequestHandler):
    timeout = 15

    def log_message(self, *args):
        pass  # No credentials, addresses or request bodies in logs.

    def reply(self, status, size=0):
        self.send_response(status)
        self.send_header("Cache-Control", "no-store")
        if status != 204:
            self.send_header("Content-Length", str(size))
        if status == 200:
            self.send_header("Content-Type", "application/octet-stream")
        self.end_headers()

    def do_POST(self):
        if self.path != "/v1/cards":
            return self.reply(404)
        try:
            length = int(self.headers.get("Content-Length", "0"))
            if self.headers.get("Transfer-Encoding") or not 0 < length <= 4096:
                return self.reply(413)
            if self.headers.get_content_type() != "application/json":
                return self.reply(415)
            obj = json.loads(self.rfile.read(length).decode("utf-8"))
            if not isinstance(obj, dict) or not isinstance(obj.get("password"), str):
                return self.reply(400)
            status = self.server.authorize(obj["password"])
        except (ValueError, RecursionError, OSError):
            return self.reply(400)
        if status != 200:
            return self.reply(status)
        try:
            with ExitStack() as stack:
                stream = stack.enter_context(self.server.package.open("rb"))
                stat = inspect_pack(stream)
                current = self.server.digest(stream, stat)
                base = obj.get("sha256")
                if base == current:
                    return self.reply(204)
                if obj.get("delta") == 1 and isinstance(base, str) and re.fullmatch("[a-f0-9]{64}", base):
                    updates = self.server.package.parent / "updates"
                    patch = updates / f"{base}-{current}.mmcards"
                    try:
                        if not updates.is_symlink() and not patch.is_symlink() and patch.is_file():
                            candidate = stack.enter_context(patch.open("rb"))
                            info = inspect_pack(candidate)
                            if info.st_size < stat.st_size:
                                stream, stat = candidate, info
                    except (OSError, ValueError):
                        pass  # An incomplete companion never makes the full release unavailable.
                self.reply(200, stat.st_size)
                try:
                    for block in iter(lambda: stream.read(262144), b""):
                        self.wfile.write(block)
                except OSError:
                    return
        except (ValueError, OSError):
            self.reply(503)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package", type=Path)
    parser.add_argument("--port", type=int, default=8765)
    args = parser.parse_args()
    secret = os.environ.pop("MMCARDS_ACCESS_PASSWORD", "") or getpass.getpass("Server password: ")
    with Service(args.package, secret, args.port) as service:
        print(f"Listening on 127.0.0.1:{service.server_port} behind your HTTPS proxy", flush=True)
        try:
            service.serve_forever()
        except KeyboardInterrupt:
            pass
