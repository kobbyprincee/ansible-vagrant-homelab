#!/usr/bin/python3
"""Local webhook receiver that records Alertmanager notifications in journald."""

import json
import os
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer

HOST = os.environ.get("ALERT_SINK_HOST", "127.0.0.1")
PORT = int(os.environ.get("ALERT_SINK_PORT", "9095"))
MAX_BODY = 1_000_000


class Handler(BaseHTTPRequestHandler):
    def _send(self, status, body):
        data = (body + "\n").encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path == "/healthz":
            self._send(200, "ok")
        else:
            self._send(404, "not found")

    def do_POST(self):
        if self.path != "/alerts":
            self._send(404, "not found")
            return
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            self._send(400, "invalid content length")
            return
        if length < 0 or length > MAX_BODY:
            self._send(413, "payload too large")
            return
        try:
            payload = json.loads(self.rfile.read(length) or b"{}")
        except (ValueError, UnicodeDecodeError):
            self._send(400, "invalid json")
            return

        for alert in payload.get("alerts", []):
            labels = alert.get("labels") or {}
            annotations = alert.get("annotations") or {}
            record = {
                "event": "alertmanager_notification",
                "status": payload.get("status"),
                "alertname": labels.get("alertname"),
                "severity": labels.get("severity"),
                "host": labels.get("host"),
                "summary": annotations.get("summary"),
                "startsAt": alert.get("startsAt"),
                "endsAt": alert.get("endsAt"),
            }
            print(json.dumps(record, sort_keys=True), flush=True)
        self._send(200, "ok")

    def log_message(self, fmt, *args):
        print("%s - %s" % (self.address_string(), fmt % args), file=sys.stderr, flush=True)


if __name__ == "__main__":
    HTTPServer((HOST, PORT), Handler).serve_forever()
