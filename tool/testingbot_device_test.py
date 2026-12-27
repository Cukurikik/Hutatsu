#!/usr/bin/env python3
"""TestingBot fresh-install verification for Hutatsu (stdlib only).

Uploads split APKs to TestingBot Storage, opens an Appium UiAutomator2
session with fullReset (fresh install, zero input), captures screenshots,
UI source and logcat, and writes an honest verdict.json.

Order: real device first (arm64-v8a split, owner 27 Des 2026 asked for
a real-device fresh-install test); if session creation fails there,
retry once on the emulator. The verdict records which target actually
ran. PASS requires every named step below to pass on the same session:
splash without Firebase duplicate-app/fatal logcat errors, Home with
real content, Detail, Play actually playing (Pause control and/or an
advancing position clock and/or mpv logcat lines), Music dashboard
rendered, and one keiyoushi (Mihon) extension installed from the
Repositories tab with no signer-block snackbar. Anything less is FAIL
with the per-step evidence; content presence is reported as observed
texts, never assumed.

Credentials come only from env TB_KEY/TB_SECRET and are never printed.
Absent/partial credentials -> notice, exit 2 (workflow gate decides).
"""
import base64
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
import uuid

API = "https://api.testingbot.com/v1/storage"
HUB = "https://hub.testingbot.com/wd/hub"
PACKAGE = "com.hutatsu.app"
ACTIVITY = ".MainActivity"


def auth_header(key, secret):
    token = base64.b64encode(f"{key}:{secret}".encode()).decode()
    return {"Authorization": f"Basic {token}"}


