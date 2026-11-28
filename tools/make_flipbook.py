#!/usr/bin/env python3
"""Tile a folder of PNG frames into a DingScare flipbook sheet and write its registration.

The addon cannot list a folder at runtime, so this runs before /reload:

    python tools/make_flipbook.py \
        --frames /tmp/ghost \
        --out DingScare_UserMedia/media/flipbooks/ghost.png \
        --id dev.ghost \
        --texture "Interface\\AddOns\\DingScare_UserMedia\\media\\flipbooks\\ghost.png" \
        --sound "Interface\\AddOns\\DingScare\\media\\placeholder\\scare3.ogg" \
        --lua-out DingScare_UserMedia/Assets.lua

Frames are read in natural filename order (frame2 before frame10). The grid is
the smallest power-of-two rows x columns that holds every frame within the
2048x2048 sheet limit. The sheet and the Register block are both written.
"""

import argparse
import os
import re
import sys

try:
    from PIL import Image
except ImportError:
    sys.exit("Pillow is required: python -m pip install pillow")

MAX_SHEET = 2048
POWERS = (1, 2, 4, 8, 16, 32, 64)


def natural_key(name):
    return [
        (0, int(part)) if part.isdigit() else (1, part.lower())
        for part in re.split(r"(\d+)", name)
    ]


def load_frames(folder, skip_path=None):
    skip_name = os.path.basename(skip_path).lower() if skip_path else None
    names = sorted(
        (
            n
            for n in os.listdir(folder)
            if n.lower().endswith(".png") and n.lower() != skip_name
        ),
        key=natural_key,
    )
    if not names:
        sys.exit("No PNG frames found in %s" % folder)
    frames = []
    for name in names:
        frames.append(Image.open(os.path.join(folder, name)).convert("RGBA"))
    return frames


def choose_grid(count, frame_width, frame_height):
    candidates = []
    for columns in POWERS:
        if columns * frame_width > MAX_SHEET:
            break
        rows = 1
        while rows * columns < count:
            rows *= 2
        if rows * frame_height > MAX_SHEET:
            continue
        candidates.append((columns, rows))
    if not candidates:
        sys.exit(
            "Frame size %dx%d does not fit a %dpx sheet for %d frames"
            % (frame_width, frame_height, MAX_SHEET, count)
        )
    candidates.sort(key=lambda grid: (grid[0] * grid[1] - count, -grid[0]))
    return candidates[0]


def build_sheet(frames, columns, rows, frame_width, frame_height):
    sheet = Image.new("RGBA", (columns * frame_width, rows * frame_height), (0, 0, 0, 0))
    for index, frame in enumerate(frames):
        column = index % columns
        row = index // columns
        sheet.paste(frame, (column * frame_width, row * frame_height))
    return sheet


def lua_string(value):
    # Accept both true paths and the Lua-escaped form shown in the docs.
    normalized = value.replace("\\\\", "\\")
    return '"%s"' % normalized.replace("\\", "\\\\")


def lua_block(block_id, fields):
    lines = ["-- BEGIN DingScare flipbook %s" % block_id, "DingScare:Register({"]
    for key, value in fields:
        if isinstance(value, str):
            lines.append("\t%s = %s," % (key, lua_string(value)))
        else:
            lines.append("\t%s = %s," % (key, value))
    lines.append("})")
    lines.append("-- END DingScare flipbook %s" % block_id)
    return "\n".join(lines) + "\n"


def write_lua(path, block_id, block):
    begin = "-- BEGIN DingScare flipbook %s" % block_id
    end = "-- END DingScare flipbook %s" % block_id
    existing = ""
    if os.path.exists(path):
        with open(path, "r", encoding="utf-8") as handle:
            existing = handle.read()
    pattern = re.compile(re.escape(begin) + r".*?" + re.escape(end) + r"\n?", re.DOTALL)
    if pattern.search(existing):
        updated = pattern.sub(lambda _match: block, existing)
    else:
        separator = "" if not existing or existing.endswith("\n") else "\n"
        updated = existing + separator + block
    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(updated)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--frames", required=True, help="folder of PNG frames, ordered by filename")
    parser.add_argument("--out", required=True, help="sheet PNG to write")
    parser.add_argument("--id", required=True, help="asset id, for example dev.ghost")
    parser.add_argument("--texture", required=True, help="in-game texture path for the sheet")
    parser.add_argument("--sound", required=True, help="in-game sound path")
    parser.add_argument("--duration", type=float, help="seconds; defaults to frames / fps")
    parser.add_argument("--fps", type=float, default=12.0, help="playback rate used for the default duration")
    parser.add_argument("--style", choices=("corner", "center", "fullscreen"))
    parser.add_argument("--lua-out", help="Lua file that receives the Register block")
    args = parser.parse_args()

    frames = load_frames(args.frames, args.out)
    frame_width, frame_height = frames[0].size
    for index, frame in enumerate(frames, 1):
        if frame.size != (frame_width, frame_height):
            sys.exit("Frame %d is %dx%d, expected %dx%d" % (index, frame.size[0], frame.size[1], frame_width, frame_height))
    for dimension in (frame_width, frame_height):
        if dimension <= 0 or dimension & (dimension - 1) != 0:
            sys.exit("Frame %dx%d is not a power of two" % (frame_width, frame_height))

    columns, rows = choose_grid(len(frames), frame_width, frame_height)
    sheet = build_sheet(frames, columns, rows, frame_width, frame_height)

    out_dir = os.path.dirname(os.path.abspath(args.out))
    if out_dir:
        os.makedirs(out_dir, exist_ok=True)
    sheet.save(args.out)
    duration = args.duration if args.duration else len(frames) / args.fps

    fields = [
        ("id", args.id),
        ("type", "flipbook"),
        ("texture", args.texture),
        ("sound", args.sound),
        ("duration", round(duration, 3)),
        ("rows", rows),
        ("columns", columns),
        ("frames", len(frames)),
        ("frameWidth", frame_width),
        ("frameHeight", frame_height),
    ]
    if args.style:
        fields.append(("style", args.style))
    block = lua_block(args.id, fields)

    print("Sheet:    %s (%dx%d, %d frames, %dx%d grid)" % (args.out, sheet.size[0], sheet.size[1], len(frames), columns, rows))
    print("Duration: %.3f s" % duration)
    if args.lua_out:
        write_lua(args.lua_out, args.id, block)
        print("Lua:      %s" % args.lua_out)
    else:
        print()
        print(block, end="")


if __name__ == "__main__":
    if "--gui" in sys.argv[1:]:
        from flipbook_gui import run as run_gui

        run_gui()
    else:
        main()
