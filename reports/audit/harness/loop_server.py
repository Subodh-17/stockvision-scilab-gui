"""Loopback-only fake Gemini endpoint for the F-2 audit. Binds 127.0.0.1 only.
Writes ports to ports.json and one JSON line per request to requests.jsonl.
Behaviour is chosen by a token in the request path (the "model" name)."""
import json, os, ssl, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
LOG = os.path.join(HERE, "requests.jsonl")
LOCK = threading.Lock()
PORTS = {}
OK_TEXT = "LOOPBACK AUDIT BRIEFING: deterministic text that is comfortably longer than fifty characters."


def gem(text):
    return json.dumps({"candidates": [{"content": {"parts": [{"text": text}]}}]}).encode()


class H(BaseHTTPRequestHandler):
    server_version = "AuditLoop/1"

    def log_message(self, *a):
        pass

    def _rec(self, body):
        with LOCK, open(LOG, "a", encoding="utf-8") as f:
            f.write(json.dumps({"srv": self.server.tag, "method": self.command, "path": self.path,
                                "headers": dict(self.headers.items()), "body_len": len(body),
                                "body_has_key": b"AUDITDUMMY" in body, "t": time.time()}) + "\n")

    def _send(self, code, body=b"", ctype="application/json", extra=None):
        self.send_response(code)
        if ctype:
            self.send_header("Content-Type", ctype)
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if body:
            self.wfile.write(body)

    def do_GET(self):
        self._rec(b"")
        if self.path.startswith("/__shutdown"):
            self._send(200, b"{}")
            threading.Thread(target=shutdown_all, daemon=True).start()
            return
        self._send(200, gem(OK_TEXT))

    def do_POST(self):
        n = int(self.headers.get("Content-Length", "0") or 0)
        body = self.rfile.read(n) if n else b""
        self._rec(body)
        key = self.headers.get("x-goog-api-key", "")
        p = self.path
        P2, P3 = PORTS.get("p2"), PORTS.get("p3")
        if self.server.tag != "main":
            return self._send(200, gem(OK_TEXT))
        if "m_ok" in p: return self._send(200, gem(OK_TEXT))
        if "m_text" in p: return self._send(200, gem(OK_TEXT), ctype="text/plain")
        if "m_cookie" in p: return self._send(200, gem(OK_TEXT), extra={"Set-Cookie": "sv_audit_cookie=1; Path=/"})
        if "m_403echo" in p: return self._send(403, json.dumps({"error": {"message": "API key not valid: " + key}}).encode())
        for c in (400, 401, 403, 404, 418, 429, 500, 502, 503):
            if "m_%d" % c in p: return self._send(c, json.dumps({"error": {"code": c, "message": "audit " + str(c)}}).encode())
        if "m_204" in p: return self._send(204, b"", ctype=None)
        if "m_redir307port" in p: return self._send(307, b"", extra={"Location": "http://127.0.0.1:%d/stolen" % P2})
        if "m_redir302host" in p: return self._send(302, b"", extra={"Location": "http://localhost:%d/stolen" % P2})
        if "m_badjson_partial" in p: return self._send(200, ("{ broken json near " + key[:13] + " ...").encode())
        if "m_badjson_full" in p: return self._send(200, ("{ broken json near " + key + " ...").encode())
        if "m_html" in p: return self._send(200, b"<html><body>gateway error page</body></html>", ctype="text/html")
        if "m_short" in p: return self._send(200, gem("too short"))
        if "m_nocand" in p: return self._send(200, b'{"foo": 1}')
        if "m_candstr" in p: return self._send(200, b'{"candidates": "x"}')
        if "m_textnum" in p: return self._send(200, b'{"candidates": [{"content": {"parts": [{"text": 12345}]}}]}')
        if "m_echo200" in p: return self._send(200, gem("Model echo of credential " + key + " padded to be longer than fifty characters."))
        if "m_slow" in p:
            time.sleep(4)
            return self._send(200, gem(OK_TEXT))
        return self._send(200, gem(OK_TEXT))


SERVERS = []


def shutdown_all():
    time.sleep(0.2)
    for s in SERVERS:
        s.shutdown()


def start(tag, tls=False):
    s = ThreadingHTTPServer(("127.0.0.1", 0), H)
    s.tag = tag
    if tls:
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        ctx.load_cert_chain(os.path.join(HERE, "cert.pem"), os.path.join(HERE, "key.pem"))
        s.socket = ctx.wrap_socket(s.socket, server_side=True)
    SERVERS.append(s)
    threading.Thread(target=s.serve_forever, daemon=True).start()
    return s.server_address[1]


if __name__ == "__main__":
    if os.path.exists(LOG):
        os.remove(LOG)
    PORTS["p1"] = start("main")
    PORTS["p2"] = start("redirect_target")
    PORTS["p3"] = start("tls", tls=True)
    with open(os.path.join(HERE, "ports.json"), "w") as f:
        json.dump(PORTS, f)
    print("READY", PORTS, flush=True)
    deadline = time.time() + float(sys.argv[1] if len(sys.argv) > 1 else 900)
    while time.time() < deadline and all(s.socket.fileno() != -1 for s in SERVERS):
        time.sleep(0.5)
        if not any(t.is_alive() for t in threading.enumerate() if t is not threading.current_thread()):
            break
    print("EXIT", flush=True)
