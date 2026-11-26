#!/usr/bin/env python3

from pathlib import Path
import re

root = Path(__file__).resolve().parent.parent

files = list((root / "mods").rglob("*.nix"))
files += list((root / "hosts").glob("*/default.nix"))

for path in files:
    original = path.read_text()
    text = original

    # Only replace known NixOS and Home Manager account declarations.
    text = re.sub(
        r'\busers\.users\.eva\b',
        'users.users.${config.my.user.name}',
        text,
    )

    text = re.sub(
        r'\bhome-manager\.users\.eva\b',
        'home-manager.users.${config.my.user.name}',
        text,
    )

    text = re.sub(
        r'\bowner\s*=\s*"eva"\s*;',
        'owner = config.my.user.name;',
        text,
    )

    if text != original:
        # Avoid introducing an undefined config reference.
        header = text[:text.find("}:")]

        if not re.search(r'\bconfig\b', header):
            raise SystemExit(
                f"{path.relative_to(root)} needs manual review: "
                "config is not an existing module argument"
            )

        path.write_text(text)
        print(f"Updated: {path.relative_to(root)}")
