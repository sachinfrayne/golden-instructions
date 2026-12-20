"""Local fake API for the leak test.

Listens on 127.0.0.1 (port given as argv[1], 0 for any), writes the port to
argv[2] once listening, and appends every Authorization header it receives to
argv[3]. Answers 200 when a header is present, 401 otherwise.
"""

import http.server
import sys

PORT_FILE, LOG_FILE = sys.argv[2], sys.argv[3]


class Handler(http.server.BaseHTTPRequestHandler):
    def _handle(self):
        auth = self.headers.get("Authorization")
        if auth is not None:
            with open(LOG_FILE, "a", encoding="utf-8") as f:
                f.write(auth + "\n")
        self.send_response(200 if auth else 401)
        self.send_header("Content-Length", "0")
        self.end_headers()

    do_GET = do_POST = _handle

    def log_message(self, *args):  # keep the test output quiet
        pass


server = http.server.HTTPServer(("127.0.0.1", int(sys.argv[1])), Handler)
with open(PORT_FILE, "w", encoding="utf-8") as f:
    f.write(str(server.server_address[1]))
server.serve_forever()
