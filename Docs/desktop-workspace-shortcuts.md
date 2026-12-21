# SinLessDesktop workspace shortcuts

**Super** is the Windows-logo key on most keyboards.

## Jump directly to a workspace

| Shortcut | Workspace |
| --- | --- |
| **Super + 1** | General |
| **Super + 2** | Gaming |
| **Super + 3** | Development |
| **Super + 4** | Infrastructure |
| **Super + 5** | Game Dev |

## Switch or move a window

| Shortcut | Action |
| --- | --- |
| **Super + Page Up** | Switch to the workspace on the left |
| **Super + Page Down** | Switch to the workspace on the right |
| **Super + Shift + Page Up** | Move the focused window one workspace left |
| **Super + Shift + Page Down** | Move the focused window one workspace right |
| **Super + Home** | Jump to the first workspace (General) |

Switching workspaces leaves apps running where they are. The number shortcuts
switch workspaces instead of launching dock apps; the dock pins are unchanged.

The workspace order and direct shortcuts are managed in
`Ansible/group_vars/dev/workstation/60-desktop-workspaces.yaml`.
