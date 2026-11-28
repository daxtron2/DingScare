# API Notes for WoW: Forever 1.60.1

These are the API facts DingScare depends on. Each entry has a tag and a source.

- **Fact:** read from Blizzard's UI source or the generated API docs.
- **Wiki:** read from the Warcraft Wiki, which contributors maintain.
- **Inference:** reasoned from facts. Not tested in game.
- **Unknown:** needs an in-game test. See sections 8 and 10 of `docs/DESIGN.md`.

## Pinned sources

| Source | Version | Link |
|---|---|---|
| Blizzard UI source, `forever` branch | 1.60.1 (71139), commit `d9c22e3`, 2026-11-25 | <https://github.com/Gethe/wow-ui-source/tree/forever> |
| BlizzardInterfaceResources, `forever` branch | 1.60.1 (70938), 2026-11-14 | <https://github.com/Ketho/BlizzardInterfaceResources/tree/forever> |
| Warcraft Wiki, Patch 1.60.1 API changes | read 2026-11-25 | <https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes> |

Paths below starting with `Interface/` are relative to the UI source repo. `GenDocs` means `Interface/AddOns/Blizzard_APIDocumentationGenerated/`.

## Client identity

| Item | Value | Tag | Source |
|---|---|---|---|
| Interface number | `16001` | Wiki | [Patch 1.60.1 API changes](https://warcraft.wiki.gg/wiki/Patch_1.60.1/API_changes) |
| API base | Retail 12.1.5 plus Forever changes | Fact | Blizzard blue post, 2026-09-15, quoted on the same wiki page |
| Secret values | Active, same as Midnight | Fact | Same blue post |
| Project ID | `WOW_PROJECT_CAMELOT` = 18 | Wiki | Same page. Added in build 70170 |
| TOC game type | `forever`, alias of `camelot`, family `mainline` | Wiki | Same page. Added in build 70291 |
| Level cap | 60 | Fact | [Blizzard](https://worldofwarcraft.blizzard.com/en-us/news/24315820/) |

A Forever-only addon needs one plain `DingScare.toc`. Suffixes such as `_Forever.toc` matter only when one folder serves several clients.

## Events

### PLAYER_LEVEL_UP (Fact, `GenDocs/UnitDocumentation.lua`)

```
PLAYER_LEVEL_UP: level, healthDelta, powerDelta, numNewTalents, numNewPvpTalentSlots,
                 strengthDelta, agilityDelta, staminaDelta, intellectDelta, spiritDelta
```

- `level` is a non-nil number. It is the new level.
- The event has no secret flag. Restricted events carry flags such as `SecretWhenUnitSpellCastRestricted`. This one carries none.
- Inference: the payload is a plain number inside instances. Unknown until tested in a dungeon.

### Other events used

| Event | Use | Tag | Source |
|---|---|---|---|
| `ADDON_LOADED` | Init SavedVariables | Fact | Standard. Fixed SavedVariables loading in build 70009 |
| `UI_SCALE_CHANGED` | Rescale the scare frame | Fact | `GenDocs/UIManagerDocumentation.lua` |
| `DISPLAY_SIZE_CHANGED` | Rescale the scare frame | Fact | `GenDocs/VideoDocumentation.lua` |

## Functions

| Function | Notes | Tag | Source |
|---|---|---|---|
| `GetMaxLevelForPlayerExpansion()` | Returns the game cap. Use it for the finale. | Fact (exists). Inference (returns 60) | `GenDocs/ExpansionDocumentation.lua` |
| `GetMaxPlayerLevel()` | Reflects per-player caps. Do not use it for the finale. | Fact | Comment in `Interface/AddOns/Blizzard_SharedXML/GameRulesUtil.lua` |
| `UnitLevel(unit)` | No `SecretReturns` flag. Safe fallback. | Fact | `GenDocs/UnitDocumentation.lua` |
| `PlaySoundFile(path, "Master")` | Returns `willPlay, soundHandle`. OGG and MP3. No volume argument. The file must exist before login or `/reload`. | Wiki | [PlaySoundFile](https://warcraft.wiki.gg/wiki/API_PlaySoundFile) |
| `StopSound(handle)` | Stops a playing sound. | Fact | Used in FrameXML, listed in GlobalAPI |
| `PlaySound(kitID, ...)` | Has `volumeOverride` but takes only sound kit IDs. Not usable for addon files. | Fact | `GenDocs/SoundDocumentation.lua` |
| `C_Timer.NewTimer(sec, fn)` | Returns a handle with `:Cancel()`. | Fact (exists) | BlizzardInterfaceResources `GlobalAPI.lua` |
| `issecretvalue(v)` | Guards secret values. | Fact (exists) | Same |
| `Settings.RegisterCanvasLayoutCategory(frame, name)` | Returns a category. | Fact | `Interface/AddOns/Blizzard_Settings_Shared/Blizzard_Settings.lua` |
| `Settings.RegisterAddOnCategory(category)` | Adds it to the AddOns tab. | Fact | Same file |
| `Settings.OpenToCategory(categoryID)` | Opens the panel. | Fact | Same file |
| `C_AddOns.GetAddOnMetadata(name, field)` | Reads TOC fields. | Fact (exists) | GlobalAPI |
| `MovieFrame:StartMovie(movieID)` | Blizzard movies only. Cannot play addon files. | Wiki | [StartMovie](https://warcraft.wiki.gg/wiki/API_MovieFrame_StartMovie) |
| Per-file volume | There is no addon volume control for played files. Loudness lives in the files, and the options panel exposes no volume setting. | Fact | `PlaySoundFile` and `PlaySound` entries above |

## Widgets

| API | Notes | Tag | Source |
|---|---|---|---|
| `Texture:SetTexture(pathOrID)` | BLP, TGA, PNG, JPEG. PNG needs the `.png` extension. Power-of-two sizes. Loads asynchronously. New files need only `/reload`. Allowed when tainted. | Wiki | [SetTexture](https://warcraft.wiki.gg/wiki/API_TextureBase_SetTexture) |
| `AnimationGroup:CreateAnimation("FlipBook")` | `SetFlipBookRows`, `SetFlipBookColumns`, `SetFlipBookFrames`, `SetFlipBookFrameWidth`, `SetFlipBookFrameHeight`. | Fact (exists), Wiki (usage) | WidgetAPI, [FlipBook](https://warcraft.wiki.gg/wiki/UIOBJECT_FlipBook) |
| `Alpha`, `Scale`, `Translation` animations | Flash, zoom, shake. `SetLooping("BOUNCE")` for shake. | Fact (exists) | WidgetAPI |
| `Frame:SetIgnoreParentScale(true)` | Needed with the `WorldFrame` parent. | Fact (exists) | WidgetAPI |
| `Frame:SetFrameStrata("FULLSCREEN_DIALOG")` | Scare strata. | Fact (exists) | WidgetAPI |

## UI hiding

| Behavior | Tag | Source |
|---|---|---|
| Alt+Z calls `SetUIVisibility(false)` on Forever | Fact | `Interface/AddOns/Blizzard_FrameXML/Bindings_Camelot.xml` |
| Movies call `UIParent:Hide()` | Fact | `Interface/AddOns/Blizzard_FrameXML/MovieFrame.lua` |
| A frame parented to `WorldFrame` stays visible in both cases | Inference | Not tested |

## Restrictions that matter here

| Rule | Tag | Source |
|---|---|---|
| `GetFrameStrata` returns a secret for frames with the `FrameStrata` aspect | Fact | Beta 4 notes on the wiki page |
| Creature and object GUIDs are obfuscated | Fact | Beta 5 notes. Not used by DingScare |
| `SendChatMessage` "EMOTE" needs a hardware event outside instances | Fact | Beta 4 notes. Not used by DingScare |

## Addon compartment

The `## AddonCompartmentFunc` TOC field is read in `Interface/AddOns/Blizzard_Minimap/Mainline/AddonCompartment.lua`. The `Blizzard_Minimap.toc` loads that file for the Mainline family, then a Camelot override for visuals. Inference: the field works on Forever. Optional feature.

## Unknowns

| Question | Test |
|---|---|
| Live interface number is still 16001 | `/dump select(4, GetBuildInfo())` |
| `GetMaxLevelForPlayerExpansion()` returns 60 | `/dump GetMaxLevelForPlayerExpansion()` |
| Power-of-two rule still applies | Load a 300x200 PNG |
| Maximum texture size | Load a 4096x4096 sheet |
| Level-up payload is plain inside instances | Level up in a dungeon |
| `WorldFrame` parent survives Alt+Z | Alt+Z, then `/dingscare test 6` |
