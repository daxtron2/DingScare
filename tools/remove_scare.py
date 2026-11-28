#!/usr/bin/env python3
"""Delete a scare block from DefaultPack.lua or the UserMedia Assets.lua pack.

The addon has no removal UI; DingScare Studio is the primary remover. This
script is the CLI path for either pack. It deletes only textures under
media/flipbooks/ or media/images/ that no remaining block uses; media outside
those pack folders is always kept. Removing a finale also drops its SetFinale
line.

Usage:
    python tools/remove_scare.py custom.example
    python tools/remove_scare.py custom.foo --yes
"""

import argparse
import re
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_PACKS = [
    REPO_ROOT / "DingScare" / "DefaultPack.lua",
    REPO_ROOT / "DingScare_UserMedia" / "Assets.lua",
]
TEXTURE_RE = re.compile(r'texture\s*=\s*"([^"]+)"')


def find_blocks(lines, asset_id):
    blocks = []
    index = 0
    while index < len(lines):
        line = lines[index].rstrip()
        tokens = line.split()
        if line.startswith("-- BEGIN DingScare") and len(tokens) >= 4 and tokens[-1] == asset_id:
            end = None
            for stop in range(index + 1, len(lines)):
                candidate = lines[stop].rstrip()
                candidate_tokens = candidate.split()
                if candidate.startswith("-- END DingScare") and len(candidate_tokens) >= 4 and candidate_tokens[-1] == asset_id:
                    end = stop
                    break
            if end is None:
                raise SystemExit(f"error: BEGIN block for {asset_id} has no matching END line")
            blocks.append((index, end))
            index = end + 1
        else:
            index += 1
    return blocks


def media_target(pack_path, texture):
    normalized = re.sub(r"/+", "/", texture.replace("\\\\", "\\").replace("\\", "/"))
    if "/media/flipbooks/" in normalized:
        folder = "flipbooks"
    elif "/media/images/" in normalized:
        folder = "images"
    else:
        return None
    if "/AddOns/" not in normalized:
        return None
    addon = normalized.split("/AddOns/", 1)[1].split("/", 1)[0]
    name = normalized.rsplit("/", 1)[-1]
    repo_root = pack_path.parent.parent
    target = (repo_root / addon / "media" / folder / name).resolve()
    allowed = (repo_root / addon / "media" / folder).resolve()
    if target.parent != allowed:
        return None
    return target


def main():
    parser = argparse.ArgumentParser(description="Delete a scare block and its unused custom sheet or image.")
    parser.add_argument("id", help="asset id, for example custom.example")
    parser.add_argument("--pack", action="append", default=None, help="limit to one pack file (repeatable)")
    parser.add_argument("--yes", action="store_true", help="write the packs and delete the sheet")
    args = parser.parse_args()

    packs = [Path(path).resolve() for path in args.pack] if args.pack else DEFAULT_PACKS
    plans = []
    textures = []
    blocks = 0

    for pack in packs:
        if not pack.is_file():
            continue
        lines = pack.read_text(encoding="utf-8").splitlines()
        ranges = find_blocks(lines, args.id)
        if not ranges:
            continue
        removed = set()
        for start, end in ranges:
            blocks += 1
            for index in range(start, end + 1):
                removed.add(index)
                match = TEXTURE_RE.search(lines[index])
                if match:
                    textures.append(match.group(1))
        kept_lines = [line for index, line in enumerate(lines) if index not in removed]
        finale_cleared = False
        if pack.name == "DefaultPack.lua":
            final_marker = f'"{args.id}"'
            before = len(kept_lines)
            kept_lines = [
                line for line in kept_lines
                if not (line.strip().startswith("DingScare:SetFinale(") and final_marker in line)
            ]
            finale_cleared = len(kept_lines) != before
        plans.append((pack, kept_lines, finale_cleared))

    if blocks == 0:
        print(f"error: no block for {args.id} in " + ", ".join(str(pack) for pack in packs))
        return 1

    remaining_parts = []
    for pack in packs:
        if not pack.is_file():
            continue
        plan = next((plan for plan in plans if plan[0] == pack), None)
        if plan:
            remaining_parts.append("\n".join(plan[1]))
        else:
            remaining_parts.append(pack.read_text(encoding="utf-8"))
    remaining_text = "\n".join(remaining_parts)

    deletes, kept = [], []
    for texture in textures:
        target = media_target(plans[0][0], texture)
        if target is None:
            kept.append((texture, "outside pack media"))
        elif not target.is_file():
            kept.append((texture, "already missing"))
        elif texture in remaining_text:
            kept.append((texture, "used by another block"))
        else:
            deletes.append(target)

    print(f"Asset:  {args.id}")
    print(f"Blocks: {blocks}")
    for pack, _, finale_cleared in plans:
        print(f"Pack:   {pack}")
        if finale_cleared:
            print("Finale: cleared")
    for target in deletes:
        print(f"Delete: {target}")
    for texture, reason in kept:
        print(f"Keep:   {texture} ({reason})")

    if not args.yes:
        print("Dry run. Pass --yes to rewrite the packs and delete the listed files.")
        return 0

    for pack, lines, _ in plans:
        pack.write_text("\n".join(lines).rstrip() + "\n", encoding="utf-8", newline="\n")
    for target in deletes:
        target.unlink()
    print("Done. Deploy with: pwsh -File tools/deploy.ps1 -Purge, then /reload.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
