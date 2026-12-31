import hashlib
import http.client
import json
from pathlib import Path
import tempfile
import threading
import unittest

from server import Service


def packet(data):
    return b"MMCARDS1" + bytes(16) + len(data).to_bytes(4, "big") + data + bytes(16)


class ServiceTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.path = Path(tmp.name, "demo.mmcards")
        self.path.write_bytes(packet(b"example"))
        self.server = Service(self.path, "test-only", 0)
        self.addCleanup(self.server.server_close)
        thread = threading.Thread(target=self.server.serve_forever, args=(0.02,), daemon=True)
        thread.start()
        self.addCleanup(self.server.shutdown)

    def post(self, password="test-only", digest="", path="/v1/cards", body=None):
        conn = http.client.HTTPConnection(*self.server.server_address, timeout=3)
        try:
            if body is None:
                body = json.dumps({"password": password, "sha256": digest}).encode()
            conn.request("POST", path, body, {"Content-Type": "application/json"})
            response = conn.getresponse()
            return response.status, response.read()
        finally:
            conn.close()

    def test_update(self):
        original = self.path.read_bytes()
        digest = hashlib.sha256(original).hexdigest()
        self.assertEqual(self.post("wrong", digest), (401, b""))
        self.assertEqual(self.post(), (200, original))
        self.assertEqual(self.post(digest=digest), (204, b""))
        change = self.path.with_suffix(".next")
        change.write_bytes(packet(b"new data"))
        change.replace(self.path)
        self.assertEqual(self.post(digest=digest), (200, packet(b"new data")))

    def test_reject_private_and_bad_files(self):
        for binary in [b"MMLOCAL1" + bytes(120), packet(b"short")[:-1], b""]:
            self.path.write_bytes(binary)
            self.assertEqual(self.post(), (503, b""))
            with self.assertRaises(ValueError):
                Service(self.path, "test", 0)

    def test_delta(self):
        full = self.path.read_bytes()
        base = hashlib.sha256(b"prior").hexdigest()
        current = hashlib.sha256(full).hexdigest()
        updates = self.path.parent / "updates"
        updates.mkdir()
        path = updates / f"{base}-{current}.mmcards"
        data = {"password": "test-only", "sha256": base, "delta": 1}
        request = lambda: self.post(body=json.dumps(data).encode())
        self.assertEqual(request(), (200, full))
        for invalid in [b"bad", packet(b"this patch is too large")]:
            path.write_bytes(invalid)
            self.assertEqual(request(), (200, full))
        path.write_bytes(packet(b"diff"))
        self.assertEqual(request(), (200, packet(b"diff")))
        self.assertEqual(self.post(digest=base), (200, full))
        data["password"] = "wrong"
        self.assertEqual(request(), (401, b""))
        data.update(password="test-only", sha256=current)
        self.assertEqual(request(), (204, b""))

    def test_protocol(self):
        self.assertEqual(self.post(path="/anything"), (404, b""))
        self.assertEqual(self.post(body=b"{}"), (400, b""))
        self.assertEqual(self.post(body=b"x" * 4097), (413, b""))
        for _ in range(30):
            self.assertEqual(self.post("bad"), (401, b""))
        self.assertEqual(self.post("bad"), (429, b""))


if __name__ == "__main__":
    unittest.main()
