# DingScare Design Document, Revision 5

**Status:** Final for agent implementation
**Repo copy:** This file is the source of truth. `AGENTS.md` and `docs/TASKS.md` derive from it.
**License:** MIT
**Target:** World of Warcraft: Forever, patch 1.60.1, `## Interface: 16001`
**API base:** Retail 12.1.5 (Mainline family) with Midnight's addon restrictions

Claims carry a tag: **fact** (checked against a primary source), **inference** (reasoned from facts), or **unknown** (needs an in-game test). Section 10 lists every in-game check.

## Changes from Revision 5

- The six-tier system is gone. Scares are independent assets with no level mapping.
- Each scare is positioned and sized in the options panel with drag and corner handles, mirrored by numeric sliders.
- Selection is uniform random among enabled scares, with the existing no-repeat window.
- Per-scare volume was requested and dropped: `PlaySoundFile` has no volume argument and CVar changes stay banned.
- Flash, shake, and the per-tier effect knobs were dropped with the tiers.

## Changes from Revision 3

- The author supplies all media. The doc no longer sets an asset sourcing policy.
- Dropped the first-run notice. Flash and shake toggles stay.
- Decided the frame parent. The scare stays visible when the UI is hidden.
- Set the license to MIT.
- Volume is set at development time. There is no user volume control and no CVar workaround.
- Split pure logic into `Logic.lua` and constants into `Config.lua` so rules can be tested outside the client.

## Changes from Revision 2

- Resolved the client. It is WoW: Forever, not retail and not Classic Era.
- Confirmed the `PLAYER_LEVEL_UP` payload and that it is not secret.
- Replaced the custom frame-sequence player with the built-in `FlipBook` animation.
- Moved user media into a separate companion addon so updates do not delete it.
- Replaced the per-tier volume slider with pre-mixed audio files. `PlaySoundFile` has no volume argument.
- Replaced "read the cap from config or the API" with `GetMaxLevelForPlayerExpansion()`.
- Added PNG and JPEG as allowed image formats.
- Clarified that new media files need only `/reload`, not a client restart.

## Decisions and risks to confirm

