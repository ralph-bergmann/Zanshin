"""Checks that BMad accepts our settings and that every text in them reaches the files a run reads.

Usage: python3 -I check_settings.py <project root> <folder of the bmad-method skills>

BMad's own check does not notice a misspelled or dropped field inside a reviewer's entry: BMad then leaves the text out.
So this script looks for each text of our settings in the pages BMad makes from them.
"""

import json
import re
import subprocess
import sys
import tomllib
from pathlib import Path

PROJECT, SKILLS = (Path(arg).resolve() for arg in sys.argv[1:3])

SETTINGS = {
    "bmad-agent-po": ["bmad-agent-po.toml", "rules.toml"],
    "bmad-build-auto": ["bmad-build-auto.toml"],
}

# These values choose something. BMad does not print them as text.
NOT_TEXT = {"id", "match", "review"}


def bmad(script, skill, *args):
    command = ["uv", "run", "--no-cache", str(PROJECT / "_bmad/scripts" / script)]
    command += ["--project-root", str(PROJECT), "--no-workspace", "--skill", str(SKILLS / skill), *args]
    done = subprocess.run(command, capture_output=True, text=True)
    # BMad's check also fails when it finds an error in the settings. It then still prints its report, as JSON.
    if done.returncode != 0 and not done.stdout.startswith("{"):
        sys.exit(f"{script} failed for {skill}:\n{done.stdout}{done.stderr}")
    return done.stdout


def folded(text):
    return " ".join(text.split())


def texts(value, key=""):
    if isinstance(value, dict):
        for name, inner in value.items():
            yield from texts(inner, name)
    elif isinstance(value, list):
        for inner in value:
            yield from texts(inner, key)
    elif isinstance(value, str) and key not in NOT_TEXT:
        yield key, folded(value)


problems = []
for skill, names in SETTINGS.items():
    report = json.loads(bmad("resolve_customization.py", skill, "--check"))
    problems += [f"{skill}: {found['message']}" for found in report["errors"] + report["warnings"]]
    if report["errors"]:
        continue  # BMad does not render a skill whose settings have errors.

    entry = bmad("render_skill.py", skill, "--require-version", "2")
    folder = re.search(rf"(/[^\s`\"]*/_bmad/render/{skill}/[^/\s]+/[^/\s`\"]+)/", entry)
    if not folder:
        sys.exit(f"{skill}: the rendered skill does not name the folder of its pages")
    # Only the pages count. The folder's manifest.json also keeps the fields that BMad dropped.
    rendered = " ".join(folded(page.read_text(encoding="utf-8")) for page in Path(folder[1]).rglob("*.md"))

    for name in names:
        file = PROJECT / "_bmad/custom" / name
        if not file.exists():
            problems.append(f"{skill}: _bmad/custom/{name} is missing")
            continue
        for key, text in texts(tomllib.loads(file.read_text(encoding="utf-8"))):
            if text not in rendered:
                problems.append(f"{skill}: {name}: `{key}` does not reach a run: {text[:90]}")

version = json.loads((SKILLS.parent / ".claude-plugin/plugin.json").read_text(encoding="utf-8"))["version"]
print(f"bmad-method {version}")
print("\n".join(problems) or "All settings reach the runs.")
sys.exit(1 if problems else 0)
