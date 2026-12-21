# Initialization and Setup

In this section we will cover the initial setup and configuration required to get started with our project. This includes installing necessary software, setting up your development environment, and configuring any required tools.

## Step 1: Install Required Software

Before we can begin, you will need to install the following software:

- [Go Task](https://taskfile.dev/#/installation): A task runner that will help us automate our workflow.

## Step 2: Set Up Your Development Environment

Next, you will need to set up your development environment. This includes configuring your code editor and terminal to work with our project.

On a fresh workstation, run `./scripts/initialize-repo.sh --check` for a local preflight. It does not use sudo, download packages, or change the machine. The normal `./scripts/initialize-repo.sh` installs missing bootstrap dependencies, including Python venv support on Ubuntu and Debian, and sets up Go Task and Ansible. Passwordless sudo remains optional.

If Go Task and Python are already set up, initialize the repository with:

```bash
task init
```

the task will create a pythong virtual environment and install all the required dependencies for our project. It will set up ansible and all the required modules and roles.

## Step 3: Configure Your Tools

Finally, you will need to configure any tools that you will be using for development. This may include setting up your code editor with the necessary plugins and extensions, as well as configuring your terminal for easier navigation and command execution.

we use the following command to setup our environment and create the required files and certs to get starte:

```bash
task ansible:configure-localhost
```

This command will create the necessary files and certificates to get started with our project. It will also configure Ansible to work with your local environment.

it will also conficure the unified shell environment for you to use.

## Conclusion

By following these steps, you should now have a fully initialized and configured environment ready for development. You can now proceed to the next section where we will cover how to use the tools and features of our project effectively.

## Desktop-only workstation setup

Bootstrap explicitly with `task ansible:bootstrap-workstation` if the repo’s Ansible environment is missing. Then preview with `task ansible:preview-workstation -- -K`. Preview and apply never run bootstrap implicitly. The `-K` option prompts for normal sudo authentication in your own terminal; omit it if passwordless sudo already applies. Check mode does not refresh APT metadata, and shell changes are deferred if Zsh is not yet installed.

For a read-only preflight after Ansible is installed, without Go Task dependencies or sudo:

```bash
ANSIBLE_CONFIG=Ansible/ansible.cfg Ansible/.venv/bin/ansible-playbook \
  -i Ansible/inventory/dev.yaml Ansible/playbooks/configure-workstation.yaml \
  --tags workstation-preflight
```

To apply, run `task ansible:configure-workstation -- -K` after reviewing the preview. Desktop package groups are taken from `Ansible/group_vars/all/packages/20-apt-catalog.yaml`; workstation preferences live in `Ansible/group_vars/dev/workstation/`. The playbook installs Docker, Zsh, Nano, and Starship, reuses the Oh My Zsh role and dotfile templates, and backs up managed dotfiles before replacing them. It does not manage SSH, write infrastructure credentials, add your account to the Docker group, or contact Proxmox.

The base profile includes Zsh, Starship, Nano, fonts, Docker Engine and Compose. SinLessDesktop also selects Rust (Cargo, rustfmt and Clippy), JDK 21 and Maven, Vulkan headers and shader tools, and Ubuntu’s CUDA toolkit (including nvcc) plus nvtop. This does not manage NVIDIA drivers or configure GPU access for Docker. In the workstation vars file, `game_dev` is enabled by default for SinLessDesktop. The other profiles remain opt-in under `workstation_profiles`:

- `development`: Python tooling, compilers and debuggers, Rust, Java, Maven, and Gradle.
- `infrastructure`: network and storage diagnostics and GitHub CLI. The existing repo initializer still handles controller CLIs such as kubectl, Helm, Terraform, and Flux.
- `game_dev`: Blender, Krita, Audacity, Git LFS, ccache, native builds and Vulkan validation, plus pinned Unity and configured Unreal Editor downloads. It does not change GPU drivers.

Removing a profile does not uninstall packages. Server profiles are unchanged.

After applying the workstation playbook, run `task ansible:workstation-health` (or `python3 scripts/check-workstation-tools.py`). It compiles and runs small Rust and Java programs, checks that Vulkan sees the NVIDIA GPU reported by `nvidia-smi`, and compiles and runs a CUDA kernel. All test files are temporary; the check needs no sudo, and does not install packages or change Docker. It returns a failure status if tooling is missing or a check fails.

### Game-development toolchain

The default `game_dev` profile installs the creative apps and native tooling. Remove it from `workstation_profiles` for a leaner install. Blender, Krita, and Audacity provide their standard app icons. The vendor editors are installed in versioned directories under `~/.local/opt/sinless-game-dev` with per-user launchers in Ubuntu’s **Show Apps** grid; no shortcuts are created on the desktop.

- **Unity:** the pinned [Unity Linux manual installer](https://unity.com/releases/editor/whats-new/6000.3.30f1) downloads automatically on an apply. The playbook uses HTTPS, the expected archive size, and Unity's published MD5 to detect corruption. A trusted SHA-256 can override the MD5. Unity lists Ubuntu 22.04 and 24.04 for this editor release; Ubuntu 26.04 compatibility has not been verified. Editor activation, Unity Hub, and optional build modules are separate.
- **Unreal:** get an authorized Linux installed-build ZIP download link via [Epic’s Linux quickstart](https://dev.epicgames.com/documentation/en-us/unreal-engine/linux-development-quickstart-for-unreal-engine). Supply `UE_LINUX_VERSION`, `UE_LINUX_DOWNLOAD_URL`, and `UE_LINUX_SHA256` in your shell environment before applying. An expired link needs to be refreshed. Keep signed URLs out of shell history and Git; the playbook hides the download task’s details. An unconfigured Unreal download is skipped with a message.

Preview mode does not download or extract either editor. Vendor installers are checked before they are extracted; previews do not verify licenses or start the editors.

### Desktop rollback and hardware status

An explicit apply pins a snapshot before changing any managed shell dotfiles. The snapshot is account-private and lives outside the checkout. Preview and preflight do not create one. List snapshot IDs with `task ansible:workstation-dotfile-snapshots`. Preview with `task ansible:workstation-rollback -- SNAPSHOT_ID`, then add `--apply` to restore. Before restoring, the task saves your current files as another snapshot. A restore can remove managed files that did not exist in the selected snapshot; it does not roll back packages, plugins, or your login shell. Run the rollback as your desktop user, not with sudo.

Run `task ansible:workstation-status` for disk capacity, SMART health, sensor temperatures, and NVIDIA usage and temperature. SMART may be unavailable for drives your normal account cannot query or drives in standby. The status task does not elevate privileges, start a monitoring service, or change the desktop.

### Encrypted Projects backups

The offsite Restic target uses the existing `sinless-industries` bucket at `workstation-backups/sinlessdesktop/projects/`, separate from other data. Ansible installs Restic and manages account-private setup files. It does not initialize the repository, upload files, prune snapshots, or enable a timer.

1. Store offsite credentials in the private age/SOPS file `~/.config/sinless-workstation/offsite-backup.sops.yaml` (mode `0600`) using the top-level keys `account_id`, `access_key_id`, `secret_access_key`, and `password` (plus `session_token` for temporary R2 access). Ansible decrypts it in memory. As an alternative, the `WORKSTATION_R2_*` and `WORKSTATION_RESTIC_PASSWORD` variables can be provided locally. Use bucket-scoped R2 credentials. Keep an independent, secured recovery copy of the encrypted SOPS file and its age identity, or the Restic password in a password manager. Do not put raw credentials or private keys in Git or shell history.
2. Run `task ansible:configure-workstation-backup` to configure only backups, or let the full workstation apply do it. Add `-- --check` to preview without writing. Ansible stores the config and new credentials in `~/.config/sinless-workstation/` with mode `0600`. It preserves existing credential files and keeps secrets out of output. If credentials are missing it writes a scaffold and reports what is needed. To rotate or replace existing credentials later, update the protected files locally; rerunning Ansible does not overwrite them. The config example shows how to add TrueNAS separately.
3. Run `task ansible:workstation-backup-init -- r2 --apply` once. Then dry-run with `task ansible:workstation-backup -- r2` and add `--run` for the first actual backup.
4. Run `task ansible:workstation-restore-test -- r2 "Project Name"` to restore and verify one project in a private scratch directory. Open the restored copy to finish the test. This task cannot overwrite the live project.

Backups refuse to run if the Projects drive is unmounted or empty. The backup keeps working files, Git data, and original assets, and skips generated Unity/Unreal caches in detected projects. It excludes the local plaintext copy of the SOPS bootstrap key; keep a separate, secure recovery copy of that key. To use TrueNAS, set the backup share's mount and repository paths, run the same tasks with `truenas` in place of `r2`, and verify a restore from that target too. Decide on retention and scheduling after the manual restore test succeeds.

### Desktop Zsh plugins and Starship

Run `task ansible:shell-health` (or `python3 scripts/check-workstation-shell.py`) to check desktop commands. Once the managed shell is installed, it also times a cold-cache interactive config startup and checks plugins and completion in a temporary home, without prompting, updating plugins, or applying the playbook. Review each project’s `.envrc` and run `direnv allow` yourself before it loads.

Add bundled Oh My Zsh plugin names under `workstation_extra_omz_plugins` in `Ansible/group_vars/dev/workstation/50-shell.yaml`. Add a Git-based plugin under `workstation_extra_zsh_plugins` with the existing `name`, `repo`, `version`, and `enabled` fields. The shell role installs enabled Git plugins and the template loads them once with Oh My Zsh. Disabled plugins are omitted. Starship is initialized after Oh My Zsh with its theme disabled; avoid adding another plugin or theme that also owns the prompt.
