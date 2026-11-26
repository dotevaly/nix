#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

require_nonroot

missing=()

for tool in gum jq age-keygen sops; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        case "$tool" in
            age-keygen) missing+=("nixpkgs#age") ;;
            *) missing+=("nixpkgs#$tool") ;;
        esac
    fi
done

if ((${#missing[@]})); then
    exec "${NIX[@]}" shell \
        --inputs-from "$ROOT" \
        "${missing[@]}" \
        -c bash "$ROOT/tools/secrets.sh"
fi

PERSONAL_KEY="${XDG_CONFIG_HOME:-$HOME/.config}/sops/age/keys.txt"
MACHINE_KEY="/var/lib/sops-nix/key.txt"
SOPS_CONFIG="$ROOT/.sops.yaml"
SSH_FILE="$ROOT/secrets/ssh.yaml"

export SOPS_AGE_KEY_FILE="$PERSONAL_KEY"

status() {
    printf '\n=== Secrets status ===\n\n'

    for file in "$PERSONAL_KEY" "$SOPS_CONFIG" "$SSH_FILE"; do
        if [[ -f "$file" ]]; then
            success "$file exists"
        else
            warn "$file missing"
        fi
    done

    if sudo test -f "$MACHINE_KEY"; then
        success "Machine age key exists"
    else
        warn "Machine age key missing"
    fi
}

personal_key() {
    if [[ -e "$PERSONAL_KEY" || -L "$PERSONAL_KEY" ]]; then
        warn "Personal key already exists. Not replacing it."
        return 0
    fi

    mkdir -p "$(dirname "$PERSONAL_KEY")"
    chmod 700 "$(dirname "$PERSONAL_KEY")"

    (
        umask 077
        age-keygen -o "$PERSONAL_KEY"
    )

    chmod 600 "$PERSONAL_KEY"

    success "Personal age key generated"
    echo "Public recipient:"
    age-keygen -y "$PERSONAL_KEY"
}

machine_key() {
    if sudo test -e "$MACHINE_KEY" ||
       sudo test -L "$MACHINE_KEY"; then
        warn "Machine key already exists. Not replacing it."
        return 0
    fi

    sudo install -d -m 700 /var/lib/sops-nix

    sudo sh -c '
        umask 077
        age-keygen -o "$1"
    ' sh "$MACHINE_KEY"

    sudo chmod 600 "$MACHINE_KEY"

    success "Machine age key generated"
    echo "Public recipient:"
    sudo age-keygen -y "$MACHINE_KEY"
}

recipients() {
    printf '\n=== Public age recipients ===\n\n'

    if [[ -f "$PERSONAL_KEY" ]]; then
        printf 'Personal: '
        age-keygen -y "$PERSONAL_KEY"
    fi

    if sudo test -f "$MACHINE_KEY"; then
        printf 'Machine:  '
        sudo age-keygen -y "$MACHINE_KEY"
    fi

    echo
    echo "Public recipients may be shared with trusted administrators."
    echo "Never share the private age key files."
}

initialise() {
    if [[ -e "$SOPS_CONFIG" || -L "$SOPS_CONFIG" ]]; then
        warn "Existing .sops.yaml found. Not replacing it."
        return 0
    fi

    if [[ -e "$SSH_FILE" ]]; then
        warn "Existing SSH secrets found. Refusing to initialise over them."
        return 1
    fi

    gum confirm \
        "Create independent SOPS configuration for this machine?" ||
        return 0

    personal_key
    machine_key

    local personal machine

    personal="$(age-keygen -y "$PERSONAL_KEY")"
    machine="$(sudo age-keygen -y "$MACHINE_KEY")"

    mkdir -p "$ROOT/secrets"

    (
        set -o noclobber

        cat > "$SOPS_CONFIG" <<YAML
keys:
  - &personal $personal
  - &machine $machine

creation_rules:
  - path_regex: secrets/.*\\.yaml$
    key_groups:
      - age:
          - *personal
          - *machine
YAML
    )

    success "Independent SOPS configuration created"

    echo "Use Edit encrypted SSH configuration to add your first secret."
    echo "No existing encrypted secrets have been imported."
}

edit_ssh() {
    [[ -f "$PERSONAL_KEY" ]] ||
        { warn "Generate a personal age key first."; return 1; }

    [[ -f "$SOPS_CONFIG" ]] ||
        { warn "Initialise SOPS configuration first."; return 1; }

    mkdir -p "$ROOT/secrets"

    if [[ ! -e "$SSH_FILE" ]]; then
        gum confirm "Create a new encrypted SSH configuration?" ||
            return 0

        # Pipe the initial content directly into SOPS.
        # No plaintext file is created inside the repository.
        (
            set -o noclobber
            umask 077

            printf 'ssh_config: |\n  # SSH configuration\n' |
                sops --encrypt \
                    --filename-override "$SSH_FILE" \
                    --input-type yaml \
                    --output-type yaml \
                    /dev/stdin > "$SSH_FILE"
        ) || {
            warn "Encryption failed. Check the resulting file."
            return 1
        }
    fi

    EDITOR="${EDITOR:-nvim}" sops "$SSH_FILE"
}

update_recipients() {
    [[ -f "$PERSONAL_KEY" ]] ||
        { warn "Personal age key missing."; return 1; }

    [[ -f "$SOPS_CONFIG" ]] ||
        { warn ".sops.yaml missing."; return 1; }

    [[ -s "$SSH_FILE" ]] ||
        { warn "Encrypted SSH configuration missing."; return 1; }

    printf '\nReview the recipients in .sops.yaml first.\n'

    gum confirm "Update SSH secret recipients using .sops.yaml?" ||
        return 0

    sops updatekeys --yes "$SSH_FILE"

    success "Recipients updated"
}

recovery() {
    cat <<HELP

=== Age key recovery ===

Personal private key:
  $PERSONAL_KEY

Machine private key:
  $MACHINE_KEY

Keep encrypted offline backups of these keys.

Never:
  - Commit private keys to Git.
  - Store decrypted secrets in the Nix store.
  - Send private keys to other fleet members.
  - Delete the last working decryption identity.

To register another personal machine:
  1. Generate a new machine key on that machine.
  2. Transfer only its public age recipient.
  3. Add the recipient to .sops.yaml on a trusted machine.
  4. Update the encrypted secret recipients.
  5. Synchronise the encrypted repository.

Removing a recipient does not revoke access to old Git revisions.
Rotate underlying credentials if a private key was compromised.

HELP
}

while true; do
    choice="$(gum choose \
        --header "NIX-VER | Encrypted secrets" \
        "Secrets status" \
        "Generate personal age key" \
        "Generate machine age key" \
        "Show public recipients" \
        "Initialise independent secrets" \
        "Edit encrypted SSH configuration" \
        "Update encrypted recipients" \
        "Recovery and fleet instructions" \
        "Back")" || exit 0

    case "$choice" in
        "Secrets status") status ;;
        "Generate personal age key") personal_key ;;
        "Generate machine age key") machine_key ;;
        "Show public recipients") recipients ;;
        "Initialise independent secrets") initialise ;;
        "Edit encrypted SSH configuration") edit_ssh ;;
        "Update encrypted recipients") update_recipients ;;
        "Recovery and fleet instructions") recovery ;;
        "Back") exit 0 ;;
    esac

    pause
done
