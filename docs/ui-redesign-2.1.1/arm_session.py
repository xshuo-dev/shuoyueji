"""Re-arm the persisted Supabase session on a test emulator.

The local docker stack is down, so a real token refresh cannot happen. Supabase
only refreshes when the stored expiry has passed; pushing the expiry far into
the future keeps `currentSession` valid locally and lets the UI render the
authenticated (offline) state for screenshots.
"""

import json
import os
import re
import subprocess

ADB = os.path.join(
    os.environ.get("LOCALAPPDATA", ""),
    "Android", "Sdk", "platform-tools", "adb.exe",
)
SERIAL = os.environ.get("EMU_SERIAL", "emulator-5558")
PKG = "com.peakvision.between_us"
PREF = "shared_prefs/FlutterSharedPreferences.xml"
FAR = 4102444800  # 2100-01-01

xml = subprocess.run(
    [ADB, "-s", SERIAL, "exec-out", "run-as", PKG, "cat",
     "/data/data/%s/%s" % (PKG, PREF)],
    capture_output=True,
).stdout
text = xml.decode("utf-8", "replace")
if "<map>" not in text:
    raise SystemExit("prefs not readable: %r" % text[:300])

m = re.search(r'<string name="flutter\.([^"]*auth-token)">(.*?)</string>', text, re.S)
if not m:
    raise SystemExit("auth token entry not found")
key, payload = m.group(1), m.group(2)
data = json.loads(
    payload.replace("&quot;", '"').replace("&amp;", "&").replace("&lt;", "<").replace("&gt;", ">")
)
sess = data.get("currentSession") or data
for target in (sess, data):
    if isinstance(target, dict) and "expires_at" in target:
        target["expires_at"] = FAR
if "expiresAt" in data:
    data["expiresAt"] = FAR
new_payload = json.dumps(data, ensure_ascii=False).replace('"', "&quot;")

updated = text[:m.start(2)] + new_payload + text[m.end(2):]
local = os.path.join(os.environ.get("TEMP", "."), "prefs_armed.xml")
with open(local, "wb") as f:
    f.write(updated.encode("utf-8"))

subprocess.run([ADB, "-s", SERIAL, "push", local, "/data/local/tmp/prefs_armed.xml"], check=True,
               capture_output=True)
subprocess.run(
    [ADB, "-s", SERIAL, "shell", "run-as", PKG, "cp", "/data/local/tmp/prefs_armed.xml",
     "/data/data/%s/%s" % (PKG, PREF)],
    check=True, capture_output=True,
)
subprocess.run([ADB, "-s", SERIAL, "shell", "am", "force-stop", PKG], capture_output=True)
print("session expiry re-armed for", data.get("expires_at"))