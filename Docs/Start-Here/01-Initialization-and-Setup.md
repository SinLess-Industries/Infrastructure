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

To apply, run `task ansible:configure-workstation -- -K` after reviewing the preview. Desktop package groups are taken from `Ansible/group_vars/all/packages.yaml`; workstation preferences live in `Ansible/group_vars/dev/workstation.yaml`. The playbook installs Docker, Zsh, Nano, and Starship, reuses the Oh My Zsh role and dotfile templates, and backs up managed dotfiles before replacing them. It does not manage SSH, write infrastructure credentials, add your account to the Docker group, or contact Proxmox.

The base profile includes Zsh, Starship, Nano, fonts, Docker Engine and Compose. In the workstation vars file, list any of these under `workstation_profiles`; all are off by default:

- `development`: Python tooling, compilers and debuggers, Rust, Java, Maven, and Gradle.
- `infrastructure`: network and storage diagnostics and GitHub CLI. The existing repo initializer still handles controller CLIs such as kubectl, Helm, Terraform, and Flux.
- `game_dev`: Clang, CMake, Ninja, and Vulkan/SPIR-V tooling. It does not install engines or GPU drivers.

Removing a profile does not uninstall packages. Server profiles are unchanged.

### Desktop Zsh plugins and Starship

Run `task ansible:shell-health` (or `python3 scripts/check-workstation-shell.py`) to check desktop commands. Once the managed shell is installed, it also times a cold-cache interactive config startup and checks plugins and completion in a temporary home, without prompting, updating plugins, or applying the playbook. Review each project’s `.envrc` and run `direnv allow` yourself before it loads.

Add bundled Oh My Zsh plugin names under `workstation_extra_omz_plugins` in `Ansible/group_vars/dev/workstation.yaml`. Add a Git-based plugin under `workstation_extra_zsh_plugins` with the existing `name`, `repo`, `version`, and `enabled` fields. The shell role installs enabled Git plugins and the template loads them once with Oh My Zsh. Disabled plugins are omitted. Starship is initialized after Oh My Zsh with its theme disabled; avoid adding another plugin or theme that also owns the prompt.
