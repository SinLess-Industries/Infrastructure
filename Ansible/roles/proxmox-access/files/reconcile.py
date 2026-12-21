"""Plan/add expressly selected Proxmox permissions. Never mutate in preview."""
import json
import re
import socket
import subprocess
import sys


def insist(ok, message):
    if not ok:
        raise ValueError(message)


def tokens(values):
    if isinstance(values, str):
        return {s for s in re.split(r"[\s,]+", values) if s}
    if isinstance(values, list):
        return set(values)
    return set()


def pve(*args):
    result = subprocess.run(["pveum", *args], text=True, capture_output=True, check=False)
    if result.returncode:
        raise RuntimeError("Proxmox permission operation failed: " + " ".join(args[:3]))
    return result.stdout


def listing(*scope):
    return json.loads(pve(*scope, "list", "--output-format", "json"))


def build_plan(request, users, groups, roles, acl):
    operator = request["operator"] + "@pve"
    root = {k["userid"]: k for k in users}
    actual_groups = {k["groupid"] for k in groups}
    actual_roles = {k["roleid"]: tokens(k.get("privs")) for k in roles}
    named_roles = request["roles"]
    named_groups = request["groups"]
    services = request["service_users"]
    result = []

    def add(description, *argv):
        result.append((description, argv))

    insist("root@pam" in root and "Administrator" in actual_roles,
           "Unexpected cluster realm or missing built-in root/Administrator; refusing access changes.")
    insist(not any(x.split("@", 1)[0] == request["operator"] and x != operator for x in root),
           "The operator already exists in another Proxmox realm; choose the intended identity before applying.")
    for name, privileges in sorted(named_roles.items()):
        insist(re.fullmatch(r"[A-Za-z][\w.-]{0,63}", name, re.ASCII) and
               name != "Administrator" and not name.startswith("PVE"),
               "Only explicitly selected custom Proxmox roles can be created.")
        insist(isinstance(privileges, list) and privileges and
               all(isinstance(p, str) and re.fullmatch(r"[A-Za-z][A-Za-z0-9.]+", p)
                   for p in privileges), "Invalid Proxmox privilege list.")
        if name in actual_roles:
            insist(actual_roles[name] == set(privileges),
                   f"Custom role {name} differs; review existing privileges rather than replacing them.")
        else:
            add(f"Create custom role {name}", "role", "add", name, "--privs", ",".join(sorted(set(privileges))))
    for name, comment in sorted(named_groups.items()):
        insist(re.fullmatch(r"[A-Za-z][\w.-]{0,63}", name, re.ASCII),
               "Invalid Proxmox group identifier.")
        if name not in actual_groups:
            add(f"Create group {name}", "group", "add", name, "--comment", comment)

    def principal(userid, comment, desired_groups, roles_to_add, path):
        item = root.get(userid)
        if item is not None:
            insist(item.get("enable", 1) not in [0, False, "0", "false"],
                   f"Existing account {userid} is disabled; review it before granting access.")
        else:
            add(f"Create account {userid} without a password or token", "user", "add", userid,
                "--comment", comment)
        have_groups = tokens(item.get("groups")) if item else set()
        merged = have_groups | set(desired_groups)
        if merged != have_groups:
            add(f"Add selected groups for {userid}", "user", "modify", userid,
                "--groups", ",".join(sorted(merged)))
        for role in sorted(set(roles_to_add)):
            if not any(row.get("type") == "user" and row.get("ugid") == userid and row.get("path") == path
                       and row.get("roleid") == role and str(row.get("propagate", 1)) == "1"
                       for row in acl):
                add(f"Grant {role} to {userid} at {path}", "acl", "modify", path,
                    "--users", userid, "--roles", role, "--propagate", "1")

    principal(operator, request["operator_comment"], [], ["Administrator"], "/")
    for name, spec in sorted(services.items()):
        insist(re.fullmatch(r"[a-z][a-z0-9_.-]{0,63}", name) and
               name not in {"root", request["operator"]}, "Invalid selected service identity.")
        insist(spec["realm"] == "pve", "Service accounts must be Proxmox-local, not PAM users.")
        insist(isinstance(spec["groups"], list) and set(spec["groups"]) <= set(named_groups),
               f"Select the required groups explicitly for {name}.")
        insist(isinstance(spec["roles"], list) and set(spec["roles"]) <= set(named_roles) | {"PVEAuditor"}
               and all(r in actual_roles or r in named_roles for r in spec["roles"]),
               f"Select the required roles explicitly for {name}; Administrator is not allowed.")
        insist(isinstance(spec["acl_path"], str) and re.fullmatch(r"/(?:[A-Za-z0-9_.-]+/)*[A-Za-z0-9_.-]*",
               spec["acl_path"]) and ".." not in spec["acl_path"].split("/"), "Invalid Proxmox ACL path.")
        principal(name + "@pve", spec["comment"], spec["groups"], spec["roles"], spec["acl_path"])
    return result


def main():
    if len(sys.argv) != 2 or sys.argv[1] not in {"preview", "apply"}:
        raise ValueError("Expected preview or apply.")
    request = json.load(sys.stdin)
    insist(socket.gethostname().split(".", 1)[0] == request["writer"],
           "Refusing permission management from a non-designated node.")
    plan = build_plan(request, listing("user"), listing("group"), listing("role"), listing("acl"))
    if sys.argv[1] == "apply":
        for _, argv in plan:
            pve(*argv)
        insist(not build_plan(request, listing("user"), listing("group"), listing("role"), listing("acl")),
               "Post-apply permission verification found drift; review the cluster before retrying.")
    print(json.dumps({"changes": [description for description, _ in plan]}))


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, ValueError, TypeError, KeyError, OSError) as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
