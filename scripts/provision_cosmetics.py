"""Prepare an offline, server-only config after verifying the existing account IDs."""
import argparse
from getpass import getpass, GetPassWarning
from hashlib import sha256
import json
import os
from pathlib import Path
import sys
from uuid import UUID
import warnings

ITEM_LIMITS = {"cosmic_obsidian": 2, "crimson_dodecahedron": 1,
               "cyber_black_icosahedron": 1, "obsidian_spectrum": 2}


def digest(code):
    if not (1 <= len(code) <= 128 and code.isascii() and code.isprintable() and code == code.strip()):
        raise ValueError("Expected a printable ASCII code of 1 to 128 characters without outer spaces.")
    return sha256(code.upper().encode("ascii")).hexdigest()


def build_config(accounts, codes):
    if set(accounts) != {"santiago", "alejandro"} or set(codes) != set(ITEM_LIMITS):
        raise ValueError("Both verified accounts and all four codes are required.")
    try:
        ids = {role: str(UUID(uid)) for role, uid in accounts.items()}
    except ValueError:
        raise ValueError("Expected a valid Nakama player UUID.") from None
    if len(set(ids.values())) != 2 or str(UUID(int=0)) in ids.values():
        raise ValueError("Provide two distinct existing Nakama player IDs.")
    rules = {}
    for item, limit in ITEM_LIMITS.items():
        key = digest(codes[item])
        if key in rules:
            raise ValueError("Codes must be unique when ignoring case.")
        rules[key] = dict(id=item, items=[item], enabled=True, account_limit=1, global_limit=limit)
    return {"accounts": ids, "rules": rules}


def write_private(path, config):
    directory = path.expanduser().parent.resolve(strict=True)
    if any((parent / ".git").exists() for parent in (directory, *directory.parents)):
        raise ValueError("Choose a private directory outside all Git worktrees.")
    fd = os.open(directory / path.name, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
    with os.fdopen(fd, "w") as out:
        json.dump(config, out, indent=2)
        out.write("\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", type=Path, help="New private file outside the game and repository")
    args = parser.parse_args()
    if not sys.stdin.isatty():
        parser.error("A private interactive terminal is required.")
    warnings.simplefilter("error", GetPassWarning)
    try:
        accounts = {role: getpass(f"Verified existing Nakama UUID for {role.title()} > ")
                    for role in ("santiago", "alejandro")}
        codes = {}
        for item in ITEM_LIMITS:
            code = getpass(f"Approved private code for {item} > ")
            if digest(code) != digest(getpass("Confirm code > ")):
                raise ValueError("Code confirmation failed.")
            codes[item] = code
        write_private(args.target, build_config(accounts, codes))
    except (ValueError, OSError, EOFError, GetPassWarning) as exc:
        parser.error(f"Configuration was not prepared. {exc}")
    print("Private configuration prepared. No service was contacted or changed.")


if __name__ == "__main__":
    main()
