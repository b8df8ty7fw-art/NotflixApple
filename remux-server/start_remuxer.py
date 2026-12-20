"""
Passerelle locale PINCEFLIX v2.0 : remuxe tout flux MKV en MP4 fragmenté à la volée
pour Safari iPhone/iPad, avec sélection automatique de la piste audio française (VF/VFF).
Usage : uv run --with av python start_remuxer.py
"""
import io
import json
import socket
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import av


def get_lan_ip() -> str:
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("8.8.8.8", 80))
        ip = s.getsockname()[0]
        s.close()
        return ip
    except Exception:
        return "127.0.0.1"


def pick_french_audio_stream(container):
    audio_streams = [s for s in container.streams if s.type == "audio"]
    if not audio_streams:
        return None
    for s in audio_streams:
        lang = (s.metadata.get("language") or "").lower()
        title = (s.metadata.get("title") or "").lower()
        if any(k in lang for k in ("fre", "fra", "fr")) or any(k in title for k in ("french", "français", "francais", "vff", "truefrench", "vf")):
            if "comment" not in title:
                return s
    return audio_streams[0]


class StreamingWriter(io.RawIOBase):
    def __init__(self, wfile):
        self._wfile = wfile

    def writable(self):
        return True

    def write(self, b):
        self._wfile.write(b)
        return len(b)


class RemuxHandler(BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        print(f"[Remux] {self.address_string()} - {format % args}")

    def do_OPTIONS(self):
        self.send_response(204)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "*")
        self.end_headers()

    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)
        if parsed.path == "/health":
            payload = json.dumps({"ok": True, "service": "pinceflix-remuxer", "version": "2.0.0"}).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Access-Control-Allow-Origin", "*")
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)
            return

        if parsed.path != "/remux.mp4":
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()
            self.wfile.write(b"Passerelle PINCEFLIX v2.0 MKV -> Safari active.\n")
            return

        qs = urllib.parse.parse_qs(parsed.query)
        target_url = (qs.get("url") or [""])[0]
        if not target_url.startswith(("http://", "https://")):
            self.send_error(400, "Missing url parameter")
            return

        try:
            in_container = av.open(target_url, options={"reconnect": "1", "reconnect_streamed": "1"})
        except Exception as e:
            self.send_error(502, f"Cannot open stream: {e}")
            return

        self.send_response(200)
        self.send_header("Content-Type", "video/mp4")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Cache-Control", "no-store")
        self.end_headers()

        writer = StreamingWriter(self.wfile)
        try:
            out_container = av.open(
                writer,
                mode="w",
                format="mp4",
                options={"movflags": "frag_keyframe+empty_moov+default_base_moof"},
            )
            in_v = next((s for s in in_container.streams if s.type == "video"), None)
            in_a = pick_french_audio_stream(in_container)
            out_v = out_container.add_stream(template=in_v) if in_v else None
            out_a = None
            audio_reencode = False
            if in_a:
                if in_a.codec_context.name in ("aac", "mp3", "alac"):
                    out_a = out_container.add_stream(template=in_a)
                else:
                    out_a = out_container.add_stream("aac", rate=in_a.rate or 48000)
                    out_a.bit_rate = 192000
                    audio_reencode = True

            for packet in in_container.demux([s for s in (in_v, in_a) if s is not None]):
                if packet.dts is None:
                    continue
                if packet.stream == in_v and out_v is not None:
                    packet.stream = out_v
                    out_container.mux(packet)
                elif packet.stream == in_a and out_a is not None:
                    if not audio_reencode:
                        packet.stream = out_a
                        out_container.mux(packet)
                    else:
                        for frame in packet.decode():
                            frame.pts = None
                            for enc_pkt in out_a.encode(frame):
                                out_container.mux(enc_pkt)
            out_container.close()
        except (BrokenPipeError, ConnectionResetError):
            pass
        except Exception as e:
            print(f"[Remux] Fin de flux : {e}")
        finally:
            try:
                in_container.close()
            except Exception:
                pass


if __name__ == "__main__":
    ip = get_lan_ip()
    port = 8787
    print("=" * 60)
    print(f"Passerelle PINCEFLIX MKV -> Safari prête : http://{ip}:{port}")
    print("Colle cette adresse dans PINCEFLIX -> Réglages -> Passerelle MKV -> Safari")
    print("=" * 60)
    ThreadingHTTPServer(("0.0.0.0", port), RemuxHandler).serve_forever()
