# GitHub's API, Postmark and ntfy in one, for run-ci-alert: what is under
# $STUB/api is served, a job's log by a redirect as GitHub does, and each POST
# is recorded in $STUB/posts. With $STUB/down there, the API answers 500.
import http.server
import json
import os
import pathlib

stub = pathlib.Path(os.environ["STUB"])


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        path = self.path.split("?")[0].strip("/")
        file = stub / "api" / path
        token = self.headers.get("Authorization")
        if path.endswith("/logs"):
            self.send_response(302)
            self.send_header("Location", f"/blob/{path.split('/')[-2]}")
            self.end_headers()
            return
        # the token goes to the API and not to where it redirects
        refused = path.startswith("blob/") == (token == "Bearer job-token")
        down = (stub / "down").exists()
        ok = file.is_file() and not refused and not down
        self.send_response(200 if ok else 500)
        self.end_headers()
        if ok:
            self.wfile.write(file.read_bytes())

    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"])).decode()
        with open(stub / "posts", "a") as posts:
            posts.write(json.dumps({"path": self.path, "body": body}) + "\n")
        self.send_response(200)
        self.end_headers()


server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
(stub / "port").write_text(str(server.server_port))
server.serve_forever()
