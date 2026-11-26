#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

require_nonroot

missing=()

for tool in gum jq python3 git; do
    command -v "$tool" >/dev/null 2>&1 ||
        missing+=("nixpkgs#$tool")
done

if ((${#missing[@]})); then
    exec "${NIX[@]}" shell \
        --inputs-from "$ROOT" \
        "${missing[@]}" \
        -c bash "$ROOT/tools/export.sh" "$@"
fi

gum style \
    --foreground 141 \
    --border rounded \
    --padding "1 3" \
    "NIX-VER | Public export" \
    "Create an independent configuration repository"

echo
echo "The export excludes:"
echo "  - Personal hosts and hardware configurations"
echo "  - Encrypted secrets and age recipients"
echo "  - Existing Git history and remotes"
echo "  - Private keys and build results"
echo
echo "Shared configuration still requires a privacy review."

destination="$(gum input \
    --header "Export destination" \
    --value "$HOME/nix-public")" || exit 0

[[ -n "$destination" ]] ||
    die "No destination specified."

destination="$(realpath -m "$destination")"

[[ "$destination" != "$ROOT" ]] ||
    die "Cannot export over the current repository."

[[ "$destination" != "$ROOT/"* ]] ||
    die "Destination must be outside the source repository."

[[ ! -e "$destination" && ! -L "$destination" ]] ||
    die "Destination already exists."

required=(
    flake.nix
    flake.lock
    nix-ver.sh
    lib/mk-hosts.nix
    mods/default.nix
    mods/core.nix
    mods/user.nix
    mods/secrets.nix
    tools/common.sh
    tools/setup.sh
    tools/hardware.sh
    tools/link-config.sh
    tools/secrets.sh
    tools/export.sh
)

for file in "${required[@]}"; do
    [[ -f "$ROOT/$file" ]] ||
        die "Required file missing: $file"

    git ls-files --error-unmatch "$file" >/dev/null 2>&1 ||
        die "Required file is not tracked or staged: $file"
done

printf '\nSource:      %s\n' "$ROOT"
printf 'Destination: %s\n\n' "$destination"

gum confirm "Create the public export?" || exit 0

python3 - "$ROOT" "$destination" <<'PY'
import os
import re
import shutil
import subprocess
import sys
import socket
import getpass
from pathlib import Path

root = Path(sys.argv[1]).resolve()
dest = Path(sys.argv[2])

allowed_files = {
    "flake.nix",
    "flake.lock",
    "nix-ver.sh",
    "lib/mk-hosts.nix",
    "hosts/default.nix",
}

allowed_tools = {
    "common.sh",
    "hardware.sh",
    "setup.sh",
    "link-config.sh",
    "modules.sh",
    "modules.json",
    "secrets.sh",
    "export.sh",
    "auth.sh",
    "doctor.sh",
}

allowed_suffixes = {
    ".nix", ".sh", ".py", ".json", ".jsonc",
    ".conf", ".css", ".rasi", ".xml", ".md",
    ".toml", ".ini",
}

blocked_parts = {
    ".git",
    ".ssh",
    ".gnupg",
    ".sops",
    "__pycache__",
    "secrets",
    "private",
    "keys",
    "credentials",
    "result",
}

# Generic secrets infrastructure is safe to consider
# for export. Actual secret files are not.
allowed_secret_modules = {
    "mods/secrets.nix",
    "tools/secrets.sh",
}

def allowed(path):
    parts = path.parts
    name = path.name.lower()

    if not parts:
        return False

    if any(part.lower() in blocked_parts for part in parts):
        return False

    if name.startswith("."):
        return False

    if path.as_posix() in allowed_secret_modules:
        return True

    if re.search(
        r"(^|[._-])(secret|password|credential|token|private|key)"
        r"([._-]|$)",
        name,
    ):
        return False

    if name in {"id_rsa", "id_ed25519", "keys.txt"}:
        return False

    if path.as_posix() in allowed_files:
        return True

    if parts[0] == "tools":
        return len(parts) == 2 and path.name in allowed_tools

    if parts[0] in {"mods", "profiles", "templates"}:
        return (
            path.suffix.lower() in allowed_suffixes
            or name == "config"
        )

    return False

tracked = subprocess.check_output(
    ["git", "-C", str(root), "ls-files", "-z"]
).split(b"\0")

paths = []

for raw in tracked:
    if not raw:
        continue

    path = Path(os.fsdecode(raw))

    if allowed(path):
        paths.append(path)

username = getpass.getuser()
hostname = socket.gethostname()
home = str(Path.home())

patterns = {
    "Personal home directory": (
        re.escape(home) + r"(?:/|$)"
    ),

    "Hardcoded personal account": (
        r"(?:users\." + re.escape(username) + r"\b|"
        r'(?:owner|user\.name)\s*=\s*"'
        + re.escape(username) + r'")'
    ),

    "Personal hostname": (
        r"\b" + re.escape(hostname) + r"\b"
    ),

    "Private age identity": (
        r"AGE-SECRET-KEY-[A-Z0-9]+"
    ),

    "Age public recipient": (
        r"\bage1[0-9a-z]{30,}\b"
    ),

    "Private key material": (
        r"-----BEGIN [A-Z ]*PRIVATE KEY-----"
    ),

    "Encrypted SOPS payload": (
        r"ENC\[AES256_GCM,"
    ),

    "Email address": (
        r"\b[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}\b"
    ),

    "Private network address": (
        r"\b(?:10\.\d{1,3}|192\.168|"
        r"172\.(?:1[6-9]|2\d|3[01]))"
        r"\.\d{1,3}\.\d{1,3}\b"
    ),

    "Possible embedded credential": (
        r'(?im)\b(?:password|api[_-]?key|token|'
        r'private[_-]?key)\s*=\s*"[^"]+"'
    ),
}

hard_block = {
    "Private age identity",
    "Private key material",
    "Encrypted SOPS payload",
    "Age public recipient",
}

findings = []
exported = []

for path in sorted(set(paths)):
    source = root / path

    if not source.exists():
        continue

    current = root

    for part in path.parts:
        current = current / part

        if current.is_symlink():
            raise SystemExit(f"Refusing symlink: {path}")

    if not source.is_file():
        raise SystemExit(f"Not a regular file: {path}")

    try:
        text = source.read_text(encoding="utf-8")
    except UnicodeDecodeError:
        raise SystemExit(f"Unexpected binary source: {path}")

    for label, pattern in patterns.items():
        for match in re.finditer(pattern, text):
            line = text.count("\n", 0, match.start()) + 1

            # Never print matched secret material.
            if label in hard_block:
                raise SystemExit(
                    f"EXPORT BLOCKED: {path}:{line}: {label}"
                )

            findings.append((str(path), line, label))

    exported.append(path)

required_export = {
    "flake.nix",
    "flake.lock",
    "nix-ver.sh",
    "lib/mk-hosts.nix",
    "mods/default.nix",
    "mods/core.nix",
    "mods/user.nix",
    "mods/secrets.nix",
    "tools/common.sh",
    "tools/setup.sh",
    "tools/hardware.sh",
    "tools/link-config.sh",
    "tools/secrets.sh",
    "tools/export.sh",
}

missing_export = required_export - {
    path.as_posix() for path in exported
}

if missing_export:
    raise SystemExit(
        "Missing required export files:\n"
        + "\n".join(sorted(missing_export))
    )

dest.mkdir(parents=True, exist_ok=False)

for path in exported:
    target = dest / path
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(root / path, target)

(dest / "hosts").mkdir(exist_ok=True)

if not (dest / "hosts/default.nix").exists():
    (dest / "hosts/.gitkeep").touch()

(dest / "secrets").mkdir(exist_ok=True)
(dest / "secrets/.gitkeep").touch()

report = dest / "EXPORT-AUDIT.txt"

with report.open("w", encoding="utf-8") as handle:
    handle.write("PUBLIC EXPORT PRIVACY REVIEW\n")
    handle.write("============================\n\n")
    handle.write(f"Exported source files: {len(exported)}\n\n")

    if findings:
        handle.write("Potential personal references:\n\n")

        for path, line, label in findings:
            handle.write(f"{path}:{line}: {label}\n")
    else:
        handle.write("No configured patterns matched.\n")

    handle.write(
        "\nThis is a heuristic scan, not a guarantee that "
        "all personal information has been removed.\n"
    )

print(f"Exported {len(exported)} source files.")
print(f"Privacy audit: {len(findings)} potential references.")
print(f"Audit report: {report}")
PY

cat > "$destination/.gitignore" <<'GITIGNORE'
# Nix build outputs
/result
/result-*

# Local environment
.direnv/
.env
.env.*

# Private material
*.pem
*.key
*.agekey
keys.txt
id_rsa
id_ed25519
.ssh/
.gnupg/
private/
credentials/

# Python
__pycache__/
*.pyc

# Local backups
*.bak
*.bak-*
*.swp

# Export review
/EXPORT-AUDIT.txt
GITIGNORE

cat > "$destination/README.md" <<'README'
# Modular NixOS configuration

A flake-based NixOS configuration with independently selectable
desktop, hardware and application modules.

## Features

- Automatic host discovery
- KDE Plasma and MangoWM
- Waybar, Rofi and Mako
- Dynamic wallpaper-based theming
- Declarative shell and browser configuration
- Engineering, CAD and development applications
- Music production and networking tools
- AI acceleration and local LLM inference
- QEMU, libvirt and rootless Podman
- Optional fingerprint and Howdy authentication
- Optional SOPS and age encrypted secrets

## Getting started

Begin with a working NixOS installation.

Clone this repository into ~/nix, then run:

    cd ~/nix
    ./nix-ver.sh new-host

If Git is not installed, obtain it using:

    nix --extra-experimental-features 'nix-command flakes' \
        shell nixpkgs#git

The setup wizard guides you through:

1. Existing system and hardware detection.
2. Hostname and username configuration.
3. Locale, keyboard and timezone preferences.
4. Desktop and application module selection.
5. Optional biometric authentication.
6. Host configuration generation.
7. Evaluation, build and optional activation.
8. Optional /etc/nixos symlink creation.

The wizard preserves the existing basic NixOS installation
configuration. It does not partition disks or install NixOS
onto a blank drive.

Review the generated host configuration before activation.
Additional NixOS imports may require manual migration.

## Management interface

    ./nix-ver.sh

Available commands include:

    ./nix-ver.sh help
    ./nix-ver.sh hosts
    ./nix-ver.sh build
    ./nix-ver.sh rebuild
    ./nix-ver.sh update
    ./nix-ver.sh rollback
    ./nix-ver.sh doctor
    ./nix-ver.sh new-host
    ./nix-ver.sh secrets
    ./nix-ver.sh link

## Secrets

No personal encrypted secrets or age identities are distributed
with this repository.

Use the secrets management interface to generate independent
age identities and initialise SOPS.

Never commit private keys or decrypted credentials.

## Hardware

GPU-specific settings, camera compatibility and fingerprint
support vary by machine. Verify hardware compatibility before
enabling the corresponding modules.

## Status

This configuration is under active development.
Review experimental modules before enabling them.
README

cd "$destination"

git init --initial-branch=main

printf '\n=== Privacy audit ===\n\n'
cat EXPORT-AUDIT.txt

printf '\n'
warn "Review all exported files before committing or publishing."
warn "The automatic scan cannot detect every personal reference."

if gum confirm "Validate the exported flake locally?"; then
    hosts="$(
        "${NIX[@]}" eval \
            "path:$destination#nixosConfigurations" \
            --apply builtins.attrNames \
            --json
    )"

    if [[ "$(jq 'length' <<< "$hosts")" != 0 ]]; then
        die "Export unexpectedly contains registered hosts."
    fi

    success "Public flake evaluates with zero registered hosts."
fi

echo
echo "Review the exported files and EXPORT-AUDIT.txt."
echo "No files have been staged or committed automatically."
echo "Commit only after completing the privacy review."

printf '\n'
success "Public export created at $destination"

echo
echo "No remote has been configured."
echo "Nothing has been uploaded."
echo "Complete the privacy review before publishing."
