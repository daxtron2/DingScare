# Task Backlog

Work tasks in order. Each task lists what to build, where, and how to prove it. "Author check" means the author must run it in game.

Status values: `todo`, `in progress`, `awaiting in-game check`, `done`.

## Milestone 1: MVP

### T-01 Confirm the client values (author check)

- **Status:** done
- **Do:** Install the scaffold. Run the two commands below in game.
- **Accept:**
  - `/dump select(4, GetBuildInfo())` prints `16001`. If not, update `## Interface` in `DingScare/DingScare.toc`.
  - `/dump GetMaxLevelForPlayerExpansion()` prints `60`. If not, report it before T-05.
  - The addon loads with no Lua errors. `/dingscare` prints the help line.

### T-02 SavedVariables

- **Status:** done
- **Files:** `Core.lua`, `Config.lua`
- **Do:**
  - On `ADDON_LOADED` for `DingScare`, create `DingScareDB` and `DingScareCharDB` if missing.
  - Fill missing keys from `Config.DEFAULTS`. Keep existing values.
  - Store `schemaVersion`. Add a migration hook that runs when the stored version is lower.
  - `DingScareCharDB.useCharacterSettings` selects the settings table. If true, read `DingScareCharDB.settings`. Otherwise read `DingScareDB.settings`.
  - Expose `ns.Core.GetSettings()`.
- **Accept:** A fresh install and an install with a partial table both end with every default key present. The per-character switch changes which table `GetSettings()` returns.

### T-03 Logic.lua

- **Status:** done
- **Files:** `Logic.lua`
- **Do:** Implement every function stub so `tests/test_logic.lua` passes. Do not call WoW APIs.
- **Accept:** `lua5.1 tests/run.lua` reports zero failures.

### T-04 Registry and public API

- **Status:** done
- **Files:** `Core.lua`
- **Do:**
  - `DingScare:Register(def)` validates with `Logic.ValidateAsset`. It rejects duplicate IDs. On failure it prints one chat line with the asset ID and reason and returns `false`. On success it stores the asset and returns `true`.
  - `DingScare:SetFinale(id)` accepts only a registered ID.
  - `DingScare:GetAssets()` returns a copy of the registry for the options panel.
  - Calls before `ADDON_LOADED` must work. Companion addons load after DingScare because of `## Dependencies`, so the registry exists by then.
- **Accept:** Registering a valid asset, an invalid asset, and a duplicate gives `true`, `false` with a message, and `false` with a message.

### T-05 Level-up trigger

- **Status:** done
- **Files:** `Core.lua`
- **Do:**
  - Register `PLAYER_LEVEL_UP`. Read `level` from the first payload argument. If it is not a plain number, fall back to `UnitLevel("player")`. Guard with `issecretvalue` if present.
  - Skip if the master switch is off.
  - Finale: if `level == GetMaxLevelForPlayerExpansion()` and a finale is set, play it.
  - Otherwise build the pool from enabled, non-finale scares with `Logic.BuildPool` and pick with `Logic.Pick`, using the in-memory history and `repeatDepth`.
  - Schedule playback with `C_Timer.NewTimer`. The delay is `Logic.RandomDelay(min, max, rng)` using the settings.
  - Overlap: cancel any pending timer and call `ns.Player.Stop()` before scheduling.
- **Accept:** `/dingscare sim <level>` runs the same path as the event. Two calls 0.1 s apart produce one scare, the second.

### T-06 Player: frame, image, sound, cleanup

- **Status:** done
- **Files:** `Player.lua`
- **Do:**
  - Build one frame at load. Parent `WorldFrame`. `SetAllPoints(WorldFrame)`. Strata `FULLSCREEN_DIALOG`. `SetIgnoreParentScale(true)` and `SetScale(UIParent:GetScale())`. Rescale on `UI_SCALE_CHANGED` and `DISPLAY_SIZE_CHANGED`. Never enable the mouse.
  - `Player.Preload(asset)` sets the texture on the hidden frame.
  - `Player.Play(asset, layout)` places the image from screen fractions, plays the sound on `Master`, and hides after the duration.
  - `Player.Stop()` stops animations, calls `StopSound`, clears the texture, and hides the frame.
- **Accept:** `/dingscare test` shows a scare and plays sound. Clicks reach the world during a scare. Author check: the scare shows with Alt+Z active.

### T-07 Slash commands

- **Status:** done
- **Files:** `Options.lua`
- **Do:** `/dingscare` prints help. `/dingscare test` plays a random enabled scare with no delay. `/dingscare finale` plays the finale. `/dingscare sim <level>` runs the full level-up path. `/dingscare options` opens the panel.
- **Accept:** Each command works. Bad input prints help.

### T-08 Placeholder pack

