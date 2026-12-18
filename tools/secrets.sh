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

authorize_host() {
    local host pubkey
    host=$(gum input --header "Host name to authorize in .sops.yaml" --value "$(hostname -s | tr '[:upper:]' '[:lower:]')") || return 0

    if sudo test -f "$MACHINE_KEY"; then
        pubkey="$(sudo age-keygen -y "$MACHINE_KEY")"
    else
        pubkey=$(gum input --header "Machine public age key (age1...)") || return 0
    fi

    [[ "$pubkey" == age1* ]] || { warn "Invalid age public key."; return 1; }
    [[ -f "$SOPS_CONFIG" ]] || { warn "Missing $SOPS_CONFIG"; return 1; }

    if grep -q "&$host " "$SOPS_CONFIG"; then
        warn "Host '$host' is already in .sops.yaml"
    else
        # Add key anchor under keys:
        sed -i "/^keys:/a\\  - &$host $pubkey" "$SOPS_CONFIG"
        # Add *host to existing secrets/.*\.yaml$ rule
        sed -i "/- \*personal/a\\          - *$host" "$SOPS_CONFIG"
        cat >> "$SOPS_CONFIG" <<EOF

  - path_regex: hosts/$host/secrets\\.yaml\$
    key_groups:
      - age:
          - *personal
          - *$host
EOF
        success "Added $host ($pubkey) to .sops.yaml"
    fi

    if [[ -f "$PERSONAL_KEY" ]]; then
        for f in "$ROOT"/secrets/*.yaml; do
            [[ -f "$f" ]] && sops updatekeys -y "$f"
        done
        success "Re-encrypted secrets with updated recipients"
    else
        warn "Personal key not present here. Run 'sops updatekeys secrets/*.yaml' on a trusted machine."
    fi
}

integrate_secret() {
    local src_file secret_name target_yaml tmp_yaml
    src_file=$(gum input --header "Path to existing secret file to import (e.g. ~/.ssh/config or ~/.env)" --value "$HOME/.ssh/config") || return 0
    src_file="${src_file/#\~/$HOME}"
    [[ -f "$src_file" ]] || { warn "File not found: $src_file"; return 1; }

    secret_name=$(gum input --header "Secret key name (alphanumeric/underscore)" --value "$(basename "$src_file" | tr '.-' '__')") || return 0
    target_yaml=$(gum input --header "Target SOPS YAML file (relative to repo)" --value "secrets/${secret_name}.yaml") || return 0
    target_yaml="$ROOT/$target_yaml"

    mkdir -p "$(dirname "$target_yaml")"
    tmp_yaml="$(mktemp --suffix=.yaml)"
    trap 'rm -f -- "$tmp_yaml"' RETURN

    {
        printf '%s: |\n' "$secret_name"
        sed 's/^/  /' "$src_file"
    } > "$tmp_yaml"

    sops --encrypt --in-place "$tmp_yaml"
    cp "$tmp_yaml" "$target_yaml"
    success "Encrypted $src_file -> $target_yaml"

    cat <<NIXSNIPPET

Add this to your NixOS / Home Manager configuration:

  sops.secrets.${secret_name} = {
    sopsFile = ../secrets/$(basename "$target_yaml");
    owner = config.my.user.name;
    mode = "0600";
    # Optional: place directly at a target path, or symlink via home-manager:
    # path = "/home/\${config.my.user.name}/.config/...";
  };

  # Or in home-manager.users.\${config.my.user.name}:
  # home.file."<relative-path>".source =
  #   config.lib.file.mkOutOfStoreSymlink "/run/secrets/${secret_name}";

NIXSNIPPET
}

howto() {
    cat <<HOWTO

=== SOPS-Nix How-To Guide ===

1. Key types:
   - Personal key ($PERSONAL_KEY):
     Used by YOU to encrypt/edit/re-key secrets in Git.
   - Machine key ($MACHINE_KEY):
     Used by NixOS at boot to decrypt /run/secrets/*.

2. Adding a new laptop/machine:
   a) On the new machine: run 'tools/secrets.sh' -> "Generate machine age key".
   b) On a trusted machine (with your personal key):
      run 'tools/secrets.sh' -> "Authorize host in .sops.yaml" (or add &<host> <pubkey>
      to .sops.yaml and run: sops updatekeys secrets/*.yaml).
   c) Enable 'my.secrets.enable = true;' in hosts/<host>/default.nix.

3. Integrating secrets into existing configs:
   - Run 'tools/secrets.sh integrate' to encrypt an existing file (e.g. ~/.ssh/config,
     API keys, .env) into secrets/<name>.yaml and get the NixOS snippet.
   - In NixOS, sops decrypts secrets to /run/secrets/<name> at activation time.
   - Use 'sops.secrets.<name>.path = "/path/to/target";' or Home Manager's
     'config.lib.file.mkOutOfStoreSymlink "/run/secrets/<name>"' so apps read
     the decrypted secret without ever putting it in /nix/store.

4. Editing secrets:
   sops secrets/ssh.yaml

HOWTO
}

case "${1:-}" in
    status) status; exit 0 ;;
    howto) howto; exit 0 ;;
    integrate) integrate_secret; exit 0 ;;
    authorize-host) authorize_host; exit 0 ;;
esac

while true; do
    choice="$(gum choose \
        --header "NIX-VER | Encrypted secrets" \
        "Secrets status" \
        "Generate personal age key" \
        "Generate machine age key" \
        "Authorize host in .sops.yaml" \
        "Integrate existing secret file" \
        "Show public recipients" \
        "Initialise independent secrets" \
        "Edit encrypted SSH configuration" \
        "Update encrypted recipients" \
        "How-to guide" \
        "Recovery and fleet instructions" \
        "Back")" || exit 0

    case "$choice" in
        "Secrets status") status ;;
        "Generate personal age key") personal_key ;;
        "Generate machine age key") machine_key ;;
        "Authorize host in .sops.yaml") authorize_host ;;
        "Integrate existing secret file") integrate_secret ;;
        "Show public recipients") recipients ;;
        "Initialise independent secrets") initialise ;;
        "Edit encrypted SSH configuration") edit_ssh ;;
        "Update encrypted recipients") update_recipients ;;
        "How-to guide") howto ;;
        "Recovery and fleet instructions") recovery ;;
        "Back") exit 0 ;;
    esac

    pause
done
