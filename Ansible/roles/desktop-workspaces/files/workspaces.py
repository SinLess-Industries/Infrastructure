"""Apply fixed, named GNOME workspaces for the logged-in user."""
import argparse
import json

from gi.repository import Gio, GLib

parser = argparse.ArgumentParser(description=__doc__)
mode = parser.add_mutually_exclusive_group(required=True)
mode.add_argument("--apply", action="store_true")
mode.add_argument("--check", action="store_true")
parser.add_argument("names", type=json.loads)
shortcuts = parser.add_mutually_exclusive_group()
shortcuts.add_argument("--direct-shortcuts", action="store_true")
shortcuts.add_argument("--keep-shortcuts", action="store_true")
args = parser.parse_args()
names = args.names
if (not isinstance(names, list) or not 1 <= len(names) <= 36
        or any(not isinstance(x, str) or not x.strip() for x in names)
        or len(names) != len(set(names))):
    parser.error("provide 1-36 unique, nonblank workspace names")

wm = Gio.Settings.new("org.gnome.desktop.wm.preferences")
mutter = Gio.Settings.new("org.gnome.mutter")
plan = [
    (wm, "num-workspaces", GLib.Variant("i", len(names))),
    (wm, "workspace-names", GLib.Variant("as", names)),
    (mutter, "dynamic-workspaces", GLib.Variant("b", False)),
]
if args.direct_shortcuts:
    source = Gio.SettingsSchemaSource.get_default()
    windows = Gio.Settings.new("org.gnome.desktop.wm.keybindings")
    shell = Gio.Settings.new("org.gnome.shell.keybindings")
    dockschema = "org.gnome.shell.extensions.dash-to-dock"
    dock_info = source.lookup(dockschema, True)
    dock = Gio.Settings.new(dockschema) if dock_info else None
    for n in range(1, min(len(names), 5) + 1):
        shortcut = f"<Super>{n}"
        conflicts = {shortcut.casefold(), f"<Mod4>{n}".casefold()}
        dock_key = f"app-hotkey-{n}"
        targets = [(shell, f"switch-to-application-{n}")]
        if dock is not None and dock_info.has_key(dock_key):
            targets.append((dock, dock_key))
        # Clear only the exact overlapping digit accelerator, not modified
        # variants (e.g. Ctrl+Super+digit) or other dock hotkeys.
        for settings, key in targets:
            kept = [binding for binding in settings.get_strv(key)
                    if binding.casefold() not in conflicts]
            plan.append((settings, key, GLib.Variant("as", kept)))
        key = f"switch-to-workspace-{n}"
        current = windows.get_strv(key)
        if not any(binding.casefold() in conflicts for binding in current):
            current.append(shortcut)
        plan.append((windows, key, GLib.Variant("as", current)))

changes = [(settings, key, target) for settings, key, target in plan
           if settings.get_value(key).unpack() != target.unpack()]
for settings, key, target in changes:
    if not settings.is_writable(key):
        raise SystemExit(f"GNOME preference is locked: {key}")
if args.apply:
    for settings, key, target in changes:
        if not settings.set_value(key, target):
            raise SystemExit(f"GNOME did not accept preference: {key}")
    Gio.Settings.sync()
    for settings, key, target in plan:
        if settings.get_value(key).unpack() != target.unpack():
            raise SystemExit(f"GNOME preference verification failed: {key}")
print(json.dumps({"changed": bool(changes), "names": names}))
