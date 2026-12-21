#!/usr/bin/env python3
"""HoshinoOS HUD collector (v0.23) - runs as a SYSTEM scheduled task (session 0).

Why this design:
  * Task Scheduler "highest" user tokens get ETW access denied from PresentMon;
  * SYSTEM has ETW access, but session 0 cannot create PresentMon's hidden hotkey window;
  * => duplicate the SYSTEM token, set TokenSessionId = active console session, and
    CreateProcessAsUserW(cmd /c PresentMon ... > hud_presentmon.csv) in the user session.
PresentMon output (CSV) is tailed from the file, aggregated per process over 2.5s, and written
to docs/hud_metrics.json every ~0.5s. Only runs PresentMon while docs/game-mode.on exists.
soundd's /hud adds display refresh + foreground-app selection.

metrics: {"ts": epoch, "gameMode": bool, "apps":[{"pid","app","computed","output","n"}],
          "dwm_output": float|null, "err": string|null}
"""
from __future__ import annotations

import collections
import codecs
import csv
import ctypes
import json
import os
import subprocess
import sys
import time
from ctypes import wintypes

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GAME_FLAG = os.path.join(ROOT, "docs", "game-mode.on")
OUT = os.path.join(ROOT, "docs", "hud_metrics.json")
CSVFILE = os.path.join(ROOT, "docs", "hud_presentmon.csv")
ERRFILE = os.path.join(ROOT, "docs", "hud_presentmon.err")
LOGFILE = os.path.join(ROOT, "docs", "hud_collector.log")
PRESENTMON = os.path.join(ROOT, "tools", "presentmon", "PresentMon.exe")
# Unique per collector process: a stale PresentMon ETW session from a killed prior run can make
# later attempts with the same name fail with "access denied" (stop_existing_session cannot clear it).
SESSION = "HoshinoOS-HUD-%s" % os.getpid()
DIRECT = "--direct" in sys.argv  # launched once via UAC (RunAs) in the user session
SYSTEM_APPS = {
    "dwm.exe", "explorer.exe", "searchhost.exe", "startmenuexperiencehost.exe",
    "shellexperiencehost.exe", "textinputhost.exe", "lockapp.exe",
    "applicationframehost.exe", "zebar.exe", "systemsettings.exe",
}
CREATE_NO_WINDOW = 0x08000000
CREATE_UNICODE_ENVIRONMENT = 0x00000400


def _log(msg):
    try:
        with open(LOGFILE, "a", encoding="utf-8") as f:
            f.write("[%s] %s\n" % (time.strftime("%H:%M:%S"), msg))
    except Exception:
        pass


# ---------------- Win32: launch in active user session as SYSTEM ----------------

k32 = ctypes.WinDLL("kernel32", use_last_error=True)
adv = ctypes.WinDLL("advapi32", use_last_error=True)
userenv = ctypes.WinDLL("userenv", use_last_error=True)
wts = ctypes.WinDLL("wtsapi32", use_last_error=True)


class STARTUPINFOW(ctypes.Structure):
    _fields_ = [
        ("cb", wintypes.DWORD), ("lpReserved", wintypes.LPWSTR), ("lpDesktop", wintypes.LPWSTR),
        ("lpTitle", wintypes.LPWSTR), ("dwX", wintypes.DWORD), ("dwY", wintypes.DWORD),
        ("dwXSize", wintypes.DWORD), ("dwYSize", wintypes.DWORD), ("dwXCountChars", wintypes.DWORD),
        ("dwYCountChars", wintypes.DWORD), ("dwFillAttribute", wintypes.DWORD), ("dwFlags", wintypes.DWORD),
        ("wShowWindow", wintypes.WORD), ("cbReserved2", wintypes.WORD), ("lpReserved2", ctypes.c_void_p),
        ("hStdInput", wintypes.HANDLE), ("hStdOutput", wintypes.HANDLE), ("hStdError", wintypes.HANDLE),
    ]


class PROCESS_INFORMATION(ctypes.Structure):
    _fields_ = [("hProcess", wintypes.HANDLE), ("hThread", wintypes.HANDLE),
                ("dwProcessId", wintypes.DWORD), ("dwThreadId", wintypes.DWORD)]


