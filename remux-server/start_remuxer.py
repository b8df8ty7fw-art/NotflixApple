"""
Serveur Apple HLS PINCEFLIX v2.5 (Démarrage ultra-rapide + Local PC + Cloud Gratuit) :
- Résout les redirections (StremThru/Comet/Torrentio/UwU -> URL CDN directe AllDebrid) en cache.
- Probe ultra-rapide (500 Ko / 0,5 s) + copie audio AAC directe sans réencodage quand compatible.
- Segments courts (-hls_init_time 1 -hls_time 2) + #EXT-X-START:TIME-OFFSET=0 -> démarrage 3x plus rapide !
- Exécute ffmpeg dans cwd=sdir (zéro 404 init.mp4 / sub_*.vtt) + proxy CORS /proxy/sub.
"""
import hashlib
import json
import mimetypes
import os
import pathlib
import shutil
import socket
import subprocess
import tempfile
import threading
import time
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import av

try:
    import imageio_ffmpeg
    FFMPEG_EXE = shutil.which("ffmpeg") or imageio_ffmpeg.get_ffmpeg_exe()
except Exception:
    FFMPEG_EXE = shutil.which("ffmpeg") or "ffmpeg"

ROOT_DIR = pathlib.Path(__file__).resolve().parent.parent
DOCS_DIR = ROOT_DIR / "docs"
HLS_ROOT = pathlib.Path(tempfile.gettempdir()) / "pinceflix_hls_sessions"
HLS_ROOT.mkdir(parents=True, exist_ok=True)

SESSIONS_LOCK = threading.Lock()
SESSIONS: dict[str, dict] = {}
PROBE_CACHE: dict[str, tuple[float, dict]] = {}
REDIRECT_CACHE: dict[str, tuple[float, str]] = {}

TEXT_SUB_CODECS = {"subrip", "srt", "ass", "ssa", "webvtt", "mov_text", "text", "utf8"}

LANG_LABELS = {
    "fre": "Français",
    "fra": "Français",
    "fr": "Français",
    "jpn": "Japonais (VO)",
    "ja": "Japonais (VO)",
    "eng": "Anglais",
    "en": "Anglais",
    "kor": "Coréen",
    "ko": "Coréen",
    "spa": "Espagnol",
    "es": "Espagnol",
    "ger": "Allemand",
    "deu": "Allemand",
    "ita": "Italien",
    "por": "Portugais",
    "und": "Piste originale",
}


def get_lan_ip() -> str:
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("8.8.8.8", 80))
        ip = s.getsockname()[0]
        s.close()
        return ip
    except Exception:
        return "127.0.0.1"


def resolve_direct_url(url: str) -> str:
    """Suit les redirections 301/302 (Torrentio/Comet/StremThru/UwU -> CDN AllDebrid) en 1 passe rapide."""
    cached = REDIRECT_CACHE.get(url)
    if cached and (time.time() - cached[0] < 300):
        return cached[1]
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0", "Range": "bytes=0-1"})
        with urllib.request.urlopen(req, timeout=8) as resp:
            final_url = resp.geturl() or url
            REDIRECT_CACHE[url] = (time.time(), final_url)
            return final_url
    except Exception:
        return url


def is_french_meta(lang: str, title: str) -> bool:
    l = (lang or "").lower()
    t = (title or "").lower()
    return (
        any(k in l for k in ("fre", "fra", "fr"))
        or any(k in t for k in ("french", "français", "francais", "vff", "truefrench", "vf", "fr "))
    ) and "comment" not in t


def format_track_label(lang: str, title: str, idx: int, kind: str = "Audio") -> str:
    l = (lang or "").strip().lower()
    t = (title or "").strip()
    base = LANG_LABELS.get(l, l.upper() if l else f"{kind} #{idx + 1}")
    if t and t.lower() not in (base.lower(), l):
        return f"{base} — {t[:34]}"
    return base


