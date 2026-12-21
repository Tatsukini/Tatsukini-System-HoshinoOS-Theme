#!/usr/bin/env python3
"""HoshinoOS Sound Bus (MVP)
Local-only HTTP event bus for the HoshinoOS UI sounds.

  GET http://127.0.0.1:57822/play?event=ui.click
  GET http://127.0.0.1:57822/status
  GET http://127.0.0.1:57822/mute?on=1   (or no 'on' to toggle)
  GET http://127.0.0.1:57822/volume?value=55

- Events/throttles/enabled flags come from ../sounds/events.json
- WAV masters from ../sounds/wav (48 kHz stereo PCM24)
- Playback: sounddevice + soundfile (with winsound fallback)
- Safety: skip sounds while a known game or fullscreen/DND state is foreground;
  skip hover by default (events.json enabled_by_default=false)
- Session lock/unlock sounds via OpenInputDesktop polling
- 127.0.0.1 only; no authentication (loopback, per-user process)
"""
from __future__ import annotations

import argparse
import ctypes
import json
import logging
import os
import signal
import sys
import threading
import time
from ctypes import wintypes
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOUNDS_DIR = os.path.join(ROOT, "sounds")
WAV_DIR = os.path.join(SOUNDS_DIR, "wav")
EVENTS_FILE = os.path.join(SOUNDS_DIR, "events.json")
LOG_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "soundd.log")
PID_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "soundd.pid")
GAME_FLAG = os.path.join(ROOT, "docs", "game-mode.on")

DEFAULT_PORT = 57822
DEFAULT_VOLUME = 60

log = logging.getLogger("hoshino-soundd")

# ----- optional audio backends -------------------------------------------------
try:
    import numpy as np
    import soundfile as sf
    import sounddevice as sd
except Exception as exc:  # pragma: no cover
    np = None
    sf = None
    sd = None
    _import_err = exc
else:
    _import_err = None

try:
    import winsound
except Exception:
    winsound = None

# ----- Win32 helpers ------------------------------------------------------------
user32 = ctypes.windll.user32
shell32 = ctypes.windll.shell32
kernel32 = ctypes.windll.kernel32

GAME_PROCESSES = {
    "cs2", "csgo", "tslgame", "tslgame_be", "pubg", "execgame",
    "steamwebhelper", "r5apex", "eldenring", "valheim", "poe2", "destiny2",
}

class SoundState:
    def __init__(self, volume: int = DEFAULT_VOLUME):
        self.lock = threading.RLock()
        self.events = {}
        self.event_order = []
        self.muted = False
        self.volume = max(0, min(100, int(volume)))
        self.last_played = {}
        self.recent = []
        self.started_at = time.time()
        self.audio_cache = {}
        self.playing = None
        self.backend = "winsound" if winsound else "none"
        self.locked = False
        self.session_events = True

    def load_events(self):
        with open(EVENTS_FILE, "r", encoding="utf-8") as f:
            data = json.load(f)
        self.events = {e["id"]: e for e in data.get("events", [])}
        self.event_order = [e["id"] for e in data.get("events", [])]

    def gain(self):
        # same curve family as Neon//Scope (volume^1.35), scaled for our lower peak masters
        return (self.volume / 100.0) ** 1.35 * 0.65

    def status(self):
        fg = foreground_process()
        quns = notification_state()
        with self.lock:
            return {
                "ok": True,
                "service": "HoshinoOS Sound Bus",
                "version": "0.1.0",
                "muted": self.muted,
                "volume": self.volume,
                "gain": round(self.gain(), 4),
                "backend": self.backend,
                "event_count": len(self.events),
                "events": self.event_order,
                "foreground": fg,
                "game_foreground": fg in GAME_PROCESSES,
                "notification_state": quns,
                "locked": self.locked,
                "playing": self.playing,
                "recent": self.recent[-8:],
                "uptime_s": round(time.time() - self.started_at, 1),
            }

STATE: SoundState = SoundState()


def foreground_process() -> str:
    try:
        hwnd = user32.GetForegroundWindow()
        if not hwnd:
            return ""
        pid = wintypes.DWORD(0)
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
        if not pid.value:
            return ""
        h = kernel32.OpenProcess(0x1000, False, pid.value)  # PROCESS_QUERY_LIMITED_INFORMATION
        if not h:
            return ""
        try:
            buf = ctypes.create_unicode_buffer(1024)
            size = wintypes.DWORD(1024)
            if kernel32.QueryFullProcessImageNameW(h, 0, buf, ctypes.byref(size)):
                return os.path.splitext(os.path.basename(buf.value))[0].lower()
        finally:
            kernel32.CloseHandle(h)
    except Exception:
        pass
    return ""