k32.GetCurrentProcess.restype = wintypes.HANDLE
k32.WTSGetActiveConsoleSessionId.restype = wintypes.DWORD
k32.WaitForSingleObject.argtypes = [wintypes.HANDLE, wintypes.DWORD]
k32.WaitForSingleObject.restype = wintypes.DWORD
k32.GetExitCodeProcess.argtypes = [wintypes.HANDLE, ctypes.POINTER(wintypes.DWORD)]
k32.TerminateProcess.argtypes = [wintypes.HANDLE, wintypes.UINT]
k32.CloseHandle.argtypes = [wintypes.HANDLE]
adv.OpenProcessToken.argtypes = [wintypes.HANDLE, wintypes.DWORD, ctypes.POINTER(wintypes.HANDLE)]
adv.GetTokenInformation.argtypes = [wintypes.HANDLE, ctypes.c_int, ctypes.c_void_p, wintypes.DWORD, ctypes.POINTER(wintypes.DWORD)]
wts.WTSQueryUserToken.argtypes = [wintypes.ULONG, ctypes.POINTER(wintypes.HANDLE)]
wts.WTSQueryUserToken.restype = wintypes.BOOL
adv.DuplicateTokenEx.argtypes = [wintypes.HANDLE, wintypes.DWORD, ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.POINTER(wintypes.HANDLE)]
adv.SetTokenInformation.argtypes = [wintypes.HANDLE, ctypes.c_int, ctypes.c_void_p, wintypes.DWORD]
adv.CreateProcessAsUserW.argtypes = [wintypes.HANDLE, wintypes.LPCWSTR, wintypes.LPWSTR, ctypes.c_void_p, ctypes.c_void_p,
                                     wintypes.BOOL, wintypes.DWORD, ctypes.c_void_p, wintypes.LPCWSTR,
                                     ctypes.POINTER(STARTUPINFOW), ctypes.POINTER(PROCESS_INFORMATION)]
adv.CreateProcessAsUserW.restype = wintypes.BOOL
userenv.CreateEnvironmentBlock.argtypes = [ctypes.POINTER(ctypes.c_void_p), wintypes.HANDLE, wintypes.BOOL]
userenv.DestroyEnvironmentBlock.argtypes = [ctypes.c_void_p]


class TOKEN_LINKED_TOKEN(ctypes.Structure):
    _fields_ = [("LinkedToken", wintypes.HANDLE)]