def probe_media(direct_url: str) -> dict:
    """Analyse rapide du flux distant (codec vidéo, pix_fmt, pistes audio et sous-titres texte)."""
    cached = PROBE_CACHE.get(direct_url)
    if cached and (time.time() - cached[0] < 600):
        return cached[1]

    info = {
        "v_codec": "unknown",
        "pix_fmt": "unknown",
        "has_audio": False,
        "default_audio_idx": 0,
        "audio_tracks": [],
        "subtitle_tracks": [],
        "duration": 0.0,
    }
    try:
        container = av.open(
            direct_url,
            options={
                "reconnect": "1",
                "reconnect_streamed": "1",
                "user_agent": "Mozilla/5.0",
                "probesize": "500000",
                "analyzeduration": "500000",
            },
            timeout=8.0,
        )
        try:
            if container.duration:
                info["duration"] = container.duration / 1_000_000.0
            v_streams = [s for s in container.streams if s.type == "video"]
            if v_streams:
                v0 = v_streams[0]
                info["v_codec"] = (v0.codec_context.name or "unknown").lower()
                info["pix_fmt"] = (v0.codec_context.pix_fmt or "unknown").lower()

            a_streams = [s for s in container.streams if s.type == "audio"]
            if a_streams:
                info["has_audio"] = True
                tracks = []
                fr_idx = None
                for i, s in enumerate(a_streams):
                    lang = (s.metadata.get("language") or "").lower()
                    title = (s.metadata.get("title") or "").strip()
                    a_codec = (s.codec_context.name or "").lower()
                    a_ch = int(getattr(s.codec_context, "channels", 0) or 0)
                    label = format_track_label(lang, title, i, "Audio")
                    tracks.append({
                        "index": i,
                        "lang": lang or "und",
                        "title": title,
                        "label": label,
                        "codec": a_codec,
                        "channels": a_ch,
                    })
                    if fr_idx is None and is_french_meta(lang, title):
                        fr_idx = i
                info["audio_tracks"] = tracks
                info["default_audio_idx"] = fr_idx if fr_idx is not None else 0

            s_streams = [s for s in container.streams if s.type == "subtitle"]
            sub_tracks = []
            for i, s in enumerate(s_streams):
                codec = (s.codec_context.name or "").lower()
                if codec not in TEXT_SUB_CODECS:
                    continue
                lang = (s.metadata.get("language") or "").lower()
                title = (s.metadata.get("title") or "").strip()
                is_fr = is_french_meta(lang, title)
                is_forced = any(k in title.lower() for k in ("forced", "forcé", "signs", "songs"))
                label = format_track_label(lang, title, i, "Sous-titre") + " (MKV)"
                sub_tracks.append({
                    "index": i,
                    "lang": lang or "und",
                    "title": title,
                    "label": label,
                    "codec": codec,
                    "isFrench": is_fr,
                    "isForced": is_forced,
                })
            sub_tracks.sort(key=lambda x: (0 if (x["isFrench"] and not x["isForced"]) else (1 if x["isFrench"] else 2), x["index"]))
            info["subtitle_tracks"] = sub_tracks
        finally:
            container.close()
    except Exception as e:
        print(f"[Probe] Avertissement : {e}")

    PROBE_CACHE[direct_url] = (time.time(), info)
    return info


def stop_session(sid: str):
    sess = SESSIONS.pop(sid, None)
    if not sess:
        return
    proc = sess.get("proc")
    if proc and proc.poll() is None:
        try:
            proc.terminate()
            proc.wait(timeout=2)
        except Exception:
            try:
                proc.kill()
            except Exception:
                pass
    lf = sess.get("log_file")
    if lf:
        try:
            lf.close()
        except Exception:
            pass
    sdir = sess.get("dir")
    if sdir and pathlib.Path(sdir).exists():
        shutil.rmtree(sdir, ignore_errors=True)