def notification_state() -> int:
    """SHQueryUserNotificationState: 1=ACCEPTS_NOTIFICATIONS, 2=BUSY, 3=D3D_FULLSCREEN,
    4=PRESENTATION, 5=QUIET_TIME, 6=APP, 7=SCREENSAVER, 8=LOCKED."""
    try:
        q = wintypes.DWORD(0)
        hr = shell32.SHQueryUserNotificationState(ctypes.byref(q))
        return int(q.value) if hr == 0 else -1
    except Exception:
        return -1


def is_locked() -> bool:
    try:
        h = user32.OpenInputDesktop(0, False, 0x0100)  # DESKTOP_SWITCHDESKTOP
        if not h:
            return True
        user32.CloseDesktop(h)
        return False
    except Exception:
        return False


def _load_wav(event_id: str):
    with STATE.lock:
        if event_id in STATE.audio_cache:
            return STATE.audio_cache[event_id]
    meta = STATE.events.get(event_id)
    if not meta:
        return None
    path = os.path.join(WAV_DIR, os.path.basename(meta["file"]))
    data = None
    sr = 48000
    if sf is not None and np is not None:
        try:
            arr, sr = sf.read(path, dtype="float32", always_2d=True)
            data = arr
        except Exception as exc:
            log.warning("soundfile failed for %s: %s", path, exc)
    with STATE.lock:
        STATE.audio_cache[event_id] = (data, sr, path)
    return STATE.audio_cache[event_id]


def _audio_output(data, sr: int, path: str, gain: float) -> str:
    if sd is not None and data is not None and np is not None:
        try:
            out = np.clip(data * gain, -1.0, 1.0).astype("float32")
            sd.play(out, sr, blocking=False)
            return "sounddevice"
        except Exception as exc:
            log.warning("sounddevice play failed: %s; falling back to winsound", exc)
    if winsound is not None:
        try:
            winsound.PlaySound(path, winsound.SND_FILENAME | winsound.SND_ASYNC | winsound.SND_NODEFAULT)
            return "winsound"
        except Exception as exc:
            log.warning("winsound play failed: %s", exc)
    return "none"


def play_event(event_id: str, force: bool = False) -> dict:
    """Play one event. Returns a JSON-friendly result; never raises."""
    if os.path.exists(GAME_FLAG) and not force:
        return {"ok": True, "played": False, "reason": "game_mode", "event": event_id}
    with STATE.lock:
        meta = STATE.events.get(event_id)
        if not meta:
            return {"ok": False, "played": False, "reason": "unknown_event", "event": event_id}
        now = time.time()
        if STATE.muted and not force:
            return {"ok": True, "played": False, "reason": "muted", "event": event_id}
        if not force:
            if not meta.get("enabled_by_default", True):
                return {"ok": True, "played": False, "reason": "disabled_by_default", "event": event_id}
            # session.* sounds are emitted while the desktop is locked / just unlocked,
            # so they must not be filtered by the foreground-game/fullscreen checks.
            if not event_id.startswith("session."):
                fg = foreground_process()
                if fg in GAME_PROCESSES:
                    return {"ok": True, "played": False, "reason": "game_foreground", "event": event_id, "foreground": fg}
                q = notification_state()
                if q in (2, 3, 4, 7, 8):
                    return {"ok": True, "played": False, "reason": "fullscreen_or_dnd", "event": event_id, "state": q}
            throttle = float(meta.get("throttle_ms", 0)) / 1000.0
            last = STATE.last_played.get(event_id, 0.0)
            if throttle > 0 and now - last < throttle:
                return {"ok": True, "played": False, "reason": "throttled", "event": event_id}
        STATE.last_played[event_id] = now

    data, sr, path = _load_wav(event_id)
    # compute gain inside lock; _audio_output calls sd.play outside the state lock to avoid blocking HTTP
    with STATE.lock:
        gain = STATE.gain()
        STATE.playing = event_id
        STATE.recent.append({"t": time.strftime("%H:%M:%S"), "event": event_id})
        STATE.recent = STATE.recent[-20:]
    backend = _audio_output(data, sr, path, gain)
    with STATE.lock:
        STATE.backend = backend
    log.info("play %s gain=%.3f backend=%s force=%s", event_id, gain, backend, force)
    return {"ok": True, "played": True, "event": event_id, "backend": backend, "gain": round(gain, 3), "duration_s": meta.get("duration_s")}


