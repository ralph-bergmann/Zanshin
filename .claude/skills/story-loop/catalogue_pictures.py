"""Opens use cases of the component catalogue and saves a picture of each one, in light and in dark.

Usage: python3 -I catalogue_pictures.py <VM service URI of the running catalogue> <folder> <use case path>...

Prints one line per picture. Exit 1 when no use case is named, one does not exist or a picture is old. Such a use case
has no file in the folder then, also none of an earlier run.
"""

import base64
import json
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

if len(sys.argv) < 4:
    sys.exit("Name the address, the folder and at least one use case.")
URI, FOLDER, USE_CASES = sys.argv[1].rstrip("/"), Path(sys.argv[2]), sys.argv[3:]


def call(method, **args):
    with urllib.request.urlopen(f"{URI}/{method}?{urllib.parse.urlencode(args)}", timeout=60) as answer:
        reply = json.load(answer)
    if "error" in reply:
        raise RuntimeError(reply["error"].get("data", {}).get("details") or reply["error"]["message"])
    return reply["result"]


def picture(use_case, theme):
    call("ext.flutter.zanshinCatalogue.open", isolateId=MAIN, path=use_case, theme=theme)
    time.sleep(1)
    # WHY: a covered window draws no frame by itself. This call, the core of a hot reload, draws one.
    call("ext.flutter.reassemble", isolateId=MAIN)
    return base64.b64decode(call("ext.flutter.marionette.takeScreenshots", isolateId=MAIN)["screenshots"][0])


MAIN = next(isolate["id"] for isolate in call("getVM")["isolates"] if isolate["name"] == "main")
FOLDER.mkdir(parents=True, exist_ok=True)
failed = False
for use_case in USE_CASES:
    files = {name: FOLDER / f"{use_case.replace('/', '-')}-{name}.png" for name in ("light", "dark")}
    for file in files.values():
        file.unlink(missing_ok=True)
    try:
        before = picture(use_case, "night")
        for theme, name in (("paper", "light"), ("night", "dark")):
            now = picture(use_case, theme)
            # Two themes never look the same, so an equal picture still shows the theme before.
            if now == before:
                print(f"OLD PICTURE, nothing was drawn: {use_case} {name}")
                failed = True
            else:
                files[name].write_bytes(now)
                print(files[name])
            before = now
    except RuntimeError as error:
        print(f"NO PICTURE: {error}")
        failed = True
sys.exit(1 if failed else 0)