def cleanup_old_sessions(keep_sid: str | None = None):
    now = time.time()
    ordered = sorted(SESSIONS.items(), key=lambda kv: kv[1].get("last_access", 0))
    to_remove = []
    for sid, s in ordered:
        if sid == keep_sid:
            continue
        if now - s.get("last_access", 0) > 600:
            to_remove.append(sid)
    # Garde jusqu'à 3 sessions récentes pour éviter de couper une lecture en cours lors d'un changement
    remaining = [sid for sid, _ in ordered if sid != keep_sid and sid not in to_remove]
    while len(remaining) > 2:
        to_remove.append(remaining.pop(0))
    for sid in to_remove:
        stop_session(sid)


def start_hls_session(url: str, audio_idx: int | None = None, start_sec: float = 0.0) -> dict:
    direct_url = resolve_direct_url(url)
    info = probe_media(direct_url)
    tracks = info["audio_tracks"]
    sub_tracks = info["subtitle_tracks"]
    chosen_audio = info["default_audio_idx"]
    if audio_idx is not None and 0 <= audio_idx < max(len(tracks), 1):
        chosen_audio = audio_idx
    start_sec = max(0.0, float(start_sec or 0.0))

    key_str = f"{url}|a={chosen_audio}|t={int(start_sec)}"
    sid = hashlib.sha1(key_str.encode("utf-8")).hexdigest()[:12]

    with SESSIONS_LOCK:
        existing = SESSIONS.get(sid)
        if existing:
            playlist = pathlib.Path(existing["dir"]) / "index.m3u8"
            proc = existing.get("proc")
            if playlist.exists() and (proc is None or proc.poll() is None or "#EXT-X-ENDLIST" in playlist.read_text(errors="ignore")):
                existing["last_access"] = time.time()
                return existing
            stop_session(sid)

    sdir = HLS_ROOT / sid
    if sdir.exists():
        shutil.rmtree(sdir, ignore_errors=True)
    sdir.mkdir(parents=True, exist_ok=True)
    playlist_path = sdir / "index.m3u8"

    v_codec = info["v_codec"]
    pix_fmt = info["pix_fmt"]
    chosen_track_meta = tracks[chosen_audio] if 0 <= chosen_audio < len(tracks) else {}
    # Si la piste audio est déjà en AAC stéréo/mono, copie directe sans réencodage (démarrage quasi instantané !)
    if chosen_track_meta.get("codec") == "aac" and 0 < int(chosen_track_meta.get("channels") or 0) <= 2:
        audio_args = ["-c:a", "copy"]
    else:
        audio_args = ["-c:a", "aac", "-ac", "2", "-b:a", "192k", "-ar", "48000"]

    cmd = [
        FFMPEG_EXE,
        "-hide_banner",
        "-loglevel", "warning",
        "-probesize", "500000",
        "-analyzeduration", "500000",
        "-fflags", "+nobuffer+genpts",
        "-reconnect", "1",
        "-reconnect_streamed", "1",
        "-reconnect_delay_max", "5",
        "-user_agent", "Mozilla/5.0",
    ]
    if start_sec >= 2.0:
        cmd += ["-ss", f"{start_sec:.2f}"]
    cmd += ["-i", direct_url]

    # Sortie 1 : Flux vidéo + audio Apple HLS (chemins relatifs car cwd=sdir => init.mp4 TOUJOURS dans sdir !)
    cmd += ["-map", "0:v:0"]
    if info["has_audio"]:
        cmd += ["-map", f"0:a:{chosen_audio}"]
    else:
        cmd += ["-map", "0:a:0?"]
    cmd += ["-avoid_negative_ts", "make_zero"]

    need_init_mp4 = False
    if v_codec == "h264" and pix_fmt in ("yuv420p", "yuvj420p"):
        mode = "copy-h264"
        cmd += [
            "-c:v", "copy",
            "-bsf:v", "h264_mp4toannexb",
            *audio_args,
            "-f", "hls",
            "-hls_init_time", "1",
            "-hls_time", "2",
            "-hls_list_size", "0",
            "-hls_playlist_type", "event",
            "-hls_flags", "independent_segments+temp_file",
            "-hls_segment_filename", "seg_%05d.ts",
            "index.m3u8",
        ]
    elif v_codec in ("hevc", "h265"):
        mode = "copy-hevc"
        need_init_mp4 = True
        cmd += [
            "-c:v", "copy",
            "-tag:v", "hvc1",
            *audio_args,
            "-f", "hls",
            "-hls_init_time", "1",
            "-hls_time", "2",
            "-hls_list_size", "0",
            "-hls_playlist_type", "event",
            "-hls_segment_type", "fmp4",
            "-hls_fmp4_init_filename", "init.mp4",
            "-hls_flags", "independent_segments+temp_file",
            "-hls_segment_filename", "seg_%05d.m4s",
            "index.m3u8",
        ]
    else:
        mode = f"transcode-h264({v_codec}/{pix_fmt})"
        cmd += [
            "-c:v", "libx264",
            "-preset", "ultrafast",
            "-tune", "zerolatency",
            "-crf", "22",
            "-pix_fmt", "yuv420p",
            "-profile:v", "high",
            "-level", "4.1",
            "-g", "48",
            "-keyint_min", "24",
            *audio_args,
            "-f", "hls",
            "-hls_init_time", "1",
            "-hls_time", "2",
            "-hls_list_size", "0",
            "-hls_playlist_type", "event",
            "-hls_flags", "independent_segments+temp_file",
            "-hls_segment_filename", "seg_%05d.ts",
            "index.m3u8",
        ]

    # Extraction simultanée des jusqu'à 3 premières pistes texte intégrées au MKV (FR en priorité)
    extracted_subs = []
    for st in sub_tracks[:3]:
        sub_fname = f"sub_{st['index']}.vtt"
        cmd += [
            "-map", f"0:s:{st['index']}",
            "-c:s", "webvtt",
            "-f", "webvtt",
            sub_fname,
        ]
        extracted_subs.append({
            "index": st["index"],
            "lang": st["lang"],
            "label": st["label"],
            "isFrench": st["isFrench"],
            "isForced": st["isForced"],
            "url": f"/hls/{sid}/{sub_fname}",
        })

    print(f"[HLS] Session {sid} | mode={mode} | audio=#{chosen_audio} | subs={len(extracted_subs)} | ss={start_sec:.1f}s")
    log_path = sdir / "ffmpeg.log"
    log_file = open(log_path, "wb")
    proc = subprocess.Popen(cmd, cwd=str(sdir), stdout=subprocess.DEVNULL, stderr=log_file)

    sess = {
        "id": sid,
        "url": url,
        "dir": str(sdir),
        "proc": proc,
        "log_file": log_file,
        "mode": mode,
        "selected_audio": chosen_audio,
        "audio_tracks": tracks,
        "subtitle_tracks": extracted_subs,
        "start_sec": start_sec,
        "duration": info["duration"],
        "last_access": time.time(),
    }

    deadline = time.time() + 22.0
    ready = False
    while time.time() < deadline:
        if playlist_path.exists():
            txt = playlist_path.read_text(encoding="utf-8", errors="ignore")
            has_seg = "seg_00000." in txt
            has_init = (not need_init_mp4) or (sdir / "init.mp4").is_file()
            if has_seg and has_init:
                ready = True
                break
        if proc.poll() is not None:
            break
        time.sleep(0.10)

    if not ready:
        err_tail = ""
        try:
            log_file.flush()
            err_tail = log_path.read_text(encoding="utf-8", errors="ignore")[-400:]
        except Exception:
            pass
        if proc.poll() is None:
            try:
                proc.terminate()
                proc.wait(timeout=2)
            except Exception:
                proc.kill()
        try:
            log_file.close()
        except Exception:
            pass
        shutil.rmtree(sdir, ignore_errors=True)
        # Si -ss a échoué, retente proprement à t=0 avant d'abandonner !
        if start_sec >= 2.0:
            print(f"[HLS] Reprise ss={start_sec}s échouée, repli sur t=0s...")
            return start_hls_session(url, audio_idx=audio_idx, start_sec=0.0)
        print(f"[HLS] Échec démarrage session {sid}: {err_tail}")
        raise RuntimeError(f"HLS non démarré ({mode}): {err_tail.strip() or 'flux inaccessible'}")

    with SESSIONS_LOCK:
        SESSIONS[sid] = sess
        cleanup_old_sessions(keep_sid=sid)

    print(f"[HLS] Session {sid} prête ({mode}) !")
    return sess


class HLSHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, format, *args):
        first = str(args[0]) if args else ""
        if "/seg_" not in first:
            print(f"[HTTP] {self.address_string()} - {format % args}")

    def send_cors_headers(self):
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, HEAD, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "*")

    def do_OPTIONS(self):
        try:
            self.send_response(204)
            self.send_cors_headers()
            self.send_header("Content-Length", "0")
            self.end_headers()
        except (BrokenPipeError, ConnectionAbortedError, ConnectionResetError):
            pass

    def send_json(self, obj: dict, status: int = 200):
        try:
            body = json.dumps(obj).encode("utf-8")
            self.send_response(status)
            self.send_cors_headers()
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionAbortedError, ConnectionResetError):
            pass

    def serve_file(self, path: pathlib.Path, content_type: str | None = None, no_cache: bool = False):
        if not path.is_file():
            try:
                self.send_error(404, "Not found")
            except (BrokenPipeError, ConnectionAbortedError, ConnectionResetError):
                pass
            return
        try:
            data = path.read_bytes()
            ctype = content_type or mimetypes.guess_type(str(path))[0] or "application/octet-stream"
            self.send_response(200)
            self.send_cors_headers()
            self.send_header("Content-Type", ctype)
            self.send_header("Accept-Ranges", "bytes")
            if no_cache:
                self.send_header("Cache-Control", "no-cache, no-store, must-revalidate")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(data)
        except (BrokenPipeError, ConnectionAbortedError, ConnectionResetError):
            pass

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path

        if path == "/health":
            self.send_json({
                "ok": True,
                "service": "pinceflix-hls",
                "version": "2.5.0",
                "hls": True,
                "multiAudio": True,
                "embeddedSubs": True,
            })
            return

        if path == "/proxy/sub":
            qs = urllib.parse.parse_qs(parsed.query)
            target_url = (qs.get("url") or [""])[0]
            if not target_url.startswith(("http://", "https://")):
                self.send_error(400, "Missing url")
                return
            try:
                req = urllib.request.Request(target_url, headers={"User-Agent": "Mozilla/5.0"})
                with urllib.request.urlopen(req, timeout=12) as resp:
                    raw = resp.read()
                self.send_response(200)
                self.send_cors_headers()
                self.send_header("Content-Type", "text/plain; charset=utf-8")
                self.send_header("Cache-Control", "no-store")
                self.send_header("Content-Length", str(len(raw)))
                self.end_headers()
                if self.command != "HEAD":
                    self.wfile.write(raw)
            except (BrokenPipeError, ConnectionAbortedError, ConnectionResetError):
                pass
            except Exception as e:
                self.send_error(502, f"Subtitle proxy error: {e}")
            return

        if path == "/hls/start":
            qs = urllib.parse.parse_qs(parsed.query)
            target_url = (qs.get("url") or [""])[0]
            if not target_url.startswith(("http://", "https://")):
                self.send_json({"ok": False, "error": "Paramètre url manquant"}, status=400)
                return
            audio_raw = (qs.get("audio") or [""])[0]
            audio_idx = int(audio_raw) if audio_raw.isdigit() else None
            t_raw = (qs.get("t") or ["0"])[0]
            try:
                start_sec = max(0.0, float(t_raw))
            except Exception:
                start_sec = 0.0
            try:
                sess = start_hls_session(target_url, audio_idx=audio_idx, start_sec=start_sec)
                self.send_json({
                    "ok": True,
                    "sessionId": sess["id"],
                    "playlistUrl": f"/hls/{sess['id']}/index.m3u8",
                    "mode": sess["mode"],
                    "selectedAudio": sess["selected_audio"],
                    "audioTracks": sess["audio_tracks"],
                    "subtitleTracks": sess["subtitle_tracks"],
                    "startOffset": sess["start_sec"],
                    "duration": sess["duration"],
                })
            except Exception as e:
                self.send_json({"ok": False, "error": str(e)}, status=502)
            return

        if path.startswith("/hls/"):
            parts = path.strip("/").split("/")
            if len(parts) == 3:
                _, sid, fname = parts
                if ".." in sid or ".." in fname:
                    self.send_error(403)
                    return
                with SESSIONS_LOCK:
                    if sid in SESSIONS:
                        SESSIONS[sid]["last_access"] = time.time()
                fpath = HLS_ROOT / sid / fname
                if fname.endswith(".m3u8"):
                    # Injecte #EXT-X-START:TIME-OFFSET=0 pour que Safari démarre immédiatement dès le segment 0
                    if not fpath.is_file():
                        self.send_error(404, "Not found")
                        return
                    try:
                        m3u = fpath.read_text(encoding="utf-8", errors="ignore")
                        if "#EXT-X-START:" not in m3u and "#EXTM3U" in m3u:
                            m3u = m3u.replace("#EXTM3U\n", "#EXTM3U\n#EXT-X-START:TIME-OFFSET=0,PRECISE=YES\n", 1)
                        raw = m3u.encode("utf-8")
                        self.send_response(200)
                        self.send_cors_headers()
                        self.send_header("Content-Type", "application/vnd.apple.mpegurl")
                        self.send_header("Cache-Control", "no-cache, no-store, must-revalidate")
                        self.send_header("Content-Length", str(len(raw)))
                        self.end_headers()
                        if self.command != "HEAD":
                            self.wfile.write(raw)
                    except (BrokenPipeError, ConnectionAbortedError, ConnectionResetError):
                        pass
                elif fname.endswith(".vtt"):
                    self.serve_file(fpath, "text/vtt; charset=utf-8", no_cache=True)
                elif fname.endswith(".ts"):
                    self.serve_file(fpath, "video/mp2t")
                elif fname.endswith(".m4s"):
                    self.serve_file(fpath, "video/iso.segment")
                elif fname.endswith(".mp4"):
                    self.serve_file(fpath, "video/mp4")
                else:
                    self.serve_file(fpath)
                return

        rel = "index.html" if path in ("", "/") else path.lstrip("/")
        if ".." in rel:
            self.send_error(403)
            return
        doc_path = DOCS_DIR / rel
        if doc_path.is_file():
            self.serve_file(doc_path, no_cache=rel.endswith((".html", ".json", ".js", ".css")))
            return

        self.send_error(404, "Not found")


class QuietThreadingHTTPServer(ThreadingHTTPServer):
    daemon_threads = True

    def handle_error(self, request, client_address):
        import sys
        _, exc, _ = sys.exc_info()
        if isinstance(exc, (BrokenPipeError, ConnectionAbortedError, ConnectionResetError)):
            return
        super().handle_error(request, client_address)


if __name__ == "__main__":
    ip = get_lan_ip()
    port = int(os.environ.get("PORT", os.environ.get("PINCEFLIX_PORT", "8787")))
    print("=" * 68)
    print(f"Moteur Apple HLS PINCEFLIX v2.5 (Démarrage rapide 2s + AAC copy + MKV subs) port {port}")
    print(f"  - Accès Wi-Fi iPhone/iPad : http://{ip}:{port}/")
    print("=" * 68)
    QuietThreadingHTTPServer(("0.0.0.0", port), HLSHandler).serve_forever()
