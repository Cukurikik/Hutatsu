#!/usr/bin/env python3
"""TestingBot fresh-install verification for Hutatsu (stdlib only).

Uploads split APKs to TestingBot Storage, opens an Appium UiAutomator2
session with fullReset (fresh install, zero input), captures screenshots,
UI source and logcat, and writes an honest verdict.json.

Order: Android emulator first (x86_64 split, owner asked for the
TestingBot emulator); if session creation fails there, retry once on a
real device with the arm64-v8a split. The verdict records which target
actually ran. PASS requires upload + session + screenshot + UI source
showing our package in the foreground; anything less is FAIL with the
reason. Content presence is reported as observed texts, never assumed.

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
    status, raw = session_call(
        "GET", f"/session/{session_id}/screenshot", key, secret)
    if status != 200:
        return False
    b64 = json.loads(raw).get("value", "")
    if not b64:
        return False
    with open(out_path, "wb") as f:
        f.write(base64.b64decode(b64))
    return os.path.getsize(out_path) > 0


def ui_source(session_id, key, secret):
    status, raw = session_call(
        "GET", f"/session/{session_id}/source", key, secret)
    if status != 200:
        return ""
    return json.loads(raw).get("value", "") or ""


def tap_text(session_id, texts, key, secret):
    """Tap first element whose text/content-desc matches; return hit text."""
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
        verdict["screenshots"] = shots
        verdict["logcat"] = dump_logcat(
            session_id, f"{out_dir}/logcat.txt", key, secret)
        ok = (bool(shots) and verdict["package_in_home_source"]
              and not verdict["crash_dialog"])
        verdict["result"] = "PASS" if ok else "FAIL"
        if not ok:
            verdict["reason"] = (
                "screenshot/package/crash check: "
                f"shots={shots} package={verdict['package_in_home_source']} "
                f"crash_dialog={verdict['crash_dialog']}")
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
    if emu_apk and os.path.exists(emu_apk):
        plan.append(("emulator", emu_apk, False))
    if real_apk and os.path.exists(real_apk):
        plan.append(("real-device", real_apk, True))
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