def launch_in_user_session():
    """Returns (pid, hProcess) of cmd/PresentMon running as SYSTEM in the active console session."""
    if DIRECT:
        cmd = ('cmd.exe /c ""%s" --output_stdout --no_console_stats --stop_existing_session '
               '--session_name %s > "%s" 2> "%s""' % (PRESENTMON, SESSION, CSVFILE, ERRFILE))
        p = subprocess.Popen(cmd, creationflags=CREATE_NO_WINDOW, stdin=subprocess.DEVNULL,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        _log("PresentMon (direct UAC mode) launched pid=%s" % p.pid)
        return p.pid, None
    sid = int(k32.WTSGetActiveConsoleSessionId())
    # Prefer the logged-on user's linked (elevated administrator) token: Task Scheduler tokens and
    # SYSTEM tokens are both denied ETW start by PresentMon, while the elevated user token works.
    h_user = wintypes.HANDLE()
    if not wts.WTSQueryUserToken(sid, ctypes.byref(h_user)):
        raise OSError("WTSQueryUserToken(session=%s) failed err=%s" % (sid, ctypes.get_last_error()))
    def _elev(ht):
        v = wintypes.DWORD(0)
        r = wintypes.DWORD(0)
        if adv.GetTokenInformation(ht, 20, ctypes.byref(v), ctypes.sizeof(v), ctypes.byref(r)):
            return int(v.value)
        return -1
    e_user = _elev(h_user)
    linked = TOKEN_LINKED_TOKEN()
    ret = wintypes.DWORD(0)
    has_linked = bool(adv.GetTokenInformation(h_user, 19, ctypes.byref(linked), ctypes.sizeof(linked), ctypes.byref(ret)) and linked.LinkedToken)
    e_linked = _elev(linked.LinkedToken) if has_linked else -1
    # Use the token that is actually elevated (TokenElevation=1). WTSQueryUserToken may already
    # return the elevated token; its linked token can then be the limited one (or vice versa).
    if e_user == 1:
        h_use = h_user
        _log("using WTSQueryUserToken directly (session=%s elevation user=%s linked=%s)" % (sid, e_user, e_linked))
    elif has_linked and e_linked == 1:
        h_use = linked.LinkedToken
        _log("using linked elevated token (session=%s elevation user=%s linked=%s)" % (sid, e_user, e_linked))
    else:
        h_use = h_user
        _log("no elevated token found (session=%s elevation user=%s linked=%s) - using user token" % (sid, e_user, e_linked))
    h_dup = wintypes.HANDLE()
    if not adv.DuplicateTokenEx(h_use, 0x02000000, None, 2, 1, ctypes.byref(h_dup)):
        raise OSError("DuplicateTokenEx failed err=%s" % ctypes.get_last_error())
    env = ctypes.c_void_p()
    if not userenv.CreateEnvironmentBlock(ctypes.byref(env), h_dup, False):
        raise OSError("CreateEnvironmentBlock failed err=%s" % ctypes.get_last_error())
    try:
        si = STARTUPINFOW()
        si.cb = ctypes.sizeof(STARTUPINFOW)
        si.lpDesktop = "winsta0\\default"
        pi = PROCESS_INFORMATION()
        cmd = ('cmd.exe /c ""%s" --output_stdout --no_console_stats --stop_existing_session '
               '--session_name %s > "%s" 2> "%s""' % (PRESENTMON, SESSION, CSVFILE, ERRFILE))
        buf = ctypes.create_unicode_buffer(cmd)
        ok = adv.CreateProcessAsUserW(h_dup, None, buf, None, None, False,
                                      CREATE_NO_WINDOW | CREATE_UNICODE_ENVIRONMENT, env, ROOT,
                                      ctypes.byref(si), ctypes.byref(pi))
        if not ok:
            raise OSError("CreateProcessAsUserW failed err=%s session=%s" % (ctypes.get_last_error(), sid))
        _log("PresentMon launched in session=%s pid=%s" % (sid, pi.dwProcessId))
        return int(pi.dwProcessId), pi.hProcess
    finally:
        try:
            userenv.DestroyEnvironmentBlock(env)
        except Exception:
            pass
        try:
            k32.CloseHandle(h_dup)
        except Exception:
            pass
        try:
            k32.CloseHandle(h_user)
        except Exception:
            pass
        try:
            if h_use and h_use != h_user:
                k32.CloseHandle(h_use)
        except Exception:
            pass


def _proc_exit_code(hproc):
    try:
        if k32.WaitForSingleObject(hproc, 0) == 0:
            code = wintypes.DWORD(0)
            k32.GetExitCodeProcess(hproc, ctypes.byref(code))
            return int(code.value)
    except Exception:
        pass
    return None


# ---------------- aggregation ----------------

def _stats(samples):
    mp = [m for (_, m, _) in samples if m and m > 0.2]
    md = [d for (_, _, d) in samples if d and d > 0.2]
    pres = (1000.0 / (sum(mp) / len(mp))) if len(mp) >= 2 else None
    disp = (1000.0 / (sum(md) / len(md))) if len(md) >= 2 else None
    return pres, disp


def _write(obj):
    tmp = OUT + ".tmp"
    try:
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(obj, f, ensure_ascii=False)
        os.replace(tmp, OUT)
    except Exception:
        pass


def _read_err():
    try:
        raw = open(ERRFILE, "rb").read()
        if not raw:
            return ""
        if raw[:2] == b"\xff\xfe":
            txt = raw.decode("utf-16", errors="replace")
        elif b"\x00" in raw[:80]:
            txt = raw.decode("utf-16-le", errors="replace")
        else:
            txt = raw.decode("utf-8", errors="replace")
        return txt.strip().replace("\n", " ")[:280]
    except Exception:
        return ""


def _stop_proc(pid, hproc):
    if hproc is not None:
        try:
            k32.TerminateProcess(hproc, 1)
        except Exception:
            pass
        try:
            k32.CloseHandle(hproc)
        except Exception:
            pass
    elif pid:
        try:
            subprocess.run(["taskkill", "/PID", str(pid), "/T", "/F"], capture_output=True, timeout=4, creationflags=CREATE_NO_WINDOW)
        except Exception:
            pass
    try:
        subprocess.run(["logman", "stop", SESSION, "-ets"], capture_output=True, timeout=5, creationflags=CREATE_NO_WINDOW)
    except Exception:
        pass


def main():
    rows = {}
    last_write = 0.0
    last_game = None
    pid = None
    hproc = None
    csv_fp = None
    decoder = None
    textbuf = ""
    header = None
    err = None
    last_err_write = 0.0
    _log("collector start admin=%s direct=%s" % (bool(ctypes.windll.shell32.IsUserAnAdmin()), DIRECT))
    while True:
        try:
            gm = os.path.exists(GAME_FLAG)
            if not gm:
                if pid is not None:
                    _stop_proc(pid, hproc)
                    pid = None
                    hproc = None
                    _log("stopped PresentMon (game mode off)")
                if csv_fp is not None:
                    try:
                        csv_fp.close()
                    except Exception:
                        pass
                    csv_fp = None
                rows.clear()
                header = None
                textbuf = ""
                err = None
                if last_game is not False or time.time() - last_write > 2.0:
                    _write({"ts": time.time(), "gameMode": False, "apps": [], "dwm_output": None, "err": None})
                    last_write = time.time()
                last_game = False
                time.sleep(0.4)
                continue
            last_game = True
            # detect PresentMon exit
            if pid is not None:
                rc = _proc_exit_code(hproc)
                if rc is not None:
                    et = _read_err()
                    err = "exit %s%s" % (rc, (": " + et) if et else "")
                    _log("PresentMon ended rc=%s stderr=%s" % (rc, et))
                    _stop_proc(pid, hproc)
                    pid = None
                    hproc = None
                    rows.clear()
                    header = None
                    textbuf = ""
                    if csv_fp is not None:
                        try:
                            csv_fp.close()
                        except Exception:
                            pass
                        csv_fp = None
                    _write({"ts": time.time(), "gameMode": True, "apps": [], "dwm_output": None, "err": err})
                    time.sleep(2.0)
            # start PresentMon in user session when needed
            if pid is None and time.time() - last_err_write > 3.0:
                try:
                    # clear old output files (cmd > overwrites, err > overwrites)
                    for p_ in (CSVFILE, ERRFILE):
                        try:
                            if os.path.exists(p_):
                                os.remove(p_)
                        except Exception:
                            pass
                    pid, hproc = launch_in_user_session()
                    err = None
                    header = None
                    textbuf = ""
                    rows.clear()
                    last_err_write = time.time()
                    _log("PresentMon pid=%s started" % pid)
                except Exception as exc:
                    err = "launch: %s" % (exc,)
                    _log(err)
                    _write({"ts": time.time(), "gameMode": True, "apps": [], "dwm_output": None, "err": err})
                    last_err_write = time.time()
                    time.sleep(2.0)
                    continue
            # tail CSV file (cmd redirect: UTF-16LE usually; detect from first bytes)
            if pid is not None and csv_fp is None:
                try:
                    csv_fp = open(CSVFILE, "rb")
                except Exception:
                    csv_fp = None
            if csv_fp is not None:
                try:
                    chunk = csv_fp.read()
                except Exception:
                    chunk = b""
                if chunk:
                    if decoder is None:
                        if chunk[:2] == b"\xff\xfe":
                            decoder = codecs.getincrementaldecoder("utf-16-le")("replace")
                            chunk = chunk[2:]
                        elif b"\x00" in chunk[:160]:
                            decoder = codecs.getincrementaldecoder("utf-16-le")("replace")
                        else:
                            decoder = codecs.getincrementaldecoder("utf-8")("replace")
                    textbuf += decoder.decode(chunk)
                    lines = textbuf.split("\n")
                    textbuf = lines.pop()
                    for line in lines:
                        line = line.rstrip("\r").strip()
                        if not line:
                            continue
                        if line.startswith("Application,"):
                            try:
                                header = next(csv.reader([line]))
                            except Exception:
                                header = None
                            continue
                        if not header:
                            continue
                        try:
                            vals = next(csv.reader([line]))
                        except Exception:
                            continue
                        if len(vals) != len(header):
                            continue
                        row = dict(zip(header, vals))
                        try:
                            p = int(row.get("ProcessID") or 0)
                            app = (row.get("Application") or "?").strip()
                            mp = float(row.get("MsBetweenPresents") or "nan")
                            md = float(row.get("MsBetweenDisplayChange") or "nan")
                        except Exception:
                            continue
                        if p <= 0:
                            continue
                        now = time.monotonic()
                        rec = rows.get(p)
                        if rec is None or rec["app"] != app:
                            rec = {"app": app, "s": collections.deque(maxlen=400)}
                            rows[p] = rec
                        rec["s"].append((now, mp, md))
            now = time.monotonic()
            for p in list(rows.keys()):
                dq = rows[p]["s"]
                while dq and now - dq[0][0] > 2.5:
                    dq.popleft()
                if not dq:
                    del rows[p]
            if time.time() - last_write >= 0.4:
                apps = []
                dwm_output = None
                for p, rec in rows.items():
                    if rec["app"].lower() == "dwm.exe":
                        _, dd = _stats(rec["s"])
                        if dd:
                            dwm_output = round(dd, 1)
                        continue
                    if rec["app"].lower() in SYSTEM_APPS:
                        continue
                    pres, disp = _stats(rec["s"])
                    if pres is None:
                        continue
                    apps.append({"pid": p, "app": rec["app"], "computed": round(pres, 1),
                                 "output": round(disp, 1) if disp is not None else None, "n": len(rec["s"])})
                apps.sort(key=lambda x: (-x["n"], -(x["computed"] or 0)))
                _write({"ts": time.time(), "gameMode": True, "apps": apps[:8], "dwm_output": dwm_output, "err": err})
                last_write = time.time()
            time.sleep(0.1)
        except Exception as exc:
            err = "collector: %s" % (exc,)
            _log(err)
            try:
                _write({"ts": time.time(), "gameMode": os.path.exists(GAME_FLAG), "apps": [], "dwm_output": None, "err": err})
            except Exception:
                pass
            time.sleep(1.0)
    # never reached


if __name__ == "__main__":
    main()
