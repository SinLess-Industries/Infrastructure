"""Set the local GNOME Shell favorites without changing the dock layout."""
import argparse
import json
import re

from gi.repository import Gio

parser = argparse.ArgumentParser(description=__doc__)
mode = parser.add_mutually_exclusive_group(required=True)
mode.add_argument("--check", action="store_true")
mode.add_argument("--apply", action="store_true")
parser.add_argument("favorites", type=json.loads)
args = parser.parse_args()
favorites = args.favorites
if (not isinstance(favorites, list) or not favorites
        or any(not isinstance(app, str) or not re.fullmatch(r"[A-Za-z0-9_.-]+\.desktop", app)
               for app in favorites)
        or len(favorites) != len(set(favorites))):
    parser.error("favorites must be a nonempty list of unique desktop IDs")

missing = [app for app in favorites if Gio.DesktopAppInfo.new(app) is None]
if missing:
    raise SystemExit(f"Installed desktop launchers not found: {', '.join(missing)}")

settings = Gio.Settings.new("org.gnome.shell")
key = "favorite-apps"
changed = settings.get_strv(key) != favorites
if changed and not settings.is_writable(key):
    raise SystemExit("GNOME dock favorites are locked")
if changed and args.apply:
    if not settings.set_strv(key, favorites):
        raise SystemExit("GNOME did not accept the dock favorites")
    Gio.Settings.sync()
    if settings.get_strv(key) != favorites:
        raise SystemExit("GNOME dock favorites did not persist")
print(json.dumps({"changed": changed, "favorites": favorites}))