- **Status:** done
- **Files:** `DefaultPack.lua`
- **Do:** Generate six simple placeholder images, sounds, and one 4x4 numbered flipbook sheet in `DingScare/media/placeholder/`. Register them. Register the placeholder finale and call `SetFinale`.
- **Accept:** `/dingscare test` plays a registered placeholder, and Preview in the panel plays each one on demand.
- **Note:** The placeholder pack was removed after MVP. `DefaultPack.lua` is intentionally empty and scares come from `DingScare_UserMedia`.

## Milestone 2: v0.2

### T-09 No-repeat history

- **Status:** todo
- **Files:** `Core.lua`
- **Do:** Keep one history list in memory. Push each pick with `Logic.PushHistory`. Use the `repeatDepth` setting.
- **Accept:** Enable three scares and run `/dingscare test` 50 times. No scare repeats inside the window.

### T-10 Flipbook playback

- **Status:** done
- **Files:** `Player.lua`
- **Do:** For `"flipbook"` assets, add a `FlipBook` animation to the image texture. Set rows, columns, frames, frame width, and frame height from the asset. Set the duration from the asset or profile.
- **Accept:** The placeholder flipbook counts 1 to 16 in order and stops on the last frame. Author check: a 2048x2048 sheet plays without a stall.

### T-11 Shake and flash

- **Status:** dropped in Revision 5. The option toggles went with the tiers and no effect shipped.

### T-12 Options panel

- **Status:** done
- **Files:** `Options.lua`
- **Do:** Register a canvas category with `Settings.RegisterCanvasLayoutCategory` and `Settings.RegisterAddOnCategory` on `ADDON_LOADED`. Controls: master enable, delay min, delay max, repeat depth, scare list with enable, Edit, Preview, and Listen buttons, per-character switch, Play random button, and the on-screen editor with drag, corner handles, and X, Y, Width, Height sliders.
- **Accept:** Every control persists across `/reload`. There is no volume control.

## Milestone 3: v0.3

### T-13 User media template end to end

- **Status:** todo
- **Files:** `DingScare_UserMedia/`, `tools/gen_user_assets.py`
- **Do:** Run the generator on a sample folder. Confirm the output loads and registers.
- **Accept:** A user scare in `media/` plays through `/dingscare test` or Preview. Updating DingScare does not touch the folder.

### T-14 API hardening

- **Status:** todo
- **Files:** `Core.lua`, `README.md`
- **Do:** Add `DingScare.API_VERSION = 1`. Document `Register`, `SetFinale`, and `GetAssets` in the README.
- **Accept:** A second addon can check `DingScare.API_VERSION` before registering.

### T-15 Finale end to end

- **Status:** todo
- **Do:** Confirm `finaleOnly` scares never enter the random pool. Confirm the finale fires only at the cap.
- **Accept:** `/dingscare sim 60` plays the finale. `/dingscare sim 59` never does. Repeated `/dingscare test` never picks a `finaleOnly` scare.

## Milestone 4: v1.0

### T-16 Author media

- **Status:** todo (author)
- **Do:** Put the author's pack in `DingScare_UserMedia`. Master audio with `tools/master_audio.sh`. Build sheets with `tools/make_sheet.sh`.

### T-17 In-game test pass (author check)

- **Status:** todo
- **Do:** Run every item in section 10 of `docs/DESIGN.md`. Record results in that file.

### T-18 Packaging

- **Status:** todo
- **Files:** `.pkgmeta`, `.github/workflows/`
- **Do:** Package `DingScare/` for CurseForge under the Forever game version. Ship `DingScare_UserMedia` as a separate zip on the GitHub release.
- **Unknown:** Whether the BigWigs packager maps interface 16001 to the Forever game version. Community sources report CurseForge game version type ID `88568` for Forever. Verify both before the first upload.

### T-19 User README

- **Status:** todo
- **Files:** `README.md`
- **Do:** Write install steps, slash commands, and how to add media with the template.

## Support

### T-20 Asset tools

- **Status:** todo
- **Files:** `tools/`
- **Do:** Build the four tools listed in `tools/README.md` to match `docs/ASSET_SPEC.md`.
- **Accept:** Each tool runs on a sample input and its output passes `Logic.ValidateAsset`.

## Milestone 5: Revision 5

### T-21 Scare editor and tier removal

- **Status:** done
- **Files:** `Config.lua`, `Logic.lua`, `Core.lua`, `Player.lua`, `Options.lua`, `DefaultPack.lua`, `tests/test_logic.lua`, `docs/`, `tools/`
- **Do:** Remove the tier model. Store per-scare geometry as screen fractions in SavedVariables. Add the on-screen editor with drag, corner handles, and numeric sliders. Select uniformly at random among enabled scares with the repeat window.
- **Accept:** Every scare can be moved and resized, the values persist across `/reload`, and `/dingscare test` plays a random enabled scare. Schema version 2 resets the old per-tier state.
