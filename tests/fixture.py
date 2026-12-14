"""Loopback-only sample endpoint. Optionally serve the packaged Web app alongside it."""
import argparse
import json
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import time


class Fixture(SimpleHTTPRequestHandler):
    def do_OPTIONS(self):
        self.send_response(204)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST")
        self.send_header("Access-Control-Allow-Headers", "Content-Type, X-Test")
        self.end_headers()

    def do_POST(self):
        size = int(self.headers.get("Content-Length", "0"))
        if self.path != "/status" or not 0 < size <= 262144:
            self.send_error(400)
            return
        payload = self.rfile.read(size).decode("utf-8")
        data = json.dumps({"method": "POST", "type": self.headers.get("Content-Type"),
                           "test": self.headers.get("X-Test"), "body": json.loads(payload)},
                          ensure_ascii=False, indent=2).encode()
        self.send_response(201)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        code, data = 200, b''
        if self.path == '/status':
            data = '{\n  "service": "RequestLab",\n  "status": "ok",\n  "message": "你好，NativeBit"\n}'.encode()
        elif self.path in ('/slow', '/timeout'):
            time.sleep(4 if self.path == '/slow' else 17)
            data = b'delayed'
        elif self.path == '/large':
            data = b'a' * (256 * 1024 + 1)
        elif self.path == '/missing':
            code, data = 404, b'not found'
        elif self.path == '/empty':
            code = 204
        elif self.directory and self.server.serve_site:
            return super().do_GET()
        else:
            code, data = 404, b'unknown route'
        self.send_response(code)
        self.send_header('Content-Type', 'text/plain; charset=utf-8')
        self.send_header('Content-Length', str(len(data)))
        self.send_header('Access-Control-Allow-Origin', '*')
        self.end_headers()
        try:
            self.wfile.write(data)
        except (BrokenPipeError, ConnectionResetError):
            pass


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--site', help='path to the packaged Web site')
    args = parser.parse_args()
    handler = partial(Fixture, directory=args.site)
    with ThreadingHTTPServer(('127.0.0.1', 36491), handler) as server:
        server.serve_site = bool(args.site)
        print('http://127.0.0.1:36491/status', flush=True)
        server.serve_forever()
