# Asset Specification

This file defines what a scare is, how to register one, and the rules for media files. The author supplies all real media. The repo ships generated placeholders only.

## Scare definition

Pass one table per scare to `DingScare:Register(def)`.

```lua
DingScare:Register({
	id = "mypack.ghost",        -- required. Unique string.
	type = "image",             -- required. "image" or "flipbook".
	sound = "Interface\\AddOns\\MyPack\\media\\ghost.ogg", -- required. Path or FileDataID.
	texture = "Interface\\AddOns\\MyPack\\media\\ghost.png", -- required. Path or FileDataID.
	duration = 1.5,             -- optional. Seconds. Defaults to 1.5. For flipbooks this is the animation length, shown as milliseconds per frame in the editor.

	-- Optional geometry. Screen fractions. Edited in the options panel.
	x = 0.5,                    -- center X, 0 = left edge, 1 = right edge
	y = 0.5,                    -- center Y, 0 = top edge, 1 = bottom edge
	width = 0.4,                -- fraction of the screen width
	height = 0.4,               -- fraction of the screen height

	finaleOnly = false,         -- optional. If true, the scare never enters the random pool.

	-- Required when type is "flipbook":
	rows = 4,
	columns = 8,
	frames = 32,                -- may be less than rows * columns
	frameWidth = 256,           -- pixels per frame in the sheet
	frameHeight = 256,
})
```

There are no tiers. Scares are not tied to levels. The options panel stores per-asset geometry and duration overrides in SavedVariables; those override the values in the definition.

### Validation rules

`Logic.ValidateAsset(def)` enforces these. `Register` prints one chat warning and skips the scare when a rule fails.

1. `def` is a table.
2. `id` is a non-empty string.
3. `type` is `"image"` or `"flipbook"`.
4. `sound` is a non-empty string or a positive integer FileDataID.
5. `texture` is the same. Every scare has an image or a flipbook.
6. `duration`, if present, is a number greater than 0 and at most `Config.MAX_DURATION`.
7. `x` and `y`, if present, are numbers from 0 to 1.
8. `width` and `height`, if present, are numbers greater than 0 and at most 1.
9. For `"flipbook"`, `rows`, `columns`, `frames`, `frameWidth`, and `frameHeight` are positive integers. `frames` is at most `rows * columns`.
10. A string `texture` or `sound` path must end in an allowed extension. Textures: `.tga`, `.blp`, `.png`, `.jpg`, `.jpeg`. Sounds: `.ogg`, `.mp3`. Matching is case-insensitive. Extensionless texture paths are allowed for TGA and BLP, as the client permits.

`Register` also rejects a duplicate `id`. That check lives in Core because it needs the registry.

### Finale

`DingScare:SetFinale(id)` names the scare that plays when `level == GetMaxLevelForPlayerExpansion()`. The scare must already be registered. A finale scare usually sets `finaleOnly = true` so it never plays at a normal level.

## Defaults

`DingScare/DefaultPack.lua` holds the built-ins and `DingScare_UserMedia/Assets.lua` holds the user pack; both use the same `-- BEGIN/-- END` block format, so Studio lists and removes both kinds. Other users can ship a separate pack addon with its own Assets.lua and media. Built-in removal edits DefaultPack.lua and keeps the bundled `media/placeholder/` files; custom removal also deletes the sheet under `DingScare_UserMedia/media/flipbooks/` when unused. `Config.DEFAULT_LAYOUT` is the geometry used when a scare sets none: centered, 40 percent of each screen axis. `Config.MIN_SIZE` is the smallest editable width or height, 5 percent of the screen. `Config.MAX_SIZE` is the largest, 200 percent, so a portrait frame can fill the width and crop at the top and bottom. Removal is external: `python tools/remove_scare.py <id> --yes` (or DingScare Studio) strips the pack block and deletes only its sheet under `DingScare_UserMedia/media/flipbooks/`, then deploy and `/reload`. The addon has no remove or restore UI. Deleting the media file alone leaves the registration in place and the client draws a green placeholder.

The options panel clamps every value into those bounds before it saves.

## Media rules

### Images

- Formats: BLP, TGA, PNG, JPEG.
- Dimensions: powers of two on both axes, for example 256x256 or 512x256.
- PNG paths must include `.png`.
- Use alpha for non-rectangular shapes. TGA 32-bit and PNG with alpha both work.

### Flipbook sheets

- One image holds every frame in a grid, read left to right, top to bottom.
- Frame size: 256x256 recommended.
- Sheet size: 2048x2048 maximum until the in-game test confirms a larger limit.
- Duration: under 3 seconds.
- Build a sheet with `tools/make_flipbook.py` (folder of PNGs) or the GUI (`tools/flipbook-gui.cmd`, drop a GIF). Both print the `rows`, `columns`, `frames`, `frameWidth`, and `frameHeight` values.

### Audio

- Formats: OGG (preferred) or MP3.
- Channel: always `Master`. The addon never changes volume.
- Loudness is set in the file. The panel has no volume control because the client API has none for addon files.
- Master each file below clipping. Placeholders sit around -20 dBFS.

## User media folder

`DingScare_UserMedia` is a template addon that users copy and own. `tools/gen_user_assets.py` scans its `media/` folder and writes `Assets.lua`.

```
DingScare_UserMedia/media/
  ghost.png          -- texture (optional)
  ghost.ogg          -- sound (required)
  ghost.json         -- overrides (optional)
```

- Files pair by base name. `ghost.png` and `ghost.ogg` make one scare with ID `user.ghost`.
- A `.json` file may set `x`, `y`, `width`, `height`, `duration`, `rows`, `columns`, `frames`, `frameWidth`, and `frameHeight`.
- A `.json` file with `rows` and `columns` makes the scare a `"flipbook"`.
