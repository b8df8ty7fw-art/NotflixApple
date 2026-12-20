#!/usr/bin/env python3
"""
Proxy Anisette v3 local (127.0.0.1:6970) pour contourner l'erreur Apple SRP HTTP 503
(bitxeno/atvloadly#340) :
- Intercepte uniquement GET /v3/client_info pour fournir une identité moderne
  `Mac OS X;27.2.1;26B131` acceptée par gsa.apple.com.
- Relaie de façon transparente toutes les autres requêtes HTTP et WebSocket
  (/v3/provisioning_session, /, etc.) vers l'upstream Anisette v3 en TLS.
"""

import asyncio
import json
import ssl
import sys

LISTEN_HOST = "127.0.0.1"
LISTEN_PORT = 6970
UPSTREAMS = [
    ("mac-ani.jkcoxson.com", 443),
    ("ani.stikstore.app", 443),
    ("ani.sidestore.io", 443),
]

CLIENT_INFO_PAYLOAD = json.dumps(
    {
        "client_info": "<MacBookPro17,1> <Mac OS X;27.2.1;26B131> <com.apple.AuthKit/1 (com.apple.akd/1.0)>",
        "user_agent": "akd/1.0 CFNetwork/3896.200.61 Darwin/27.2.0",
    },
    separators=(",", ":"),
).encode("utf-8")

SSL_CTX = ssl.create_default_context()


async def pipe(reader: asyncio.StreamReader, writer: asyncio.StreamWriter):
    try:
        while True:
            data = await reader.read(65536)
            if not data:
                break
            writer.write(data)
            await writer.drain()
    except Exception:
        pass
    finally:
        try:
            if writer.can_write_eof():
                writer.write_eof()
        except Exception:
            pass


async def open_upstream():
    last_err = None
    for host, port in UPSTREAMS:
        try:
            r, w = await asyncio.wait_for(
                asyncio.open_connection(host, port, ssl=SSL_CTX, server_hostname=host),
                timeout=8.0,
            )
            return host, r, w
        except Exception as exc:
            last_err = exc
    raise RuntimeError(f"Aucun serveur Anisette upstream joignable: {last_err}")


async def handle_client(reader: asyncio.StreamReader, writer: asyncio.StreamWriter):
    try:
        raw_head = await asyncio.wait_for(reader.readuntil(b"\r\n\r\n"), timeout=15.0)
    except Exception:
        writer.close()
        return

    try:
        header_text = raw_head.decode("iso-8859-1")
        lines = header_text.split("\r\n")
        req_line = lines[0]
        parts = req_line.split(" ")
        if len(parts) < 2:
            writer.close()
            return
        method, path = parts[0].upper(), parts[1]
        clean_path = path.split("?", 1)[0]

        # 1) Endpoint local /health
        if method == "GET" and clean_path == "/health":
            body = json.dumps(
                {"ok": True, "proxy": "anisette-v3-modern", "upstreams": [u[0] for u in UPSTREAMS]}
            ).encode("utf-8")
            resp = (
                b"HTTP/1.1 200 OK\r\n"
                b"Content-Type: application/json\r\n"
                + f"Content-Length: {len(body)}\r\n".encode("ascii")
                + b"Connection: close\r\n\r\n"
                + body
            )
            writer.write(resp)
            await writer.drain()
            writer.close()
            return

        # 2) Interception /v3/client_info -> identité moderne Mac OS X;27.2.1 acceptée par Apple
        if method == "GET" and clean_path == "/v3/client_info":
            print(f"[AnisetteProxy] {method} {path} -> Mac OS X;27.2.1 (override)", flush=True)
            resp = (
                b"HTTP/1.1 200 OK\r\n"
                b"Content-Type: application/json\r\n"
                + f"Content-Length: {len(CLIENT_INFO_PAYLOAD)}\r\n".encode("ascii")
                + b"Connection: close\r\n\r\n"
                + CLIENT_INFO_PAYLOAD
            )
            writer.write(resp)
            await writer.drain()
            writer.close()
            return

        # 3) Relai transparent HTTP + WebSocket vers l'upstream Anisette v3
        is_ws = False
        parsed_headers = []
        for line in lines[1:]:
            if not line:
                continue
            if ":" in line:
                k, v = line.split(":", 1)
                kl = k.strip().lower()
                if kl == "upgrade" and "websocket" in v.lower():
                    is_ws = True
                parsed_headers.append((k.strip(), v.strip()))

        upstream_host, u_reader, u_writer = await open_upstream()
        print(
            f"[AnisetteProxy] {method} {path} -> {upstream_host} ({'WS' if is_ws else 'HTTP'})",
            flush=True,
        )

        out_lines = [req_line]
        for k, v in parsed_headers:
            kl = k.lower()
            if kl == "host":
                continue
            if not is_ws and kl == "connection":
                continue
            out_lines.append(f"{k}: {v}")
        out_lines.append(f"Host: {upstream_host}")
        if not is_ws:
            out_lines.append("Connection: close")
        out_head = ("\r\n".join(out_lines) + "\r\n\r\n").encode("iso-8859-1")

        u_writer.write(out_head)
        await u_writer.drain()

        t1 = asyncio.create_task(pipe(reader, u_writer))
        t2 = asyncio.create_task(pipe(u_reader, writer))
        if is_ws:
            await asyncio.gather(t1, t2, return_exceptions=True)
        else:
            # Attendre la fin de la réponse upstream (Connection: close), puis couper le pipe client
            await t2
            t1.cancel()
            try:
                await t1
            except Exception:
                pass
        try:
            u_writer.close()
        except Exception:
            pass
    except Exception as exc:
        print(f"[AnisetteProxy] Erreur: {exc}", flush=True)
        try:
            msg = f"Proxy error: {exc}".encode("utf-8")
            writer.write(
                b"HTTP/1.1 502 Bad Gateway\r\n"
                + f"Content-Length: {len(msg)}\r\n".encode("ascii")
                + b"Connection: close\r\n\r\n"
                + msg
            )
            await writer.drain()
        except Exception:
            pass
    finally:
        try:
            writer.close()
        except Exception:
            pass


async def main():
    server = await asyncio.start_server(handle_client, LISTEN_HOST, LISTEN_PORT)
    print(
        f"[AnisetteProxy] En écoute sur http://{LISTEN_HOST}:{LISTEN_PORT} -> {UPSTREAMS[0][0]}",
        flush=True,
    )
    async with server:
        await server.serve_forever()


if __name__ == "__main__":
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        sys.exit(0)