class Handler(BaseHTTPRequestHandler):
    server_version = "HoshinoSoundd/0.1"

    def log_message(self, fmt, *args):
        # keep default noise out of the log (play_event logs the important bits)
        return

    def _cors(self):
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")
        self.send_header("Cache-Control", "no-store")

    def _json(self, code: int, obj: dict):
        body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self._cors()
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_OPTIONS(self):
        self.send_response(204)
        self._cors()
        self.end_headers()

    def do_GET(self):
        try:
            u = urlparse(self.path)
            qs = parse_qs(u.query)
            if u.path == "/game/status":
                self._json(200, {"ok": True, "on": os.path.exists(GAME_FLAG)})
            elif u.path in ("/game/toggle", "/game/on"):
                if u.path == "/game/toggle":
                    new = not os.path.exists(GAME_FLAG)
                else:
                    new = (qs.get("on") or ["1"])[0] not in ("0", "false", "off")
                if new:
                    os.makedirs(os.path.dirname(GAME_FLAG), exist_ok=True)
                    with open(GAME_FLAG, "w", encoding="ascii") as f:
                        f.write("on\n")
                else:
                    try:
                        os.remove(GAME_FLAG)
                    except FileNotFoundError:
                        pass
                log.info("game mode -> %s (via HTTP)", new)
                self._json(200, {"ok": True, "on": new})
            elif u.path == "/play":
                ev = (qs.get("event") or [""])[0]
                force = (qs.get("force") or ["0"])[0] in ("1", "true", "yes")
                res = play_event(ev, force=force)
                self._json(200 if res.get("ok") else 404, res)
            elif u.path == "/status":
                self._json(200, STATE.status())
            elif u.path == "/mute":
                with STATE.lock:
                    if "on" in qs:
                        STATE.muted = (qs["on"][0] not in ("0", "false", "off"))
                    else:
                        STATE.muted = not STATE.muted
                    muted = STATE.muted
                log.info("mute=%s", muted)
                self._json(200, {"ok": True, "muted": muted})
            elif u.path == "/volume":
                try:
                    v = int((qs.get("value") or [STATE.volume])[0])
                except Exception:
                    self._json(400, {"ok": False, "error": "bad_volume"})
                    return
                with STATE.lock:
                    STATE.volume = max(0, min(100, v))
                    vol = STATE.volume
                log.info("volume=%s", vol)
                self._json(200, {"ok": True, "volume": vol, "gain": round(STATE.gain(), 4)})
            elif u.path in ("/", "/health"):
                self._json(200, {"ok": True, "service": "HoshinoOS Sound Bus", "hint": "GET /play?event=ui.click, /status, /mute, /volume?value=60"})
            else:
                self._json(404, {"ok": False, "error": "not_found"})
        except BrokenPipeError:
            pass
        except Exception as exc:
            log.exception("HTTP error: %s", exc)
            try:
                self._json(500, {"ok": False, "error": str(exc)})
            except Exception:
                pass


def session_watchdog(stop: threading.Event):
    """Poll desktop lock state; emit session.lock / session.unlock on transitions."""
    # give the shell a moment after login before the first check
    stop.wait(2.0)
    last = is_locked()
    with STATE.lock:
        STATE.locked = last
    while not stop.wait(1.0):
        cur = is_locked()
        if cur != last:
            last = cur
            with STATE.lock:
                STATE.locked = cur
            if STATE.session_events:
                play_event("session.lock" if cur else "session.unlock", force=False)
                log.info("session locked=%s", cur)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=DEFAULT_PORT)
    ap.add_argument("--volume", type=int, default=DEFAULT_VOLUME)
    ap.add_argument("--startup", action="store_true", help="play system.startup once on launch")
    ap.add_argument("--no-session", action="store_true", help="disable lock/unlock polling")
    ap.add_argument("--no-file-log", action="store_true")
    args = ap.parse_args()

    handlers = [logging.StreamHandler(sys.stdout)]
    if not args.no_file_log:
        try:
            handlers.append(logging.FileHandler(LOG_FILE, encoding="utf-8"))
        except Exception:
            pass
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s", handlers=handlers, force=True)

    STATE.load_events()
    STATE.volume = max(0, min(100, args.volume))
    STATE.session_events = not args.no_session
    with open(PID_FILE, "w", encoding="ascii") as f:
        f.write(str(os.getpid()))

    log.info("HoshinoOS Sound Bus starting pid=%s port=%s volume=%s backend=%s events=%s import_err=%s",
             os.getpid(), args.port, STATE.volume, "sounddevice" if sd else "winsound", len(STATE.events), _import_err)

    stop = threading.Event()
    if not args.no_session:
        threading.Thread(target=session_watchdog, args=(stop,), daemon=True, name="session-watchdog").start()

    httpd = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    httpd.daemon_threads = True

    if args.startup:
        threading.Timer(0.8, lambda: play_event("system.startup", force=True)).start()

    def _sig(signum, frame):
        log.info("signal %s; shutting down", signum)
        stop.set()
        threading.Thread(target=httpd.shutdown, daemon=True).start()

    signal.signal(signal.SIGINT, _sig)
    signal.signal(signal.SIGTERM, _sig)

    try:
        httpd.serve_forever(poll_interval=0.25)
    finally:
        stop.set()
        httpd.server_close()
        try:
            if sd is not None:
                sd.stop()
        except Exception:
            pass
        try:
            os.remove(PID_FILE)
        except OSError:
            pass
        log.info("HoshinoOS Sound Bus stopped")


if __name__ == "__main__":
    main()
