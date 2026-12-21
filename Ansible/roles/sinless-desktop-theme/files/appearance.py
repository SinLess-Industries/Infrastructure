"""Manage selected GNOME appearance preferences for the current user."""
import argparse
import json
import re
from pathlib import Path

from gi.repository import Gio

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("wallpaper", type=Path)
action = parser.add_mutually_exclusive_group(required=True)
action.add_argument("--check", action="store_true")
action.add_argument("--apply", action="store_true")
args = parser.parse_args()

wallpaper = args.wallpaper.resolve()
if args.apply and not wallpaper.is_file():
    raise SystemExit("Installed wallpaper is missing")
uri = wallpaper.as_uri()
groups = [
    (Gio.Settings.new("org.gnome.desktop.background"), {
        "picture-uri": uri, "picture-uri-dark": uri, "picture-options": "zoom",
    }),
    (Gio.Settings.new("org.gnome.desktop.interface"), {
        "color-scheme": "prefer-dark", "accent-color": "green",
    }),
]
source = Gio.SettingsSchemaSource.get_default()
if source.lookup("org.gnome.Ptyxis.Profile", True):
    ptyxis = Gio.Settings.new("org.gnome.Ptyxis")
    profile = ptyxis.get_string("default-profile-uuid")
    if re.fullmatch("[a-f0-9]{32}", profile) and profile in ptyxis.get_strv("profile-uuids"):
        groups.append((Gio.Settings.new_with_path(
            "org.gnome.Ptyxis.Profile", f"/org/gnome/Ptyxis/Profiles/{profile}/"
        ), {"palette": "Sinless Gunmetal"}))

changes = []
for settings, plan in groups:
    for key, value in plan.items():
        if settings.get_string(key) != value:
            if not settings.is_writable(key):
                raise SystemExit(f"Desktop setting is locked: {key}")
            changes.append((settings, key, value))

if args.apply:
    for settings, key, value in changes:
        if not settings.set_string(key, value):
            raise SystemExit(f"Could not set desktop preference: {key}")
    Gio.Settings.sync()
    for settings, plan in groups:
        for key, value in plan.items():
            if settings.get_string(key) != value:
                raise SystemExit(f"Desktop preference did not persist: {key}")

print(json.dumps({"changed": bool(changes), "keys": [key for _, key, _ in changes]}))