def http(method, url, headers, body=None, timeout=180):
    req = urllib.request.Request(url, data=body, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.status, resp.read()
    except urllib.error.HTTPError as e:
        return e.code, e.read()


def upload_apk(path, key, secret):
    boundary = uuid.uuid4().hex
    with open(path, "rb") as f:
        data = f.read()
    body = (
        f"--{boundary}\r\n"
        f'Content-Disposition: form-data; name="file"; '
        f'filename="{os.path.basename(path)}"\r\n'
        "Content-Type: application/vnd.android.package-archive\r\n\r\n"
    ).encode() + data + f"\r\n--{boundary}--\r\n".encode()
    headers = auth_header(key, secret)
    headers["Content-Type"] = f"multipart/form-data; boundary={boundary}"
    status, raw = http("POST", API, headers, body, timeout=600)
    if status not in (200, 201):
        raise RuntimeError(f"storage upload HTTP {status}: {raw[:300]!r}")
    app_url = json.loads(raw).get("app_url", "")
    if not app_url.startswith("tb://"):
        raise RuntimeError(f"storage upload tanpa app_url tb://: {raw[:200]!r}")
    return app_url


def create_session(app_url, real_device, key, secret, build):
    caps = {
        "platformName": "Android",
        "appium:automationName": "UiAutomator2",
        "appium:deviceName": "Pixel.*",
        "appium:app": app_url,
        "appium:appPackage": PACKAGE,
        "appium:appActivity": ACTIVITY,
        "appium:fullReset": True,
        "appium:noReset": False,
        "appium:autoGrantPermissions": True,
        "appium:newCommandTimeout": 300,
        "tb:options": {
            "realDevice": real_device,
            "name": "Hutatsu fresh-install verification",
            "build": build,
        },
    }
    payload = json.dumps({"capabilities": {"alwaysMatch": caps}}).encode()
    headers = auth_header(key, secret)
    headers["Content-Type"] = "application/json"
    status, raw = http("POST", f"{HUB}/session", headers, payload, timeout=900)
    if status not in (200, 201):
        raise RuntimeError(f"session HTTP {status}: {raw[:500]!r}")
    value = json.loads(raw).get("value", {})
    session_id = value.get("sessionId") or json.loads(raw).get("sessionId")
    if not session_id:
        raise RuntimeError(f"session tanpa sessionId: {raw[:300]!r}")
    return session_id, value.get("capabilities", {})


def session_call(method, path, key, secret, payload=None, timeout=180):
    headers = auth_header(key, secret)
    body = None
    if payload is not None:
        body = json.dumps(payload).encode()
        headers["Content-Type"] = "application/json"
    return http(method, f"{HUB}{path}", headers, body, timeout=timeout)


def screenshot(session_id, out_path, key, secret):
    # UiAutomator2 sessions occasionally answer empty/500 for a while
    # (run 52053785324: Home rendered, then source+screenshot went
    # blank); retry before giving up so one flake cannot fail the run.
    for attempt in range(4):
        status, raw = session_call(
            "GET", f"/session/{session_id}/screenshot", key, secret)
        if status == 200:
            b64 = json.loads(raw).get("value", "")
            if b64:
                with open(out_path, "wb") as f:
                    f.write(base64.b64decode(b64))
                if os.path.getsize(out_path) > 0:
                    return True
        time.sleep(5 * (attempt + 1))
    return False


def ui_source(session_id, key, secret):
    for attempt in range(4):
        status, raw = session_call(
            "GET", f"/session/{session_id}/source", key, secret)
        if status == 200:
            value = json.loads(raw).get("value", "") or ""
            if value:
                return value
        time.sleep(5 * (attempt + 1))
    return ""


def tap_text(session_id, texts, key, secret):
    """Tap first element whose text/content-desc matches; return hit text."""
    for _attempt in range(3):
        hit = _tap_text_once(session_id, texts, key, secret)
        if hit:
            return hit
        time.sleep(6)
    return None


def _tap_text_once(session_id, texts, key, secret):
    for text in texts:
        xpath = (
            f"//*[@text='{text}' or @content-desc='{text}']"
        )
        status, raw = session_call(
            "POST", f"/session/{session_id}/element", key, secret,
            {"using": "xpath", "value": xpath}, timeout=60)
        if status != 200:
            continue
        value = json.loads(raw).get("value", {})
        element_id = next(iter(value.values()), None)
        if not element_id:
            continue
        status, _ = session_call(
            "POST", f"/session/{session_id}/element/{element_id}/click",
            key, secret, {}, timeout=60)
        if status == 200:
            return text
    return None


def find_elements(session_id, xpath, key, secret):
    status, raw = session_call(
        "POST", f"/session/{session_id}/elements", key, secret,
        {"using": "xpath", "value": xpath}, timeout=60)
    if status != 200:
        return []
    value = json.loads(raw).get("value", [])
    ids = []
    for item in value:
        if isinstance(item, dict) and item:
            ids.append(next(iter(item.values())))
    return ids


def tap_element(session_id, element_id, key, secret):
    status, _ = session_call(
        "POST", f"/session/{session_id}/element/{element_id}/click",
        key, secret, {}, timeout=60)
    return status == 200


def tap_text_last(session_id, texts, key, secret):
    """Tap the LAST exact match (bottom dock items sit late in the tree)."""
    for _attempt in range(3):
        hit = _tap_text_last_once(session_id, texts, key, secret)
        if hit:
            return hit
        time.sleep(6)
    return None


def _tap_text_last_once(session_id, texts, key, secret):
    for text in texts:
        xpath = f"//*[@text='{text}' or @content-desc='{text}']"
        ids = find_elements(session_id, xpath, key, secret)
        if ids and tap_element(session_id, ids[-1], key, secret):
            return text
    return None


def tap_contains(session_id, needles, key, secret):
    for needle in needles:
        xpath = (f"//*[contains(@text,'{needle}') or "
                 f"contains(@content-desc,'{needle}')]")
        ids = find_elements(session_id, xpath, key, secret)
        if ids and tap_element(session_id, ids[0], key, secret):
            return needle
    return None


def window_size(session_id, key, secret):
    status, raw = session_call(
        "GET", f"/session/{session_id}/window/rect", key, secret)
    if status == 200:
        value = json.loads(raw).get("value", {})
        if value.get("width") and value.get("height"):
            return int(value["width"]), int(value["height"])
    return 1080, 2400


def pointer_actions(session_id, points, key, secret, duration_ms=350):
    """W3C pointer sequence through points [(x, y), ...]."""
    actions = [{"type": "pointerMove", "duration": 0,
                "x": points[0][0], "y": points[0][1]},
               {"type": "pointerDown", "button": 0}]
    for x, y in points[1:]:
        actions.append({"type": "pointerMove",
                        "duration": duration_ms, "x": x, "y": y})
    actions.append({"type": "pointerUp", "button": 0})
    status, _ = session_call(
        "POST", f"/session/{session_id}/actions", key, secret,
        {"actions": [{"type": "pointer", "id": "finger1",
                      "parameters": {"pointerType": "touch"},
                      "actions": actions}]}, timeout=60)
    return status == 200


def swipe_up(session_id, key, secret):
    w, h = window_size(session_id, key, secret)
    return pointer_actions(
        session_id,
        [(w // 2, int(h * 0.75)), (w // 2, int(h * 0.45)),
         (w // 2, int(h * 0.30))], key, secret)


def tap_center(session_id, key, secret):
    w, h = window_size(session_id, key, secret)
    return pointer_actions(session_id, [(w // 2, h // 2)], key, secret,
                           duration_ms=80)


def press_back(session_id, key, secret):
    status, _ = session_call(
        "POST", f"/session/{session_id}/back", key, secret, {}, timeout=60)
    return status == 200


def wait_for(session_id, needles, key, secret, timeout_s=60, poll_s=5):
    """Poll UI source until any needle appears; return (needle, source)."""
    deadline = time.time() + timeout_s
    source = ""
    while True:
        source = ui_source(session_id, key, secret)
        for needle in needles:
            if needle in source:
                return needle, source
        if time.time() >= deadline:
            return None, source
        time.sleep(poll_s)


def analyze_logcat(text):
    lines = text.splitlines()
    def hits(pattern):
        rx = re.compile(pattern, re.IGNORECASE)
        return [ln.strip()[:240] for ln in lines if rx.search(ln)]
    duplicate = hits(r"duplicate-app|already exists.*firebase|"
                     r"firebase.*already.*initiali[sz]ed")
    fatal = hits(r"FATAL EXCEPTION|AndroidRuntime.*FATAL")
    firebase_errors = hits(
        r"firebase[^\n]*(error|exception|failed|failure)|"
        r"(error|exception|failed)[^\n]*firebase")
    mediakit = hits(r"media_?kit|libmpv|\bmpv\b")
    return {
        "lines": len(lines),
        "firebase_duplicate_app": duplicate[:5],
        "fatal": fatal[:5],
        "firebase_error_lines": firebase_errors[:10],
        "mediakit_mpv_line_count": len(mediakit),
        "mediakit_attached_count": len(hits(r"media_kit_libs_android_video attached")),
        "mediakit_mpv_sample": mediakit[:8],
    }


def dump_logcat(session_id, out_path, key, secret):
    try:
        status, raw = session_call(
            "POST", f"/session/{session_id}/log", key, secret,
            {"type": "logcat"}, timeout=120)
        if status != 200:
            return False
        entries = json.loads(raw).get("value", [])
        with open(out_path, "w", encoding="utf-8", errors="replace") as f:
            for entry in entries:
                f.write(f"{entry.get('timestamp', '')} "
                        f"{entry.get('level', '')} "
                        f"{entry.get('message', '')}\n")
        return True
    except Exception:
        return False


def visible_texts(source):
    texts = re.findall(r'(?:text|content-desc)="([^"]{2,80})"', source)
    seen, out = set(), []
    for t in texts:
        if t not in seen:
            seen.add(t)
            out.append(t)
    return out[:60]


def run_attempt(label, apk, real_device, key, secret, out_dir, build):
    verdict = {"target": label, "apk": os.path.basename(apk),
               "realDevice": real_device, "steps": []}
    app_url = upload_apk(apk, key, secret)
    verdict["steps"].append("upload ok")
    session_id, caps = create_session(app_url, real_device, key, secret, build)
    verdict["steps"].append("session ok")
    verdict["sessionId"] = session_id
    verdict["device"] = {
        k: caps.get(k) for k in
        ("deviceName", "platformVersion", "appium:deviceName",
         "appium:platformVersion", "deviceModel", "deviceManufacturer")
        if caps.get(k)
    }
    try:
        shots = []
        sources = {}
        # Zero-input fresh install: wait for boot, capture before any tap.
        time.sleep(25)
        if screenshot(session_id, f"{out_dir}/01-launch.png", key, secret):
            shots.append("01-launch.png")
        sources["launch"] = ui_source(session_id, key, secret)
        time.sleep(35)
        if screenshot(session_id, f"{out_dir}/02-after-wait.png", key, secret):
            shots.append("02-after-wait.png")
        sources["after_wait"] = ui_source(session_id, key, secret)
        # Android 17 shows a 16 KB alignment compatibility dialog for
        # debuggable builds; dismiss it like a user would (tap OK) and
        # record that it appeared - it is a real device finding.
        verdict["compat_dialog"] = "Android App Compatibility" in sources.get("after_wait", "")
        if verdict["compat_dialog"]:
            verdict["compat_dismissed"] = tap_text(
                session_id, ["OK", "Don't Show Again"], key, secret)
            time.sleep(10)
            if screenshot(session_id, f"{out_dir}/02b-after-compat.png", key, secret):
                shots.append("02b-after-compat.png")
        # Boot tap-to-continue is owner-approved app behaviour; tap only
        # an explicit continue control if the boot screen shows one.
        tapped = tap_text(
            session_id,
            ["Lanjutkan", "Continue", "Masuk", "Mulai", "Lewati", "Skip"],
            key, secret)
        verdict["boot_continue_tapped"] = tapped
        if tapped:
            time.sleep(30)
        if screenshot(session_id, f"{out_dir}/03-home.png", key, secret):
            shots.append("03-home.png")
        sources["home"] = ui_source(session_id, key, secret)
        for name, src in sources.items():
            with open(f"{out_dir}/source-{name}.xml", "w",
                      encoding="utf-8", errors="replace") as f:
                f.write(src)
        verdict["screenshots"] = shots
        verdict["home_texts"] = visible_texts(sources.get("home", ""))
        verdict["package_in_home_source"] = PACKAGE in sources.get("home", "")
        verdict["crash_dialog"] = any(
            s in sources.get("home", "")
            for s in ("keeps stopping", "has stopped", "terus berhenti"))
        # Detail surface: tap View Details on the hero, capture proof.
        verdict["detail_tapped"] = tap_text(
            session_id, ["View Details"], key, secret)
        if verdict["detail_tapped"]:
            time.sleep(25)
            if screenshot(session_id, f"{out_dir}/04-detail.png", key, secret):
                shots.append("04-detail.png")
            detail_src = ui_source(session_id, key, secret)
            with open(f"{out_dir}/source-detail.xml", "w",
                      encoding="utf-8", errors="replace") as f:
                f.write(detail_src)
            verdict["detail_texts"] = visible_texts(detail_src)
            verdict["detail_package"] = PACKAGE in detail_src
        steps = {}
        home_texts = verdict["home_texts"]
        steps["home_content"] = {
            "pass": bool(verdict["package_in_home_source"]
                         and len(home_texts) >= 8
                         and not verdict["crash_dialog"]),
            "texts": len(home_texts),
        }
        steps["detail"] = {
            "pass": bool(verdict.get("detail_tapped")
                         and verdict.get("detail_package")),
            "tapped": verdict.get("detail_tapped"),
        }

        def snap(name):
            if screenshot(session_id, f"{out_dir}/{name}", key, secret):
                shots.append(name)
                return True
            return False

        def save_source(name, src):
            with open(f"{out_dir}/source-{name}.xml", "w",
                      encoding="utf-8", errors="replace") as f:
                f.write(src)

        # --- Play: tap Play on Detail, prove playback actually runs. ---
        play = {"tapped": tap_text(session_id, ["Play"], key, secret)}
        if play["tapped"]:
            needle, src = wait_for(
                session_id, ["Pause", "Buffering"], key, secret,
                timeout_s=90)
            if not needle:
                tap_center(session_id, key, secret)
                time.sleep(3)
                needle, src = wait_for(
                    session_id, ["Pause"], key, secret, timeout_s=30)
            play["control_seen"] = needle
            play["texts_1"] = visible_texts(src)
            clocks_1 = re.findall(r"\d+:\d{2}(?::\d{2})?", src)
            snap("05-player.png")
            save_source("player", src)
            time.sleep(14)
            src2 = ui_source(session_id, key, secret)
            if "Pause" not in src2:
                tap_center(session_id, key, secret)
                time.sleep(3)
                src2 = ui_source(session_id, key, secret)
            play["texts_2"] = visible_texts(src2)
            clocks_2 = re.findall(r"\d+:\d{2}(?::\d{2})?", src2)
            play["clocks_1"] = clocks_1[:6]
            play["clocks_2"] = clocks_2[:6]
            play["clock_advanced"] = bool(
                clocks_1 and clocks_2 and clocks_1 != clocks_2)
            play["pause_visible"] = "Pause" in src2
            snap("06-player-later.png")
            save_source("player-later", src2)
            play["package"] = PACKAGE in src2
            play["pass"] = bool(
                play["package"]
                and (play["pause_visible"] or play["clock_advanced"]))
            # Leave the player: back until the dock (Menu) is visible.
            for _ in range(3):
                press_back(session_id, key, secret)
                time.sleep(4)
                needle, _src = wait_for(
                    session_id, ["Menu"], key, secret, timeout_s=15)
                if needle:
                    break
        else:
            play["pass"] = False
        steps["play"] = play

        # --- Music dashboard from the dock. ---
        music = {"tapped": tap_text_last(session_id, ["Music"], key, secret)}
        if music["tapped"]:
            needle, src = wait_for(
                session_id,
                ["Song, album, artist or playlist", "Songs", "Radio"],
                key, secret, timeout_s=60)
            music["marker_seen"] = needle
            music["texts"] = visible_texts(src)
            music["empty_or_error"] = [
                t for t in music["texts"]
                if "No tracks" in t or "request failed" in t
                or "No source" in t or "unavailable" in t.lower()]
            snap("07-music.png")
            save_source("music", src)
            music["package"] = PACKAGE in src
            music["pass"] = bool(music["package"] and needle
                                 and "Music" in src)
            tap_text_last(session_id, ["Home"], key, secret)
            time.sleep(6)
        else:
            music["pass"] = False
        steps["music"] = music

        # --- Mihon keiyoushi: Menu > Sources > Providers > Mihon >
        # Repositories > first Install, no signer-block snackbar. ---
        mihon = {"seen_texts": []}
        try:
            mihon["menu_tapped"] = tap_text_last(
                session_id, ["Menu"], key, secret)
            time.sleep(4)
            mihon["sources_tapped"] = tap_text(
                session_id, ["Sources"], key, secret)
            needle, src = wait_for(
                session_id, ["Providers"], key, secret, timeout_s=45)
            mihon["browse_sources_marker"] = needle
            snap("08-sources.png")
            save_source("sources", src)
            mihon["providers_tapped"] = tap_text(
                session_id, ["Providers"], key, secret)
            needle, src = wait_for(
                session_id, ["Managed extensions", "Providers"],
                key, secret, timeout_s=45)
            mihon["providers_marker"] = needle
            # Mihon row sits below the fold: swipe until it is visible.
            for attempt in range(7):
                if "Mihon manga extensions" in src:
                    break
                swipe_up(session_id, key, secret)
                time.sleep(3)
                src = ui_source(session_id, key, secret)
            mihon["mihon_row_visible"] = "Mihon manga extensions" in src
            snap("09-providers.png")
            save_source("providers", src)
            mihon["mihon_tapped"] = (
                tap_text(session_id, ["Mihon"], key, secret)
                if mihon["mihon_row_visible"] else None)
            needle, src = wait_for(
                session_id, ["Repositories", "Add Mihon repo"],
                key, secret, timeout_s=45)
            mihon["mihon_screen_marker"] = needle
            mihon["repositories_tapped"] = tap_text(
                session_id, ["Repositories"], key, secret)
            # Repo catalogues fetch over the network; wait for keiyoushi
            # or any Install button, swiping to reveal the section.
            deadline = time.time() + 180
            src = ""
            while time.time() < deadline:
                src = ui_source(session_id, key, secret)
                if "keiyoushi" in src.lower() and "Install" in src:
                    break
                if "Install" in src and "extension" in src.lower():
                    break
                swipe_up(session_id, key, secret)
                time.sleep(6)
            mihon["keiyoushi_visible"] = "keiyoushi" in src.lower()
            mihon["repo_texts"] = visible_texts(src)
            snap("10-mihon-repos.png")
            save_source("mihon-repos", src)
            mihon["install_tapped"] = tap_text(
                session_id, ["Install"], key, secret)
            outcome = None
            if mihon["install_tapped"]:
                deadline = time.time() + 240
                while time.time() < deadline:
                    src = ui_source(session_id, key, secret)
                    texts = visible_texts(src)
                    for t in texts:
                        if t not in mihon["seen_texts"]:
                            mihon["seen_texts"].append(t)
                    if "Trust and install" in src:
                        mihon["trust_dialog"] = True
                        tap_text(session_id, ["Trust and install"],
                                 key, secret)
                        time.sleep(8)
                        continue
                    if any(t.startswith("Installed ") for t in texts):
                        outcome = "installed-snackbar"
                        break
                    if any("Install failed" in t or t.startswith("Blocked")
                           for t in texts):
                        outcome = "install-failed-snackbar"
                        break
                    time.sleep(6)
                # Snackbar may have expired; the row button flipping to
                # Installed (tab + row = at least two) also proves it.
                src = ui_source(session_id, key, secret)
                installed_count = src.count("Installed")
                mihon["installed_occurrences"] = installed_count
                if outcome is None and installed_count >= 2:
                    outcome = "installed-button"
                mihon["final_texts"] = visible_texts(src)
                snap("11-mihon-install.png")
                save_source("mihon-install", src)
            mihon["outcome"] = outcome
            signer_block = [t for t in mihon["seen_texts"]
                            if "not signed by the signer" in t
                            or "different signer" in t]
            mihon["signer_block_texts"] = signer_block
            mihon["pass"] = bool(
                mihon.get("install_tapped")
                and outcome in ("installed-snackbar", "installed-button")
                and not signer_block)
        except Exception as exc:  # recorded, never hidden
            mihon["error"] = str(exc)[:400]
            mihon["pass"] = False
        steps["mihon_keiyoushi_install"] = mihon

        verdict["screenshots"] = shots
        verdict["logcat"] = dump_logcat(
            session_id, f"{out_dir}/logcat.txt", key, secret)
        log_text = ""
        if verdict["logcat"]:
            with open(f"{out_dir}/logcat.txt", encoding="utf-8",
                      errors="replace") as f:
                log_text = f.read()
        log = analyze_logcat(log_text)
        verdict["logcat_analysis"] = log
        steps["splash_no_firebase_or_fatal"] = {
            "pass": bool(verdict["logcat"]
                         and not log["firebase_duplicate_app"]
                         and not log["fatal"]
                         and steps["home_content"]["pass"]),
            "firebase_duplicate_app": log["firebase_duplicate_app"],
            "fatal": log["fatal"],
            "firebase_error_lines": log["firebase_error_lines"],
        }
        # Playback corroboration from mpv/MediaKit logcat lines.
        steps["play"]["mediakit_mpv_line_count"] = (
            log["mediakit_mpv_line_count"])
        verdict["steps_detail"] = steps
        failed = [name for name, step in steps.items()
                  if not step.get("pass")]
        verdict["failed_steps"] = failed
        ok = bool(shots) and not failed
        verdict["result"] = "PASS" if ok else "FAIL"
        if not ok:
            verdict["reason"] = f"failed steps: {failed}"
        return verdict
    finally:
        session_call("DELETE", f"/session/{session_id}", key, secret,
                     timeout=60)


def main(argv):
    key = os.environ.get("TB_KEY", "")
    secret = os.environ.get("TB_SECRET", "")
    if not key or not secret:
        print("::notice::TB_KEY/TB_SECRET absen/sebagian — sesi TestingBot "
              "tidak dijalankan (nilai tidak dicetak).")
        return 2
    out_dir = os.environ.get("TB_OUT_DIR", "testingbot-out")
    os.makedirs(out_dir, exist_ok=True)
    build = os.environ.get("GITHUB_SHA", "local")[:12]
    attempts = []
    emu_apk = os.environ.get("TB_APK_EMULATOR", "")
    real_apk = os.environ.get("TB_APK_REAL", "")
    plan = []
    if real_apk and os.path.exists(real_apk):
        plan.append(("real-device", real_apk, True))
    if emu_apk and os.path.exists(emu_apk) and emu_apk != real_apk:
        plan.append(("emulator", emu_apk, False))
    if not plan:
        print("::error::TB_APK_EMULATOR/TB_APK_REAL tidak ada file-nya")
        return 1
    final = None
    for label, apk, real in plan:
        try:
            final = run_attempt(label, apk, real, key, secret, out_dir, build)
            attempts.append(final)
            break
        except Exception as exc:  # honest record, try next target
            attempts.append({"target": label, "result": "ERROR",
                             "reason": str(exc)[:800]})
            print(f"::warning::percobaan {label} gagal: {str(exc)[:300]}")
    verdict = {"build": build, "attempts": attempts,
               "result": (final or {}).get("result", "FAIL")}
    with open(f"{out_dir}/verdict.json", "w", encoding="utf-8") as f:
        json.dump(verdict, f, indent=2, ensure_ascii=False)
    print(json.dumps(verdict, indent=2, ensure_ascii=False)[:4000])
    return 0 if verdict["result"] == "PASS" else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
