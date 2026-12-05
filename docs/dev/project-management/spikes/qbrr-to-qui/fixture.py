"""Local tracker, qBittorrent request recorder, and driver for the two trial pods."""

import base64
import hashlib
import http.client
import http.cookiejar
import json
import os
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlencode, urlsplit
from urllib.request import HTTPCookieProcessor, Request, build_opener

LOGIN = {key: Path("/creds", key).read_text() for key in ("username", "password")}
QBT = "http://127.0.0.1:8080"
QUI = "http://127.0.0.1:7476"
TRACKER = "http://127.0.0.1:8999"


def configure():
    salt = os.urandom(16)
    digest = hashlib.pbkdf2_hmac("sha512", LOGIN["password"].encode(), salt, 100000)
    hashed = ":".join(base64.b64encode(v).decode() for v in (salt, digest))
    path = Path("/config/qBittorrent/qBittorrent.conf")
    path.parent.mkdir(exist_ok=True)
    path.write_text(rf"""[LegalNotice]
Accepted=true
[Preferences]
WebUI\Address=127.0.0.1
WebUI\Port=8080
WebUI\LocalHostAuth=true
WebUI\Username={LOGIN["username"]}
WebUI\Password_PBKDF2="@ByteArray({hashed})"
Connection\UPnP=false
[BitTorrent]
Session\DHTEnabled=false
Session\LSDEnabled=false
Session\PeXEnabled=false
Session\Interface=lo
Session\DefaultSavePath=/config/downloads
""")


def bstring(data):
    return str(len(data)).encode() + b":" + data


def torrent(name):
    # One private 1-byte file. Neither pod has the payload or any peers.
    info = (b"d6:lengthi1e4:name" + bstring(name.encode())
            + b"12:piece lengthi16384e6:pieces" + bstring(hashlib.sha1(b"x").digest())
            + b"7:privatei1ee")
    url = f"{TRACKER}/announce".encode()
    return hashlib.sha1(info).hexdigest(), b"d8:announce" + bstring(url) + b"4:info" + info + b"e"


HASH = {name: torrent(name)[0] for name in ("healthy", "late")}
events = []


class Fixture(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass  # The trace contains only the experiment's events.

    def reply(self, body):
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        path = urlsplit(self.path).path
        if self.server.server_port == 8081:
            return self.proxy()
        if path == "/events":
            return self.reply(json.dumps(events).encode())
        if path != "/announce":
            return self.send_error(404)
        query = parse_qs(urlsplit(self.path).query, encoding="latin-1")
        infohash = query["info_hash"][0].encode("latin-1").hex()
        name = next(name for name, value in HASH.items() if value == infohash)
        failed = name == "late" and ["reannounce", HASH[name]] not in events
        events.append([name, "failed" if failed else "accepted"])
        self.reply(b"d14:failure reason12:unregisterede" if failed
                   else b"d8:intervali1800e5:peers0:e")

    def proxy(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        if urlsplit(self.path).path == "/api/v2/torrents/reannounce":
            args = parse_qs(body.decode() or urlsplit(self.path).query)
            for value in args.get("hashes", []):
                events.extend(["reannounce", h.lower()] for h in value.split("|"))
        backend = http.client.HTTPConnection("127.0.0.1", 8080, timeout=10)
        try:
            headers = dict(self.headers)
            headers["Host"] = "127.0.0.1:8080"
            backend.request(self.command, self.path, body, headers)
            response = backend.getresponse()
            payload = response.read()
            self.send_response(response.status)
            for key, value in response.getheaders():
                if key.lower() not in ("connection", "transfer-encoding", "content-length"):
                    self.send_header(key, value)
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)
        except OSError:
            self.send_error(502)
        finally:
            backend.close()

    do_POST = proxy


def serve():
    proxy = ThreadingHTTPServer(("127.0.0.1", 8081), Fixture)
    threading.Thread(target=proxy.serve_forever, daemon=True).start()
    ThreadingHTTPServer(("127.0.0.1", 8999), Fixture).serve_forever()


def trial(actor):
    # Separate cookie jars for the two applications on the shared loopback address.
    qbt, qui = (build_opener(HTTPCookieProcessor(http.cookiejar.CookieJar())) for _ in range(2))
    qui.addheaders = [("X-Requested-With", "XMLHttpRequest")]
    login = qbt.open(QBT + "/api/v2/auth/login", urlencode(LOGIN).encode(), timeout=10)
    assert login.headers.get("Set-Cookie") and qbt.open(QBT + "/api/v2/app/version").read() == b"v5.3.1"
    if actor == "qui":
        def post(path, obj):
            req = Request(QUI + path, json.dumps(obj).encode(), {"Content-Type": "application/json"})
            return json.load(qui.open(req, timeout=10))

        post("/api/auth/setup", {"username": "operator", "password": "scratch-operator-only"})
        settings = {"enabled": True, "initialWaitSeconds": 15, "reannounceIntervalSeconds": 7,
                    "maxAgeSeconds": 300, "maxRetries": 3, "monitorAll": True}
        instance = post("/api/instances", dict(LOGIN, name="scratch", host="http://127.0.0.1:8081",
                                               hasLocalFilesystemAccess=False, reannounceSettings=settings))
        assert all(instance["reannounceSettings"][k] == v for k, v in settings.items())

    for name in HASH:
        _, payload = torrent(name)
        body = (b'--spike\r\nContent-Disposition: form-data; name="torrents"; filename="trial.torrent"'
                b'\r\nContent-Type: application/x-bittorrent\r\n\r\n' + payload + b'\r\n--spike--\r\n')
        req = Request(QBT + "/api/v2/torrents/add", body,
                      {"Content-Type": "multipart/form-data; boundary=spike"})
        qbt.open(req, timeout=10).read()

    deadline = time.monotonic() + 120
    while time.monotonic() < deadline:
        trace = json.load(qbt.open(TRACKER + "/events", timeout=5))
        retries = [value for event, value in trace if event == "reannounce"]
        assert all(value == HASH["late"] for value in retries), trace
        if retries and ["late", "accepted"] in trace and ["healthy", "accepted"] in trace:
            assert trace.index(["late", "failed"]) < trace.index(["reannounce", HASH["late"]])
            if actor == "qui":
                url = f'{QUI}/api/instances/{instance["id"]}/reannounce/activity'
                activity = json.load(qui.open(url, timeout=5))
                if not any(e["hash"] == HASH["late"] and e["outcome"] == "succeeded" for e in activity):
                    time.sleep(1)
                    continue
            print(actor, "PASS", json.dumps(trace), flush=True)
            return
        time.sleep(1)
    raise SystemExit(f"{actor} timed out: {trace}")


if __name__ == "__main__":
    if sys.argv[1] == "configure":
        configure()
    elif sys.argv[1] == "serve":
        serve()
    else:
        trial(sys.argv[1])
