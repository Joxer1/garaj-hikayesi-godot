"""Loopback-only fixture for the Godot updater integration test."""
from http.server import BaseHTTPRequestHandler, HTTPServer

CHUNK = 8 * 1024 * 1024
PAYLOAD = b"MZ" + b"*" * (CHUNK + 4096 - 2)
EXPECTED = [f"bytes=0-{CHUNK-1}", f"bytes={CHUNK}-{len(PAYLOAD)-1}",
            f"bytes={CHUNK}-{len(PAYLOAD)-1}"]

class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/test" or not EXPECTED or self.headers.get("Range") != EXPECTED[0]:
            self.send_error(400)
            return
        start, end = map(int, EXPECTED.pop(0)[6:].split("-"))
        if len(EXPECTED) == 1:
            self.close_connection = True
            return
        self.send_response(206)
        self.send_header("Content-Range", f"bytes {start}-{end}/{len(PAYLOAD)}")
        self.send_header("Content-Length", str(end - start + 1))
        self.end_headers()
        self.wfile.write(PAYLOAD[start:end+1])

if __name__ == "__main__":
    HTTPServer(("127.0.0.1", 19766), Handler).serve_forever()
