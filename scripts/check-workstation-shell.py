#!/usr/bin/env python3
"""Check managed workstation Zsh startup in a disposable home."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

PROBE = r'''
  zstyle ':omz:update' mode disabled
  export DISABLE_AUTO_UPDATE=true
  zmodload zsh/datetime
  t=$EPOCHREALTIME
  [[ ! -f "$HOME/.zshenv" ]] || source "$HOME/.zshenv"
  source "$HOME/.zshrc"
  printf 'Interactive config startup: %.0f ms (cold cache)\n' "$(( (EPOCHREALTIME - t) * 1000 ))"
  result=0
  if (( $+functions[compdef] && ${#_comps} )); then
    print 'Completion: initialized'
  else
    print 'Completion: not initialized'
    result=1
  fi
  for plugin in "${plugins[@]}"; do
    local custom="${ZSH_CUSTOM:-$ZSH/custom}/plugins/$plugin"
    local builtin="$ZSH/plugins/$plugin"
    if [[ -r "$custom/$plugin.plugin.zsh" || -r "$custom/_$plugin" ||
          -r "$builtin/$plugin.plugin.zsh" || -r "$builtin/_$plugin" ||
          ( "$plugin" == zsh-completions && -d "$custom/src" ) ]]; then
      continue
    fi
    print -r -- "Plugin files missing: $plugin"
    result=1
  done
  printf 'Configured plugins checked: %d\n' "${#plugins}"
  for entry in direnv:_direnv_hook zoxide:__zoxide_z; do
    tool=${entry%%:*}
    hook=${entry#*:}
    if command -v "$tool" >/dev/null 2>&1; then
      if (( $+functions[$hook] )); then
        print -r -- "$tool: initialized"
      else
        print -r -- "$tool: installed but hook not loaded"
        result=1
      fi
    fi
  done
  exit "$result"
'''


def main():
    home = Path.home()
    config = Path(os.environ.get("ZDOTDIR") or home)
    path = os.environ.get("PATH", os.defpath)
    zsh = shutil.which("zsh", path=path)
    missing = [tool for tool in ("zsh", "starship", "direnv", "zoxide")
               if not shutil.which(tool, path=path)]
    print("Missing workstation commands: " + ", ".join(missing) if missing
          else "Workstation commands: present", flush=True)
    rc = config / ".zshrc"
    if not zsh or not rc.is_file() or "# Zsh Shell Configuration" not in rc.read_text():
        print("Startup, plugins, and completion: not checked; managed Zsh setup is not installed.")
        return 1
    omz = Path(os.environ.get("ZSH") or home / ".oh-my-zsh")
    if not (omz / "oh-my-zsh.sh").is_file():
        print("Oh My Zsh is missing. Startup probe skipped.")
        return 1
    try:
        with tempfile.TemporaryDirectory(prefix="workstation-shell-check-") as scratch:
            temp = Path(scratch)
            for name in (".zshenv", ".zshrc", ".zsh_aliases", ".zsh_prompt"):
                if (config / name).is_file():
                    shutil.copyfile(config / name, temp / name)
            shutil.copytree(omz, temp / ".oh-my-zsh", symlinks=True,
                            ignore=shutil.ignore_patterns(".git"))
            env = {"HOME": scratch, "ZDOTDIR": scratch, "PATH": path,
                   "TERM": os.environ.get("TERM") or "dumb",
                   "LANG": os.environ.get("LANG") or "C.UTF-8",
                   "ZSH_AUTO_START_SSH_AGENT": "0", "ZSH_AUTO_ADD_SSH_KEYS": "0"}
            probe = subprocess.run([zsh, "-fic", PROBE], cwd=scratch, env=env, timeout=20)
            return int(bool(missing or probe.returncode))
    except (OSError, subprocess.TimeoutExpired) as error:
        print(f"Startup probe unavailable: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