- **Client (fact):** WoW: Forever launched on November 4, 2026, with a permanent level cap of 60 ([Blizzard](https://worldofwarcraft.blizzard.com/en-us/news/24315820/), [Hitmarker](https://hitmarker.net/news/world-of-warcraft-forever-is-launching-november-4-blizzard-entertainment-announces-4786677)). Blizzard's addon team says Forever "shares Mainline WoW's UI architecture, including the vast majority of APIs available in 12.1.5" and that Midnight's secret-value restrictions are active ([Warcraft Wiki, Patch 1.60.1 API changes](https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes)). The "retail API with a cap of 60" conflict in Revision 2 is therefore not a conflict.
- **Video (fact):** `MovieFrame:StartMovie` takes only a Blizzard `movieID`. It cannot play an addon file ([Warcraft Wiki](https://warcraft.wiki.gg/wiki/API_MovieFrame_StartMovie)). Clips must be sprite sheets played with `FlipBook`.
- **Media:** The author acquires all bundled media and owns its licensing. Users add their own clips through the companion addon.
- **Full effect always on:** The author accepts this. There is no first-run notice. Flash and shake toggles stay in the options panel, default on.

## 1. Summary

DingScare plays a random audio and visual jump scare on top of the normal level-up ding. Every scare is placed and sized by the author in the options panel. Every level-up fires regardless of combat, instance, or mode. The release is public, English only, with no support commitment.

## 2. Goals and Non-Goals

**Goals**
- Fire a scare on every `PLAYER_LEVEL_UP`.
- Let the author place and size each scare in game.
- Support user-supplied images, sprite-sheet clips, and audio.
- Provide an options panel and a registration API for asset packs.

**Non-goals**
- No localization and no support channel.
- No party sharing or addon messaging.
- No streamer mode.
- No true video playback.
- No combat delay.
- No support for Classic Era, retail Midnight, or other clients.

## 3. Functional Requirements

1. **Trigger.** Register `PLAYER_LEVEL_UP`. The first payload argument is `level`, a non-nil number holding the new level (fact, from `UnitDocumentation.lua` in the [Forever UI source](https://github.com/Gethe/wow-ui-source/tree/forever)). The event has no secret-value flag, unlike restricted events such as `UNIT_SPELLCAST_START` (fact, same file). The payload should therefore be a plain number inside instances (inference, test in a dungeon).
2. **Scare model.** A scare is one image or one flipbook sheet plus one sound. It may carry geometry (`x`, `y`, `width`, `height`), all screen fractions. The options panel edits that geometry per asset.
3. **Level cap.** Read the cap with `GetMaxLevelForPlayerExpansion()`. It exists in the Forever client (fact, from `ExpansionDocumentation.lua`). It should return 60 (inference, check with `/dump GetMaxLevelForPlayerExpansion()`). Do not use `GetMaxPlayerLevel()` for the finale. Blizzard's own comment says it reflects per-player caps (fact, from `GameRulesUtil.lua`). A capped trial account would then see the finale early (inference).
4. **Per-scare settings.** `x` and `y` are the center of the image. `width` and `height` are fractions of the screen axes, so the same saved values hold across resolutions. The options panel drags the image or its corner handles, and numeric sliders mirror the same four values. Values persist per asset id.
5. **Asset pool.** Every registered scare that is not `finaleOnly` and not disabled can be drawn. The panel lists them with Preview and Listen buttons.
6. **Randomization.** Pick uniformly at random from the enabled pool. Never repeat the last N picks (default 2). Pools with N or fewer assets fall back to "not the same as last time". Single-asset pools are exempt.
7. **On top of the ding.** The default ding plays unmodified. The scare starts after a configurable delay (default 0.3-1.0 s), scheduled with `C_Timer.NewTimer` so it can be cancelled.
8. **Always fire.** No combat, instance, or mode checks. See section 6 for why this does not cause taint.
9. **Max-level finale.** When `level == GetMaxLevelForPlayerExpansion()`, play `finale` if it is set. Otherwise draw a normal random scare. The author designs the content.
10. **Overlapping level-ups.** Cancel the pending timer. Stop the current sound with `StopSound(handle)`. Stop all animation groups. Start the new scare. Do not queue.

## 4. Custom Media

### Images (fact, from [Warcraft Wiki SetTexture](https://warcraft.wiki.gg/wiki/API_TextureBase_SetTexture))

- Allowed formats: BLP, TGA, PNG, and JPEG. PNG paths must include the `.png` extension.
- Dimensions must be powers of two, for example 256x256 or 512x256. The wiki states this rule. Test one non-power-of-two file once to confirm it still applies on Forever.
- New files under `Interface/AddOns/` load after `/reload`. A client restart is not needed (since patch 9.0.1).
- Textures load asynchronously. Call `SetTexture` on a hidden texture when the level-up fires. The scare delay then covers most load time (inference).

### Clips as sprite sheets

- Use `AnimationGroup:CreateAnimation("FlipBook")` with `SetFlipBookRows`, `SetFlipBookColumns`, `SetFlipBookFrames`, `SetFlipBookFrameWidth`, and `SetFlipBookFrameHeight` ([Warcraft Wiki FlipBook](https://warcraft.wiki.gg/wiki/UIOBJECT_FlipBook)). All five methods exist in the Forever client (fact, from [BlizzardInterfaceResources, forever branch](https://github.com/Ketho/BlizzardInterfaceResources/tree/forever)).
- This replaces the hand-written frame flipper and its `OnUpdate` loop. One texture holds the whole clip, so load time and cleanup are simpler.
- The user converts a GIF or video into one grid image with ffmpeg, for example `ffmpeg -i in.mp4 -vf "fps=15,scale=256:256,tile=8x4" sheet.png`. That gives 32 frames, about 2 seconds, in a 2048x1024 sheet.
- `tools/make_flipbook.py` does the same from a folder of PNG frames: it picks the smallest power-of-two grid, writes the sheet, and writes the `Register` block. The client cannot list a folder at runtime, so this is a build step.
- Recommended limit: 256 px frames and a 2048x2048 sheet. The maximum texture size on Forever is unknown. Test a 4096x4096 sheet before allowing it.
- A 2048x2048 RGBA sheet uses about 16 MB of texture memory uncompressed (inference, from 2048 x 2048 x 4 bytes). BLP with DXT compression reduces this.

### Audio (fact, from [Warcraft Wiki PlaySoundFile](https://warcraft.wiki.gg/wiki/API_PlaySoundFile))

- OGG and MP3 are accepted. The file must exist before login or `/reload`.
- `PlaySoundFile(path, "Master")` ignores the Music and SFX toggles. It respects only the master volume slider and the "Enable Sound" toggle.
- `PlaySoundFile` has no volume argument. `PlaySound` has a `volumeOverride`, but it takes only Blizzard sound kit IDs, not addon files (fact, from `SoundDocumentation.lua`).
- **Decision:** The developer sets loudness in the file. There is no volume control in the panel. Master each file to taste and stay below clipping.
- Users get no volume control. The options panel has no volume setting.
- The addon never changes sound CVars.
- Files added through `DingScare_UserMedia` play at whatever loudness they were mastered at.

### Companion addon for user media

- **Problem (inference):** CurseForge and other addon managers replace the whole `DingScare` folder on update. Files a user adds to `DingScare/media/` or `DingScare/UserAssets.lua` would be deleted.
- **Decision:** Ship a template addon, `DingScare_UserMedia`, that users copy and own. Its TOC declares `## Dependencies: DingScare`. Its `Assets.lua` calls `DingScare:Register(def)` for each file in its own `media/` folder. DingScare never ships or overwrites this folder.
- An optional helper script scans the user folder and writes `Assets.lua`.

### Public API

- `DingScare:Register(def)` adds one asset. It validates required fields and file type. It rejects duplicate IDs with a chat warning.
- Other addons use the same call to add packs.

## 5. Options Panel

- Register the panel with `Settings.RegisterCanvasLayoutCategory` and `Settings.RegisterAddOnCategory` on `ADDON_LOADED`, so the category is listed under AddOns without a command. Both exist in `Blizzard_Settings_Shared` on Forever (fact).
- Master enable and a per-character settings switch
- Scare delay: a minimum and a maximum slider, 0.1 second steps
- Repeat-avoidance depth slider
- Scare list: one row per registered scare with an enable checkbox, an Edit button, a Preview button, and a Listen button
- Editor: drag the image on screen to move it, drag any corner handle to resize from that corner while the opposite corner stays pinned, and use the X, Y, Width, and Height sliders for exact values. Pinning holds until the center reaches a screen edge; wider frames slide instead, and their outer handles can sit off screen, so the sliders are the way to set sizes above the screen. File removal is external: DingScare Studio or `tools/remove_scare.py` deletes the pack block and its sheet, then deploy. The addon registers only what the packs still contain. Deleting media without removing its block leaves a green placeholder. Panel controls and Studio controls show hover tooltips. Images get a Duration slider in seconds; flipbooks get a Frame time slider in milliseconds per frame, derived from the duration and frame count. The frame-time slider uses a squared response so the common 10-100 ms range owns most of the track. Assets generated from a GIF start at the GIF's own timing. Flipbooks loop inside the editor so the frame you see matches playback. Every change persists immediately per asset id. Long ids are clipped to one line in the list; the editor header shows the full id. Below the geometry rows the editor adds Opacity (5-100 percent), Passes for flipbooks (1-10, first included), a shared Fade duration (0.05-2 s) with Fade in and Fade out checkboxes, and a Shake checkbox. One flipbook pass lasts the duration shown in the editor. Passes multiply that pass, so the control counts total plays: three passes at 0.5 s run for 1.5 s and the Frame time slider stays per pass. Fade in ramps alpha up from zero, fade out ramps it down at the end, and Shake offsets the image on a sine path. Opacity caps both fades
- Preview plays the scare in world with its sound. Listen plays the sound file alone at the loudness mastered into it
- Disabled scares leave the random pool and the test command, and stay disabled across `/reload`
- "Play random" button and `/dingscare test`: both play a random enabled scare, then open the panel scrolled to that scare's row with the row highlighted
- No volume control anywhere. Loudness lives in the files (see section 4)
- SavedVariables: `DingScareDB` account-wide, `DingScareCharDB` per character for overrides. Both use standard TOC directives. Blizzard fixed a SavedVariables loading bug in build 70009 ([Warcraft Wiki](https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes)).
- Optional addon compartment entry. The compartment loads on Forever (fact, from `Blizzard_Minimap.toc`).
- English strings only

## 6. Technical Design

### Files

```
DingScare/
  DingScare.toc
  LICENSE         -- MIT
  Config.lua      -- defaults, layout constants
  Logic.lua       -- pure functions: validation, picker, layout math (no WoW API)
  Core.lua        -- events, SavedVariables, scheduling, Register()
  Player.lua      -- frame, textures, animations, sound
  Options.lua     -- settings panel, slash commands
  DefaultPack.lua -- no built-in scares
  media/
DingScare_UserMedia/   -- template, shipped separately
  DingScare_UserMedia.toc
  Assets.lua
  media/
```

`Logic.lua` holds every rule that does not need the game client. Offline tests in `tests/` load it under plain Lua 5.1.

### TOC

```
## Interface: 16001
## Title: DingScare
## X-License: MIT
## SavedVariables: DingScareDB
## SavedVariablesPerCharacter: DingScareCharDB
## IconTexture: Interface\AddOns\DingScare\media\icon
```

- Interface 16001 is the 1.60.1 value in the Warcraft Wiki table and in Forever builds of Questie and Details ([GamGem](https://gamgem.com/wow-forever/addons), [WoW Forever Tier List](https://wowforevertierlist.com/addons/leveling)). Blizzard has not published the number on its own site. Check it in game with `/dump select(4, GetBuildInfo())`.
- One plain `DingScare.toc` is enough for a Forever-only addon. A `_Forever.toc` or `_Camelot.toc` suffix is needed only to share a folder with other clients ([Warcraft Wiki](https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes)).
- If code ever needs to detect Forever, compare `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT` (18). Blizzard added that constant in build 70170 (fact, same source).

### Frame

- Create one plain `Frame` at load time. Do not inherit any secure template.
- Strata `FULLSCREEN_DIALOG`. Do not use `TOOLTIP`. Tooltips would then draw under the scare.
- A new frame does not receive mouse input unless `EnableMouse(true)` is called (inference, from standard widget behavior). Do not call it. Clicks then pass through to the world and the UI.
- **Parent: `WorldFrame` (decision).** The scare must stay visible when the UI is hidden.
  - The Forever Alt+Z binding calls `SetUIVisibility(false)` (fact, from `Bindings_Camelot.xml`). In-game cinematics call `UIParent:Hide()` (fact, from `MovieFrame.lua`).
  - A frame parented to `WorldFrame` should stay visible in both cases (inference, high confidence). Test it in game.
  - `WorldFrame` does not use the UI scale. Call `SetIgnoreParentScale(true)` and `SetScale(UIParent:GetScale())`. Repeat on `UI_SCALE_CHANGED` and `DISPLAY_SIZE_CHANGED`. This keeps popup sizes consistent with the rest of the UI.
  - `SetAllPoints(WorldFrame)` covers the screen for fullscreen styles.
  - Fallback: if the test shows the frame still hides, parent to `UIParent` and accept that the scare hides with the UI. The author ruled out a heavier workaround.
- Alpha, scale, and flash use `AnimationGroup` with `Alpha` and `Scale` animations.
- Shake runs from the scare frame's `OnUpdate`: a small sine offset repositions the active texture each frame. The script is cleared whenever playback stops.

### Combat and taint (inference, high confidence)

- Taint and `ADDON_ACTION_BLOCKED` errors come from calling protected functions or changing secure frames in combat.
- DingScare calls no protected functions. It shows and hides only its own insecure frame.
- `SetTexture`, `PlaySoundFile`, `StopSound`, and animation calls are allowed while tainted. The wiki marks `SetTexture` "AllowedWhenTainted" (fact).
- Do not anchor to, hook, or reparent Blizzard unit frames, nameplates, or the level-up toast. Those can carry secret aspects under Midnight's rules.
- Do not call `GetFrameStrata` on Blizzard frames. Forever added a `FrameStrata` secret aspect in Beta 4 (fact, same source).

### Secret values

- `UnitLevel` has no `SecretReturns` flag. It takes only `AllowedWhenUntainted` secret arguments (fact, from `UnitDocumentation.lua`). `UnitLevel("player")` is safe as a fallback for the event payload (inference).
- Guard any other unit data with `issecretvalue()`. The function exists on Forever (fact). DingScare should not need other unit data.

### Cleanup

- After each scare: stop animation groups, call `StopSound`, hide the frame, clear the texture with `SetTexture(nil)`, and reset state.
- Clearing the texture lets the client release the sheet (inference). Confirm with the memory check in section 8.

## 7. Milestones

1. **MVP:** TOC at 16001, event hook, no built-in scares (user packs supply them), per-scare geometry editing, `/dingscare test`.
2. **v0.2:** No-repeat logic, `FlipBook` player, options panel.
3. **v0.3:** `Register()` API, `DingScare_UserMedia` template, finale hook.
4. **v1.0:** Author-supplied default pack, in-game test pass, CurseForge packaging under the Forever game version.

## 8. Testing

- `/dingscare test` for several scares and the finale
- 50+ simulated level-ups to check no-repeat logic
- Rapid back-to-back triggers for overlap handling
- Clicks pass through the frame in combat, out of combat, and on gamepad cursor
- Scare stays visible with the UI hidden (Alt+Z) and keeps its size after a UI scale change
- Full scare in combat produces no `ADDON_ACTION_BLOCKED` or taint warning (`/console taintLog 1`)
- Real level-up inside a dungeon to confirm the payload is a plain number
- Memory check with the largest allowed sprite sheet, before and after cleanup

## 9. Open Items

None.

## 10. In-Game Checks Before v1.0

| Check | Command or method | Expected |
|---|---|---|
| Interface number | `/dump select(4, GetBuildInfo())` | `16001` |
| Level cap | `/dump GetMaxLevelForPlayerExpansion()` | `60` |
| Project ID | `/dump WOW_PROJECT_ID, WOW_PROJECT_CAMELOT` | `18 18` |
| Non-power-of-two image | Load a 300x200 PNG | Fails or distorts |
| Max sheet size | Load a 4096x4096 sheet | Unknown |
| Payload in instance | Level up inside a dungeon | Plain number |
| Hidden UI | Press Alt+Z, run `/dingscare test` | Scare visible |
| Options panel | Run `/dingscare options` | Panel opens with the scare list, delay sliders, and editor controls |
| Scare preview | Click Preview and Listen on a row | Image or flipbook shows over the panel, sound plays at its mastered level |
| Per-scare disable persists | Uncheck a row, `/reload`, reopen the panel | Row stays unchecked and the scare never plays |
| Drag placement | Edit a scare, drag the image, `/reload`, preview it | Image plays at the new position |
| Corner resize | Drag a corner handle outward, then Preview | Image grows from that corner; the opposite corner stays put until the center reaches a screen edge |
| Slider sync | Drag the image, then read the X and Y sliders | Sliders show the dragged values |
| Remove scare | Remove it in Studio, deploy, `/reload` | Row stays gone and the scare never plays |
| Opacity | Set a scare to 0.50 and Preview | Image draws at half alpha |
| Passes | Set a flipbook to 3 passes and Preview | Animation plays three passes before the scare ends |
| Fades | Enable Fade in and Fade out at 0.5 s and Preview | Alpha ramps up at the start and down at the end |
| Shake | Enable Shake and Preview | Image jitters on a sine path while it plays |
| Duration edit | Edit a flipbook, set Frame time to 40 ms, Preview, `/reload` | Animation speeds up and the value survives the reload |
| Random selection | Run `/dingscare test` repeatedly with 3 scares enabled | The same scare never repeats inside the depth-2 window |
| Jump from test | Run `/dingscare test` | Panel opens on the played row, row highlighted |
