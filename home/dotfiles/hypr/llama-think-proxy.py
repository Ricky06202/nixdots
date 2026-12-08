#!/usr/bin/env python3
# llama-think-proxy — reenvia 127.0.0.1:8092 -> llama-chat (127.0.0.1:8091)
# traduciendo reasoning_effort a chat_template_kwargs.enable_thinking.
#
# Por que: llama-chat arranca con el razonamiento apagado, Qwen3.5 solo entiende
# enable_thinking (llama-server ignora reasoning_effort) y el Custom Endpoint de
# Copilot no deja agregar campos al body. Con supportsReasoningEffort Copilot
# muestra un selector de nivel y manda reasoning_effort: "none" = sin pensar,
# "high" = piensa. Si el cliente ya manda enable_thinking, se respeta.
import http.client
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

UPSTREAM = ("127.0.0.1", 8091)
LISTEN = ("127.0.0.1", int(__import__("os").environ.get("PROXY_PORT", "8092")))
HOP = {"connection", "keep-alive", "transfer-encoding", "content-length", "host"}

# Ficha oficial de Qwen3.5-4B (huggingface.co/Qwen/Qwen3.5-4B), por
# (piensa, hay imagen). repetition_penalty 1.0 = default de llama-server.
_BASE = {"top_k": 20, "min_p": 0.0}
SAMPLING = {
    (False, False): {**_BASE, "temperature": 0.7, "top_p": 0.8, "presence_penalty": 1.5},  # texto
    (False, True): {**_BASE, "temperature": 0.7, "top_p": 0.8, "presence_penalty": 1.5},   # imagenes
    (True, False): {**_BASE, "temperature": 1.0, "top_p": 0.95, "presence_penalty": 1.5},  # razonando
    (True, True): {**_BASE, "temperature": 0.6, "top_p": 0.95, "presence_penalty": 0.0},   # razonando + imagen
}


def has_image(data):
    for m in data.get("messages") or []:
        c = m.get("content")
        if isinstance(c, list) and any(isinstance(p, dict) and p.get("type") in ("image_url", "input_image") for p in c):
            return True
    return False


class Proxy(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def _forward(self, body=None):
        if body is not None and self.path.rstrip("/").endswith("/chat/completions"):
            try:
                data = json.loads(body)
                # reasoning_effort (picker "Effort Level" de Copilot) -> enable_thinking.
                # Sin campo o "none"/"minimal": no piensa (igual que llama-chat solo).
                effort = data.pop("reasoning_effort", None)
                if isinstance(effort, dict):  # formato responses: {"effort": "high"}
                    effort = effort.get("effort")
                kw = data.get("chat_template_kwargs") or {}
                kw.setdefault("enable_thinking", effort not in (None, "none", "minimal"))
                data["chat_template_kwargs"] = kw
                # Muestreo recomendado por la ficha de Qwen3.5-4B segun el modo.
                # Se impone (pisa lo del cliente): Copilot/Hermes mandan valores
                # genericos que no son los de Qwen.
                data.update(SAMPLING[(bool(kw["enable_thinking"]), has_image(data))])
                body = json.dumps(data).encode()
            except ValueError:
                pass
        headers = {k: v for k, v in self.headers.items() if k.lower() not in HOP}
        if body is not None:
            headers["Content-Length"] = str(len(body))
        conn = http.client.HTTPConnection(*UPSTREAM, timeout=600)
        try:
            conn.request(self.command, self.path, body=body, headers=headers)
            resp = conn.getresponse()
        except OSError as e:
            msg = json.dumps({"error": {"code": 502, "message": f"llama-chat no responde: {e}"}}).encode()
            self.send_response(502)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(msg)))
            self.end_headers()
            self.wfile.write(msg)
            return
        self.send_response(resp.status)
        for k, v in resp.getheaders():
            if k.lower() not in HOP:
                self.send_header(k, v)
        # Siempre chunked: sirve igual para JSON normal y para streaming SSE.
        self.send_header("Transfer-Encoding", "chunked")
        self.end_headers()
        try:
            while True:
                chunk = resp.read1(65536)
                if not chunk:
                    break
                self.wfile.write(b"%x\r\n%s\r\n" % (len(chunk), chunk))
                self.wfile.flush()
            self.wfile.write(b"0\r\n\r\n")
        except (BrokenPipeError, ConnectionResetError):
            pass
        finally:
            conn.close()

    def do_GET(self):
        self._forward()

    def do_POST(self):
        n = int(self.headers.get("Content-Length") or 0)
        self._forward(self.rfile.read(n))


if __name__ == "__main__":
    ThreadingHTTPServer(LISTEN, Proxy).serve_forever()
