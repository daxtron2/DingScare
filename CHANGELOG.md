# Changelog

## Unreleased

- Both TOCs declare `## Author: Daxtron2`, and the README and licence headers credit the same handle.
- `docs/CURSEFORGE.md` holds the CurseForge project description for the main addon, with the User Media pack install spelled out.
- Studio Library has an Edit dialog for an individual scare's managed sound, duration, and default geometry, without rebuilding its visual media.
- Removed the finale concept from the addon and Studio, including `SetFinale`, the finale command, max-level finale branching, and the `finaleOnly` pool filter.
- Removed all built-in placeholder scares and their media. `DefaultPack.lua` is intentionally empty; scares come from user packs. The two custom scares now use sound files copied into `DingScare_UserMedia/media/sounds/`.
- Project structure and design docs.
- T-01: TOC pinned to interface 16001 and the client checks are listed for the author.
- T-02: SavedVariables defaults, schema version, migration hook, and per-character settings switch.
- T-03: Tier, picker, delay, validation, and profile logic with the offline spec suite passing.
- T-04: Asset registry, `Register`, and `GetAssets`, usable before `ADDON_LOADED`.
- T-05: `PLAYER_LEVEL_UP` trigger, random pick, delay scheduling, and overlap handling.
- T-06: WorldFrame-parented scare frame, texture placement, sound on Master, and cleanup.
- T-07: Slash commands for help, test, sim, and options, plus the settings panel shell.
- T-08: Generated placeholder images, sounds, and a 4x4 numbered flipbook sheet.
- Placeholder scares use the same marked block format as custom scares, so Studio lists and removes both; built-in removal rewrites DefaultPack.lua and keeps bundled placeholder media. Saved per-scare settings for a removed id stay behind and are reused if the same id is added again.
- Hover tooltips describe the addon panel controls and the Studio fields/buttons.
- Custom scares moved out of the base addon into `DingScare_UserMedia/Assets.lua` and `DingScare_UserMedia/media/flipbooks`; the base addon now registers only placeholders, and deploy copies both addons.
- Studio has Image, Audio, and Flipbook tabs: create image scares, import and manage reusable sounds, and build/register flipbook scares. All new media and blocks stay under `DingScare_UserMedia`; the old Build tab is gone.
- Studio has a Developer toggle and Release tab (and `--package`) that write CurseForge-style `DingScare-<version>.zip` and `DingScare_UserMedia-<version>.zip` into `dist/`, with an editable Version field that is written back to `## Version:` in the TOC before packaging (CLI: `--package [version]`).
- Tooling: `tools/dingscare-studio` is a Rust + Qt Bridge desktop app for creating image and flipbook scares, managing reusable sounds, previewing sheets, listing and removing built-in or custom scares, deploying, and running the Lua tests. It needs Qt 6.10+ to build (`DINGSCARE_QT` overrides the path); the build packages Qt beside the exe with `windeployqt` and also produces a single portable `target\DingScareStudio.exe` with the Qt and VC++ runtimes embedded. Video input needs ffmpeg/ffprobe on PATH.
- Tooling: `tools/deploy.ps1` copies the addon into the live Forever AddOns folder, non-destructively by default.
- Tiers 1 and 2 now play centered like the higher tiers.
- T-10: Flipbook assets animate their sheet instead of drawing the whole grid.
- T-12: The options panel is now an asset browser with per-asset enable, Preview and Listen buttons, delay and depth sliders, flash and shake toggles, tier test buttons, and a jump to the played asset.
- The options category registers on addon load, so it appears under AddOns without a command.
- Tooling: `tools/make_flipbook.py` turns a folder of PNG frames into a flipbook sheet and its registration block.
- Revision 5: tiers removed. Scares are placed and sized on screen in the options panel, selection is random among enabled scares, and per-scare volume, flash, and shake were dropped.
- The scare list uses the client's `MinimalScrollBar` with `ScrollUtil.InitScrollFrameWithScrollBar` instead of a styled slider.
- All four editor corner handles resize in the direction they are dragged, pinning the opposite corner.
- Per-scare opacity, flipbook pass count (1-10, first included), fade in/out with a shared duration, and a procedural shake.
- Removal moved out of the addon into DingScare Studio and `tools/remove_scare.py`.
- The addon no longer exposes remove/restore controls; file removal is external and the addon registers only blocks still present in the packs.
- Width and Height now go up to 200 percent of the screen, so portrait frames can fill the width and crop vertically. Corner drags keep the opposite corner pinned until the center reaches a screen edge; use the sliders for sizes beyond that.
- Options panel fills its list even when the client shows it before SavedVariables finish loading, and repaints when a pack registers more scares.
- Flipbook speed is editable: the editor shows Frame time in milliseconds per frame on a squared slider so 10-100 ms dominates the travel, seeded from the GIF timing at build time and stored per asset.
- Tooling: the `wow-addon-dev` skill pack is installed for this project, with pinned Forever API lookup through `query.mjs`.
