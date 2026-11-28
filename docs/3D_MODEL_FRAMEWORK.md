# 3D model rendering in the WoW UI layer

Research target: World of Warcraft: Forever, patch 1.60.1, `## Interface: 16001`
(`FPWeapons/FPWeapons.toc:1`). Question: how does the FPWeapons addon render the
first-person weapon, is that the same rendering path the vanilla equipment preview uses, and
what can an arbitrary addon do with the technique.

Evidence base: the Forever UI source at commit `d9c22e32cb240afb82bb2ecefbb78ef935333f59`,
plus the FPWeapons addon files. All citations resolve inside that source tree; the FPWeapons
base path is declared in the Verification log. Facts that could not be verified from source are
in `## Unknown` instead of being asserted.

## Short answer

- FPWeapons does not borrow the equipment preview frame. It creates its own model widgets and
  drives them with the same engine calls the preview uses. Two widget families are involved:
  three `DressUpModel` frames for weapon-only mode (`FPWeapons/FPWeapons.lua:117`) and four
  `ModelScene` frames with one actor each for hand/arm mode
  (`FPWeapons/FPWeapons.lua:302`, `FPWeapons/FPWeapons.lua:311`), plus an invisible probe actor
  (`FPWeapons/FPWeapons.lua:1425`).
- The vanilla equipment preview is a `ModelScene` too
  (`Interface/AddOns/Blizzard_UIPanels_Game/Mainline/DressUpFrames.xml:82`). It loads model
  scene 596 (`Interface/AddOns/Blizzard_UIPanels_Game/Mainline/DressUpFrames.lua:345`,
  `:369`) and fills the player actor with
  `actor:SetModelByUnit("player", ...)` plus `actor:TryOn(...)`
  (`Interface/AddOns/Blizzard_SharedXML/SecureUtil.lua:122`, `:127`). FPWeapons' hand/arm mode
  makes the same two calls (`FPWeapons/FPWeapons.lua:1639`, `:1583`). The renderer is the same;
  the frame ownership is not.
- The technique is a general UI model renderer, not a player-only preview. An addon can render
  the player, other units, creatures by display ID, items and item appearances, mounts and pets
  by their display IDs, and raw model files by file ID. It cannot load external model files,
  read pixels back, draw custom geometry or shaders, or enumerate display IDs.
- A "3D model framework" for addons is feasible with existing, unprotected, `Environment = All`
  widgets. The hard parts are data (finding IDs), asynchronous load timing, and secret-value
  rules for unit identity. See `Potential framework`.

## 1. What FPWeapons actually renders with

### 1.1 Weapon-only mode: DressUpModel frames

Three `DressUpModel` frames are created on a full-screen background overlay, one each for main
hand, off hand and ranged (`FPWeapons/FPWeapons.lua:117`). `DressUpModel` is a client script
object available in every environment
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIDressUpModelDocumentation.lua:3`,
`:5`). It is a character model with a dress-up layer: `Dress`, `Undress`, `UndressSlot`,
`TryOn`, `SetAutoDress`, `SetSheathed`, and item-transmog accessors
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIDressUpModelDocumentation.lua:10`,
`:40`, `:47`, `:155`, `:192`, `:223`, `:240`).

This mode builds a stripped character holding the weapon. It sets the model to the player,
undresses it, tries on the sleeve slots, then tries on the item link with the hand slot and
enchant ID (`FPWeapons/FPWeapons.lua:2722`, `:2726`). If the item is a custom model file
instead of an inventory item, the frame gets a raw model ID through `SetModel`
(`FPWeapons/FPWeapons.lua:2781`), which the model API accepts as a `ModelAsset`
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleModelAPIDocumentation.lua:574`).

Transform is per frame: `SetModelScale`, `SetFacing`, `SetPosition`
(`FPWeapons/FPWeapons.lua:1310`, `:1311`, `:1314`), which come from the simple-model API
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleModelAPIDocumentation.lua:605`,
`:497`, `:645`).

### 1.2 Hand/arm mode: ModelScene and actors

The primary mode creates a `ModelScene` frame inside a `pcall`
(`FPWeapons/FPWeapons.lua:302`) and one actor per hand plus a casting model
(`FPWeapons/FPWeapons.lua:311`). A `ModelScene` is a client script object available in every
environment (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:3`,
`:5`), and its actors are a separate script object
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:3`,
`:5`).

Each hand actor is fed the player with `SetModelByUnit`
(`FPWeapons/FPWeapons.lua:1639`), pivoted around the body centre with `SetUseCenterForOrigin`
(`FPWeapons/FPWeapons.lua:1640`,
`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:588`),
then dressed by trying on appearance IDs for the sleeve slots and the weapon
(`FPWeapons/FPWeapons.lua:1583`). The animation is then played per actor.

The reason for the second path is stated in the addon and matches the API: actors take an
animation speed, `DressUpModel:SetAnimation` does not
(`FPWeapons/FPWeapons.lua:131`). Actor animation arguments are animation, variation, speed and
offset (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:341`,
`:354`); the character-model animation call takes only animation and variation
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICharacterModelBaseDocumentation.lua:124`).
FPWeapons passes speed explicitly on the actor path (`FPWeapons/FPWeapons.lua:1527`) and falls
back to a two-argument call on the DressUpModel path
(`FPWeapons/FPWeapons.lua:1341`).

An extra invisible actor inside the main-hand scene is used as a data source:
`SetModelByUnit` builds the player, then `GetItemTransmogInfo` is read off it to learn applied
transmog (`FPWeapons/FPWeapons.lua:1425`, `FPWeapons/FPWeapons.lua:1400`). This is a model used
as an oracle, not for display. Actor transmog accessors exist for that purpose
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorDocumentation.lua:104`,
`:65`).

### 1.3 Camera and scene framing

The scene camera is set to the origin with zero yaw/pitch/roll, a fixed vertical field of view,
and explicit near and far clip planes
(`FPWeapons/FPWeapons.lua:305`,
`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:424`,
`:373`, `:384`, `:363`). Actors are placed in scene space around that camera
(`FPWeapons/FPWeapons.lua:1366`).

Camera control is fully scripted by the addon, not by a Blizzard template: position,
orientation, FOV and clip are direct scene calls
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:424`,
`:396`, `:373`, `:384`). The scene also supports view insets and translation, which crop or
shift the rendered viewport (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:567`,
`:577`).

### 1.4 Dressing and appearance plumbing

Blizzard's own code dresses models two ways: an item link through `TryOn`
(`Interface/AddOns/Blizzard_UIPanels_Game/Mainline/DressUpFrames.lua:102`) or an item-modified
appearance ID through the same call
(`Interface/AddOns/Blizzard_SharedXML/SecureUtil.lua:127`). FPWeapons uses appearance IDs,
resolved from the item with `C_TransmogCollection.GetItemInfo`
(`FPWeapons/FPWeapons.lua:1372`). The documented return of that function is
`itemAppearanceID, itemModifiedAppearanceID`
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/TransmogItemsDocumentation.lua:521`);
the addon passes the second value to `TryOn`. The reverse lookup, source ID to item, is
`C_TransmogCollection.GetSourceInfo`
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/TransmogItemsDocumentation.lua:615`),
used at `FPWeapons/FPWeapons.lua:2688`.

The try-on result is an enum with success, wrong race, not equippable and data-pending values
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/UIModelInfoSharedDocumentation.lua:6`),
which lets a framework distinguish "not yet loaded" from "cannot wear this".

### 1.5 Animation

Actors are the animation-capable widget. Beyond speed, the actor can blend between animations
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:354`,
used at `FPWeapons/FPWeapons.lua:1572`), report the current animation
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:46`,
used at `FPWeapons/FPWeapons.lua:1524`) and apply spell visual kits
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:577`).

Character models (PlayerModel, DressUpModel) expose a narrower set: `SetAnimation` with no
speed, `HasAnimation`, `FreezeAnimation`, `PlayAnimKit` and `ApplySpellVisualKit`
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICharacterModelBaseDocumentation.lua:124`,
`:82`, `:31`, `:97`, `:10`). The whole scene can be paused, with an option to also pause
global model playback
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:556`).

### 1.6 Lighting

FPWeapons sets scene lights per frame with direction, ambient and diffuse colour
(`FPWeapons/FPWeapons.lua:1684`), using the scene light API
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:546`,
`:488`, `:512`).

For the DressUpModel path it uses the character/simple-model `SetLight` table form and falls
back to positional arguments if the table form is rejected
(`FPWeapons/FPWeapons.lua:2224`). The table structure is the documented `ModelLight`: directional
or omnidirectional, point or direction, ambient and diffuse intensity and colour
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/SharedScriptObjectModelLightDocumentation.lua:6`,
`:10`). The simple-model API also exposes `SetFogColor`, `SetGlow` and `SetShadowEffect`
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleModelAPIDocumentation.lua:507`,
`:540`, `:688`), and the scene exposes fog, desaturation and light visibility
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:10`,
`:436`, `:546`).

### 1.7 Load lifecycle and visibility

Model geometry loads asynchronously. The actor exposes `IsLoaded`
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:252`)
and fires `OnModelLoaded` through the actor template
(`Interface/AddOns/Blizzard_SharedXML/ModelSceneActorMixin.xml:6`). Anything applied while the
model is still loading is discarded when the load completes; FPWeapons re-applies dressing on a
timer schedule and documents that the pivot can be reset by a model load
(`FPWeapons/FPWeapons.lua:1579`, `:1645`).

Visibility is alpha-based, not `Hide`. The addon states that a 3D model ignores its parent's
alpha (`FPWeapons/FPWeapons.lua:112`) and fades the frames and actors themselves
(`FPWeapons/FPWeapons.lua:479`, `FPWeapons/FPWeapons.lua:512`). The model API has its own alpha
for character models (`Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleModelAPIDocumentation.lua:585`)
and for actors (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:330`).
`SetKeepModelOnHide` keeps a character model alive while hidden
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICharacterModelBaseDocumentation.lua:209`),
which Blizzard uses for an offscreen dress-up oracle
(`Interface/AddOns/Blizzard_TransmogShared/Blizzard_TransmogShared.lua:101`,
`:103`).

### 1.8 What is not part of the rendering technique

- Camera CVars: the addon writes `cameraSmoothStyle`, `cameraTerrainTilt`, `cameraMode` and
  `test_cameraDynamicPitch` (`FPWeapons/FPWeapons.lua:2858`). That is first-person camera
  plumbing, not model rendering, and it is why the addon refuses to toggle in combat
  (`FPWeapons/FPWeapons.lua:2906`). Model calls themselves are not combat-gated in the source;
  the addon plays attack animations in combat (`FPWeapons/FPWeapons.lua:2032`).
- Mouse capture: the overlay frame stays click-through. Nothing in the model API requires
  enabling mouse.
- Blizzard templates: the addon creates raw widget types, not `ModelSceneMixinTemplate`
  (`Interface/AddOns/Blizzard_SharedXML/ModelSceneMixin.xml:9`) or
  `PanningModelSceneMixinTemplate` (`:25`). Templates add orbit/zoom behaviour in Lua; they are
  optional.

## 2. Is this the equipment preview technique?

At the widget and API level, yes. The preview is a `ModelScene`
(`Interface/AddOns/Blizzard_UIPanels_Game/Mainline/DressUpFrames.xml:82`) that transitions to
model scene 596 (`Interface/AddOns/Blizzard_UIPanels_Game/Mainline/DressUpFrames.lua:345`,
`:369`), then calls `SetupPlayerForModelScene`
(`Interface/AddOns/Blizzard_UIPanels_Game/Mainline/DressUpFrames.lua:379`), which does
`actor:SetModelByUnit("player", sheatheWeapons, autoDress, hideWeapons, useNativeForm)` and
tries on each modified appearance
(`Interface/AddOns/Blizzard_SharedXML/SecureUtil.lua:107`, `:122`, `:127`). Item links are
dressed through `playerActor:TryOn(link, ...)`
(`Interface/AddOns/Blizzard_UIPanels_Game/Mainline/DressUpFrames.lua:102`).

FPWeapons hand/arm mode does the same two calls on its own actors
(`FPWeapons/FPWeapons.lua:1639`, `:1583`). What differs is ownership and framing: FPWeapons owns
the scene, camera, transforms, animation speed and lighting, and it renders fragments of a
character (arms) instead of a full dressed model.

The weapon-only mode uses `DressUpModel`, which is the older character-model widget with a
dress-up layer (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIDressUpModelDocumentation.lua:3`,
`:223`). The current equipment preview frame is a `ModelScene`, not a `DressUpModel`
(`Interface/AddOns/Blizzard_UIPanels_Game/Mainline/DressUpFrames.xml:82`). Transmog code still
uses `DressUpModel` elsewhere: `Blizzard_TransmogShared` creates one hidden helper
(`Interface/AddOns/Blizzard_TransmogShared/Blizzard_TransmogShared.lua:101`), and the Wardrobe
declares a `DressUpModel` template and instantiates a grid of them
(`Interface/AddOns/Blizzard_Collections/Mainline/Blizzard_Wardrobe.xml:4`, `:445`). The underlying
model renderer is still the same family: both are client script objects built on the same
character-model calls (`SetUnit`, `SetCreature`, `SetDisplayInfo`, `SetItem`, `SetItemAppearance`
at `Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICharacterModelBaseDocumentation.lua:240`,
`:153`, `:164`, `:185`, `:197`).

Comparison of Blizzard surfaces:

| Surface | Widget | Player setup |
|---|---|---|
| Equipment preview (`DressUpFrame`) | `ModelScene` (`Interface/AddOns/Blizzard_UIPanels_Game/Mainline/DressUpFrames.xml:82`) | scene 596, `SetModelByUnit("player", ...)`, `TryOn` (`Interface/AddOns/Blizzard_SharedXML/SecureUtil.lua:122`, `:127`) |
| Inspect | `PlayerModel` (`Interface/AddOns/Blizzard_InspectUI/Mainline/InspectPaperDollFrame.xml:112`) | `SetUnit(InspectFrame.unit)` (`Interface/AddOns/Blizzard_InspectUI/Mainline/InspectPaperDollFrame.lua:84`) |
| Paper doll pet tab | `ModelScene` via `C_PetInfo.GetPetUIModelSceneID` (`Interface/AddOns/Blizzard_APIDocumentationGenerated/PetInfoDocumentation.lua:92`) | `SetModelByUnitCreatureDisplayID("pet")` (`Interface/AddOns/Blizzard_UIPanels_Game/Mainline/PaperDollFrame.lua:3001`) |
| Quest NPC / gossip portrait | `ModelScene` (`Interface/AddOns/Blizzard_UIPanels_Game/Mainline/QuestFrame.lua:532`) | `SetModelByUnit("player", ...)` |
| Wardrobe set details | dress-up widget (`Interface/AddOns/Blizzard_Collections/Shared/Blizzard_Wardrobe_Sets.lua:747`) | `SetUnit("player", false, ...)` (`:748`) |
| Tabard designer | `TabardModel` (`Interface/AddOns/Blizzard_UIPanels_Game/Mainline/TabardFrame.lua:67`) | `SetUnit("player")` (`:67`) |
| FPWeapons weapon-only | `DressUpModel` (`FPWeapons/FPWeapons.lua:117`) | `SetUnit("player")`, `Undress`, `TryOn` (`FPWeapons/FPWeapons.lua:2722`, `:2726`) |
| FPWeapons hands | `ModelScene` + actor (`FPWeapons/FPWeapons.lua:302`, `:311`) | `SetModelByUnit("player", false, true, ...)`, `TryOn` (`FPWeapons/FPWeapons.lua:1639`, `:1583`) |

## 3. The model widget family in Forever

| Type | Creation evidence | Model sources | Animation speed | Several models | Notes |
|---|---|---|---|---|---|
| `ModelScene` + actor | `CreateFrame("ModelScene")` (`FPWeapons/FPWeapons.lua:302`), `CreateActor` (`:311`) | unit, creature display, file, unit display, glue character | Yes (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:341`) | Yes, N actors per scene (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:280`) | Camera, fog, light, desaturation, draw layer, 3D-to-2D projection |
| `PlayerModel` | `CreateFrame("PlayerModel", nil, frame)` (`Interface/AddOns/Blizzard_PTRFeedback/Blizzard_PTRFeedback_Frames.lua:539`) | unit, creature, display info, item, appearance, raw model | No (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICharacterModelBaseDocumentation.lua:124`) | One per frame | Fixed camera helpers plus custom camera (`Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleModelAPIDocumentation.lua:477`) |
| `DressUpModel` | `CreateFrame("DressUpModel")` (`FPWeapons/FPWeapons.lua:117`) | as PlayerModel, plus dress-up layer | No (`:124`) | One per frame | `Undress`, `TryOn`, transmog info, sheathed state (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIDressUpModelDocumentation.lua:240`, `:223`, `:47`, `:192`) |
| `CinematicModel` | `<CinematicModel>` (`Interface/AddOns/Blizzard_GarrisonTemplates/Blizzard_GarrisonMissionTemplates.xml:819`) | creature data (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICinematicModelDocumentation.lua:82`) | Animation offset, jump, fade, own camera | No | Mission-complete cinematics; no Lua-side creation evidence in the source |
| `TabardModel` | `TabardModel:SetUnit("player")` (`Interface/AddOns/Blizzard_UIPanels_Game/Mainline/TabardFrame.lua:67`) | unit plus tabard colour API | N/A | One | Tabard designer only |

A `ModelScene` without the Blizzard mixin still works for rendering: FPWeapons creates the raw
frame and calls `CreateActor` directly (`FPWeapons/FPWeapons.lua:302`, `:311`). The mixin adds
convenience, not capability: actor pooling with template `ModelSceneActorTemplate`
(`Interface/AddOns/Blizzard_SharedXML/ModelSceneMixin.lua:7`,
`Interface/AddOns/Blizzard_SharedXMLBase/Pools.lua:570`), `GetPlayerActor`
(`Interface/AddOns/Blizzard_SharedXML/ModelSceneMixin.lua:197`), scene loading by model scene ID
(`:30`) and a 3D-to-2D helper (`:321`, wrapping
`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:333`).

## 4. Can an addon show any model?

### 4.1 What each widget accepts as a model source

Actor setters:

| Setter | Input | Evidence |
|---|---|---|
| `SetModelByUnit` | unit token, sheathe, auto-dress, hide weapons, native form, bow string, custom race | `Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:447` |
| `SetModelByCreatureDisplayID` | creature display ID, optional player customisations | `:399` |
| `SetModelByFileID` | file asset, mip flag | `:415` |
| `SetModelByPath` | file asset, mip flag | `:431` |
| `SetModelByUnitCreatureDisplayID` | unit token | `:469` |
| `SetPlayerModelFromGlues` | character index and dress flags | `:504` |
| `TryOn` | item link or modified appearance ID, hand slot, enchant | `:626` |

Character-model setters (PlayerModel and DressUpModel):

| Setter | Input | Evidence |
|---|---|---|
| `SetUnit` | unit token, blend, native form | `Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICharacterModelBaseDocumentation.lua:240` |
| `SetCreature` | creature ID, optional display ID | `:153` |
| `SetDisplayInfo` | display ID, optional mount display | `:164` |
| `SetItem` | item ID, appearance mod, item visual | `:185` |
| `SetItemAppearance` | item appearance ID, visual ID, subclass | `:197` |
| `SetModel` | model asset, no-mip flag | `Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleModelAPIDocumentation.lua:574` |

So the answer is: any model that has a game-side identity the API accepts, not only the player.
Blizzard itself renders creatures by display ID
(`Interface/AddOns/Blizzard_SharedXML/SecureUtil.lua:134`, `:136`), raw model files by file ID
(`Interface/AddOns/Blizzard_Commentator/CommentatorVictoryFanfare.lua:13`,
`Interface/AddOns/Blizzard_HousingModelPreview/Blizzard_HousingModelPreview.lua:186`), and raw
model IDs on a PlayerModel (`Interface/AddOns/Blizzard_RecruitAFriend/RecruitAFriendFrame.lua:660`).

### 4.2 Which IDs an addon can obtain

| Target | Source in the Forever API | Evidence |
|---|---|---|
| Player character with current gear | `SetModelByUnit("player")` or `SetUnit("player")` | `Interface/AddOns/Blizzard_SharedXML/SecureUtil.lua:122` |
| Another unit's appearance | `SetUnit(unit)` / `SetModelByUnit(unit)` | `Interface/AddOns/Blizzard_InspectUI/Mainline/InspectPaperDollFrame.lua:84` |
| A unit's creature display | `SetModelByUnitCreatureDisplayID(unit)` | `Interface/AddOns/Blizzard_UIPanels_Game/Mainline/PaperDollFrame.lua:3001` |
| A creature by ID | `SetCreature(creatureID, displayID)` | `Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICharacterModelBaseDocumentation.lua:153` |
| A creature by display ID | `SetModelByCreatureDisplayID(displayID)` | `Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:399` |
| A mount's display IDs | `C_MountJournal.GetAllCreatureDisplayIDsForMountID` | `Interface/AddOns/Blizzard_APIDocumentationGenerated/MountJournalDocumentation.lua:53` |
| A pet's display ID | `C_PetJournal.GetPetInfoBySpeciesID`, 12th return | `Interface/AddOns/Blizzard_Collections/Shared/Blizzard_PetCollection.lua:1310` |
| An item's model | `SetItem`, `TryOn`, `SetItemAppearance` | `Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICharacterModelBaseDocumentation.lua:185`, `:197` |
| An appearance's model | `C_TransmogCollection.GetSourceInfo`, `TryOn` | `Interface/AddOns/Blizzard_APIDocumentationGenerated/TransmogItemsDocumentation.lua:615` |
| A model scene (mount/pet displays) | `C_ModelInfo.GetModelSceneInfoByID` | `Interface/AddOns/Blizzard_APIDocumentationGenerated/UIModelInfoDocumentation.lua:105` |
| Actor metadata for a scene | `C_ModelInfo.GetModelSceneActorInfoByID` | `:73` |
| An arbitrary M2 file | `SetModelByFileID`, `SetModel` | `Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:415`, `Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleModelAPIDocumentation.lua:574` |

What is not available in-game: a mapping from creature ID to display ID, an enumeration of
model scene IDs, or an enumeration of model file IDs. The generated docs expose only lookup by
ID (`Interface/AddOns/Blizzard_APIDocumentationGenerated/UIModelInfoDocumentation.lua:57`, `:73`,
`:105`), so an addon that wants arbitrary creatures has to ship or fetch its own ID tables.

### 4.3 Hard limits

- No external assets: every setter takes a game-side identity (unit, display ID, file ID, item
  or appearance). There is no API that loads a model from disk
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:415`,
  `:431`).
- No readback: the model is a render target, not a texture. There is no screen capture of a
  model frame in the model API surface
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:3`).
- No custom geometry or shaders: the only g-buffer control is flagged as restricted
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleModelAPIDocumentation.lua:710`,
  `:712`).
- One scene per actor: an actor belongs to its scene; scenes can hand an actor over
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:588`)
  but the same actor cannot render in two frames at once.
- Animation IDs are data, not enumerable: setters take an animation ID
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:341`)
  and the only query is the current one (`:46`).

## 5. Restrictions and failure modes

### 5.1 Secret values

Every mutating model call in the generated docs carries
`SecretArguments = "AllowedWhenUntainted"`
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:20`,
`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:321`,
`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICharacterModelBaseDocumentation.lua:12`).
Unit-driven calls additionally require declassified unit identity:
`SetUnit` (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICharacterModelBaseDocumentation.lua:242`)
and `SetModelByUnit`
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:449`).

Practical consequence: a value returned by a restricted API can be secret, and passing a
secret into these setters from addon (tainted) code is not allowed. Values that come from
model queries can also be secret on the way out: actor alpha has a secret aspect
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:34`,
`:332`). FPWeapons guards its transmog read with `issecretvalue`
(`FPWeapons/FPWeapons.lua:1394`). The player's own identity is the safe case; Blizzard uses
`"player"` everywhere in this surface
(`Interface/AddOns/Blizzard_SharedXML/SecureUtil.lua:122`).

### 5.2 Restricted calls

The only model call marked with engine restrictions in this build is `SetUseGBuffer`
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleModelAPIDocumentation.lua:712`).
No model setter is marked `HasRestrictions`, and all model script objects are
`Environment = "All"`
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIDressUpModelDocumentation.lua:5`,
`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:5`).
No protected-function or secure-template requirement appears for rendering or dressing.

### 5.3 Combat

No combat guard exists in Blizzard's model code paths or in the model API docs. FPWeapons
animates actors during combat swings (`FPWeapons/FPWeapons.lua:2032`), and only blocks its own
CVar write in combat (`FPWeapons/FPWeapons.lua:2906`). Inference: model creation, dressing,
camera and animation are usable in combat; camera CVars are the part that is not.

### 5.4 Asynchronous load

`IsLoaded` (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:252`)
and the actor's `OnModelLoaded` script
(`Interface/AddOns/Blizzard_SharedXML/ModelSceneActorMixin.xml:6`) are the reliable signals.
Dressing applied before load is lost, and the pivot resets
(`FPWeapons/FPWeapons.lua:1579`). Blizzard's own setup also re-runs on scene reset
(`Interface/AddOns/Blizzard_UIPanels_Game/Mainline/DressUpFrames.lua:379`).

### 5.5 Alpha and visibility

A model's alpha is its own, not the parent's: FPWeapons documents that a 3D model ignores parent
alpha (`FPWeapons/FPWeapons.lua:112`) and fades the frames and actors
(`FPWeapons/FPWeapons.lua:479`, `:512`). Character models have `SetModelAlpha`
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleModelAPIDocumentation.lua:585`);
actors have `SetAlpha`
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:330`).
`SetKeepModelOnHide` exists for hidden-but-live character models
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICharacterModelBaseDocumentation.lua:209`).

### 5.6 Glue-only API

`SetPlayerModelFromGlues`
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:504`)
is only used behind a glue-screen check in Blizzard code
(`Interface/AddOns/Blizzard_SharedXML/SecureUtil.lua:120`). Do not plan a gameplay UI around it.

## Potential framework

This section is capability analysis, not an implementation plan.

What a reusable addon-side 3D model framework could expose, using only evidenced calls:

- Scene management: create a `ModelScene`, create N actors, move an actor between scenes
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:18`,
  `:588`), order it relative to UI layers
  (`:446`) and allow overlapping models (`:353`).
- Model sources: one unified "show this model" call mapping to unit, creature ID, display ID,
  file ID, item ID, appearance ID, or model scene ID, with the IDs resolved from the sources in
  section 4.2. Dress-up is a separate layer on top (PlayerModel and DressUpModel).
- Dressing: appearance IDs plus illusions (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIDressUpModelDocumentation.lua:223`),
  item transmog info round-trips
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorDocumentation.lua:104`,
  `:65`), and slot queries (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIDressUpModelDocumentation.lua:47`).
- Animation: ID, speed, offset, blend operation, pause, spell visual kit
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:341`,
  `:354`, `:577`, `Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:556`).
- Framing: actor transform (`:557`, `:588`) and scene camera position, orientation, FOV, near
  and far clip, view insets and translation
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:424`,
  `:373`, `:384`, `:567`, `:577`).
- Environment: light model, fog, desaturation, gradient mask, particle scale, glow, shadow
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:456`,
  `:436`, `Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:374`,
  `:484`, `Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleModelAPIDocumentation.lua:540`,
  `:688`).
- Anchoring 2D UI to a model: project a scene point to screen coordinates and depth
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:333`,
  wrapper at `Interface/AddOns/Blizzard_SharedXML/ModelSceneMixin.lua:321`).
- Mount composition: attach a rider actor to a mount actor
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorDocumentation.lua:10`,
  `:42`).
- Data oracles: hidden or offscreen models used to answer questions, not to display, such as
  checking attachment points for illusions
  (`Interface/AddOns/Blizzard_TransmogShared/Blizzard_TransmogShared.lua:109`, `:110`) or reading
  applied transmog (`FPWeapons/FPWeapons.lua:1425`).

What stays out of reach:

- Loading models or textures the client does not ship. All sources are game IDs
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:415`).
- Screenshot or pixel readback of a model. No such call exists in the model API surface
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:3`,
  `Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleModelAPIDocumentation.lua:3`).
- Custom geometry, shaders or g-buffer writes: the only knob is restricted
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleModelAPIDocumentation.lua:712`).
- Rendering in world space. These are UI frames; the model exists in a scene owned by the
  frame (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:3`).
- ID discovery. There is no enumeration for display IDs, file IDs or model scene IDs; only
  lookups by ID (`Interface/AddOns/Blizzard_APIDocumentationGenerated/UIModelInfoDocumentation.lua:105`).
- Unrestricted identity: secret unit identity blocks unit-driven calls
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:449`).

Cost model, from the evidence: one `ModelScene` can hold several actors and one camera set
(`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:280`),
and FPWeapons runs four scenes plus the probe actor and three DressUpModels simultaneously
(`FPWeapons/FPWeapons.lua:302`, `:117`) with timer-driven re-dressing. That is the only
performance datum available offline; see `## Unknown`.

## In-game harness

`tools/ingame-model-tests/` is a standalone dev addon: its own TOC with `## Interface: 16001`,
one Lua file, not loaded by DingScare. The release builder zips only `DingScare` and
`DingScare_UserMedia` (`tools/dingscare-studio/src/core.rs:869`), so the folder never reaches a
release.

Install by copying the folder to `Interface/AddOns/IngameModelTests`, then `/reload`. Commands:

- `/imt list` prints the test list.
- `/imt 1` … `/imt 9` runs one test.
- `/imt all` runs the automatic tests (1, 2, 3, 6, 7, 9) one after another, waiting for each to
  finish; every test owns its scenes and cleans them up before the next starts.
- `/imt combat` arms the combat probe, then pull a mob and let combat drop.

Every test prints `IMT-<n>` lines with observed values. Tests 4, 5 and 8 are manual: 4 wants a
world run and an instance run, 5 wants a pull, 8 wants a visual comparison against a red overlay.

## Verification log

Base paths:

- Forever UI source: `C:/source/dingscare/.cache/wow-ui-source`, commit
  `d9c22e32cb240afb82bb2ecefbb78ef935333f59`.
- FPWeapons: `D:/Blizzard/World of Warcraft/_forever_/Interface/AddOns/FPWeapons`.
- All `Interface/...` citations are relative to the Forever UI source root.
- All `FPWeapons/...` citations are relative to the FPWeapons addon root.
- All `tools/...` citations are relative to the dingscare repository root.

Fetch and pin:

```sh
mkdir -p .cache
git clone --depth 1 --branch forever https://github.com/Gethe/wow-ui-source .cache/wow-ui-source
git -C .cache/wow-ui-source rev-parse HEAD
```

Result: `d9c22e32cb240afb82bb2ecefbb78ef935333f59`. The cache is ignored through
`.git/info/exclude` (`.cache/`), so no tracked file changed.

Citation check:

```sh
python .cache/verify_citations.py
```

The checker parses every backticked `path:line` in this document (prose and index) and asserts,
against the pinned tree, that the file exists, the line is in range, the line is non-empty, and
the line contains the symbol named for it in the `Citations` index. `.../` rows in the index
continue the directory of the row above. Scratch copy of the checker:

```python
import os, re
root = "C:/source/dingscare/.cache/wow-ui-source"
fpw = "D:/Blizzard/World of Warcraft/_forever_/Interface/AddOns/FPWeapons"
text = open("docs/3D_MODEL_FRAMEWORK.md", encoding="utf-8").read()
def full(p):
    if p.startswith("FPWeapons/"):
        return os.path.join(fpw, p[10:])
    if p.startswith("tools/"):
        return os.path.join("C:/source/dingscare", p)
    return os.path.join(root, p)
cur, rows = None, []
for m in re.finditer(r"^\| `([^`]+?):(\d+)` \| ([^|]*)\|", text, re.M):
    path, line, sym = m.group(1), int(m.group(2)), m.group(3).strip()
    if path.startswith("..."):
        path = os.path.dirname(cur) + "/" + path[4:]
    cur = path
    rows.append((path, line, sym))
bad = []
for path, line, sym in rows:
    lines = open(full(path), encoding="utf-8", errors="replace").read().splitlines()
    if not (0 < line <= len(lines)) or not lines[line - 1].strip():
        bad.append((path, line, "empty or out of range")); continue
    ident = re.search(r"[A-Za-z_][A-Za-z0-9_]{2,}", sym)
    if ident and ident.group(0) not in lines[line - 1]:
        bad.append((path, line, ident.group(0)))
prose = re.findall(r"`((?:Interface|FPWeapons|tools)/[^`:]+?\.(?:lua|xml|toc|rs)):(\d+)`", text)
for path, line in prose:
    lines = open(full(path), encoding="utf-8", errors="replace").read().splitlines()
    if not (0 < int(line) <= len(lines)) or not lines[int(line) - 1].strip():
        bad.append((path, int(line), "prose empty or out of range"))
print("rows", len(rows), "bad", len(bad))
for b in bad: print(b)
```

Result: `rows 179 bad 0`, with 269 inline citations also checked for a non-empty target line.
The checker found one wrong line, `FPWeapons/FPWeapons.lua:2692` where the symbol lives at
`:2688` (`GetSourceInfo`), so the citation was corrected. Review caught one overbroad claim: an
early draft said the transmog code held only one `DressUpModel`; the Wardrobe uses it for its
item grid
(`Interface/AddOns/Blizzard_Collections/Mainline/Blizzard_Wardrobe.xml:4`, `:445`), so the
sentence was narrowed and those citations added. Prose-only citations were also read by eye,
because the checker asserts only non-emptiness for prose.

Unknown verdict check:

```sh
python .cache/verify_unknowns.py
```

```python
import re
text = open("docs/3D_MODEL_FRAMEWORK.md", encoding="utf-8").read()
entries = re.split(r"^- \*\*U", text.split("## Unknown", 1)[1], flags=re.M)[1:]
addon = open("tools/ingame-model-tests/IngameModelTests.lua", encoding="utf-8").read()
bad = []
for entry in entries:
    name = entry.split("—")[0].strip()
    found = re.findall(r"\*\*Verdict:\*\* (Resolved|Not answerable offline)", entry)
    if len(found) != 1:
        bad.append((name, "verdict count", len(found))); continue
    if found[0] == "Resolved":
        if not re.search(r"(?:Interface|FPWeapons)/[^\s`)]+:\d+", entry):
            bad.append((name, "resolved without citation"))
    else:
        tests = set(re.findall(r"IMT-(\d+)", entry))
        if not tests:
            bad.append((name, "no test id"))
        for number in tests:
            if "IMT-" + number not in addon:
                bad.append((name, "test missing from addon", number))
print("unknowns", len(entries), "bad", len(bad))
for b in bad: print(b)
```

Result: `unknowns 9 bad 0`.

Syntax check for the harness:

```sh
luac -v
luac -p tools/ingame-model-tests/IngameModelTests.lua
```

Result: `Lua 5.1.5`, exit 0. The TOC declares `## Interface: 16001`
(`tools/ingame-model-tests/IngameModelTests.toc:1`).

Repository hygiene:

```sh
git status --porcelain
git -C "D:/Blizzard/World of Warcraft/_forever_/Interface/AddOns/FPWeapons" status --porcelain
```

The dingscare working tree shows pre-existing modifications plus `docs/3D_MODEL_FRAMEWORK.md`
and `tools/ingame-model-tests/`. The release builder packages only `DingScare` and
`DingScare_UserMedia` (`tools/dingscare-studio/src/core.rs:869`). The FPWeapons directory is not
a git worktree, so no modification is possible there by this work.

## Citations

Every line below was read from the pinned tree during verification. Rows that start with `.../`
continue the directory of the row above, so each row still names a full file path.

| Location | Symbol or text | Proves |
|---|---|---|
| `FPWeapons/FPWeapons.toc:1` | `## Interface: 16001` | Target client build |
| `FPWeapons/FPWeapons.lua:112` | `3D model ignores its parent's alpha` | Model alpha is not inherited from the parent |
| `FPWeapons/FPWeapons.lua:117` | `CreateFrame("DressUpModel"` | Weapon-only mode uses DressUpModel |
| `FPWeapons/FPWeapons.lua:131` | `actors support animation playback speed` | Why hand/arm mode uses actors |
| `FPWeapons/FPWeapons.lua:302` | `pcall(CreateFrame, "ModelScene"` | Raw ModelScene creation by an addon |
| `FPWeapons/FPWeapons.lua:305` | `SetCameraPosition` | Scene camera placed at origin |
| `FPWeapons/FPWeapons.lua:311` | `pcall(f.CreateActor, f)` | Per-hand actor creation |
| `FPWeapons/FPWeapons.lua:479` | `mhWeapon:SetAlpha` | Fade via frame alpha |
| `FPWeapons/FPWeapons.lua:512` | `f.SetAlpha` / `a.SetAlpha` | Fade via scene and actor alpha |
| `FPWeapons/FPWeapons.lua:1310` | `SetModelScale` | DressUpModel transform |
| `FPWeapons/FPWeapons.lua:1311` | `SetFacing` | DressUpModel transform |
| `FPWeapons/FPWeapons.lua:1314` | `SetPosition` | DressUpModel transform |
| `FPWeapons/FPWeapons.lua:1341` | `pcall(model.SetAnimation, model, anim, 0, speed)` | Speed argument attempted on DressUpModel |
| `FPWeapons/FPWeapons.lua:1372` | `C_TransmogCollection.GetItemInfo` | Item to appearance lookup |
| `FPWeapons/FPWeapons.lua:1394` | `and not issecretvalue(v)` | Secret-value guard on transmog reads |
| `FPWeapons/FPWeapons.lua:1400` | `num(info.appearanceID)` | Appearance ID read from actor |
| `FPWeapons/FPWeapons.lua:1425` | `SetModelByUnit` on probe actor | Hidden model used as data oracle |
| `FPWeapons/FPWeapons.lua:1527` | `SetAnimation, a, animID, 0, speed` | Actor animation with speed |
| `FPWeapons/FPWeapons.lua:1583` | `a.TryOn, a, p.weapon, ...` | Appearance IDs tried on actor |
| `FPWeapons/FPWeapons.lua:1639` | `SetModelByUnit, a, "player", false, true, false, true` | Player model on actor |
| `FPWeapons/FPWeapons.lua:1640` | `SetUseCenterForOrigin` | Body-centre pivot |
| `FPWeapons/FPWeapons.lua:1684` | `SetLightDirection` | Scene light per frame |
| `FPWeapons/FPWeapons.lua:2032` | `pcall(a.SetAnimation, a, id, 0, Scene.attack.SPEED` | Animation runs in combat |
| `FPWeapons/FPWeapons.lua:2224` | `model.SetLight, model, true, {` | ModelLight table form with fallback |
| `FPWeapons/FPWeapons.lua:2688` | `GetSourceInfo` | Source ID to item |
| `FPWeapons/FPWeapons.lua:2722` | `frame:SetUnit("player")` | DressUpModel player model |
| `FPWeapons/FPWeapons.lua:2726` | `frame.TryOn, frame, "item:" .. id` | Item link try-on |
| `FPWeapons/FPWeapons.lua:2781` | `modelFrame:SetModel(value)` | Raw model ID on DressUpModel |
| `FPWeapons/FPWeapons.lua:2858` | `SetCVar(name, c[2])` | Camera CVars are addon plumbing |
| `FPWeapons/FPWeapons.lua:2906` | `InCombatLockdown` | Toggle blocked in combat |
| `Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIDressUpModelDocumentation.lua:3` | `Name = "FrameAPIDressUpModel"` | DressUpModel script object |
| `.../FrameAPIDressUpModelDocumentation.lua:5` | `Environment = "All"` | Available to addons |
| `.../FrameAPIDressUpModelDocumentation.lua:10` | `Name = "Dress"` | Dress-up layer |
| `.../FrameAPIDressUpModelDocumentation.lua:47` | `GetItemTransmogInfoList` | Transmog list query |
| `.../FrameAPIDressUpModelDocumentation.lua:155` | `SetAutoDress` | Dress control |
| `.../FrameAPIDressUpModelDocumentation.lua:192` | `SetSheathed` | Sheathe control |
| `.../FrameAPIDressUpModelDocumentation.lua:223` | `TryOn` | Item/appearance try-on |
| `.../FrameAPIDressUpModelDocumentation.lua:240` | `Undress` | Strip model |
| `Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:5` | `Environment = "All"` | Available to addons |
| `.../FrameAPIModelSceneFrameDocumentation.lua:10` | `ClearFog` | Fog control |
| `.../FrameAPIModelSceneFrameDocumentation.lua:18` | `CreateActor` | Actor creation API |
| `.../FrameAPIModelSceneFrameDocumentation.lua:29` | `GetActorAtIndex` | Actor access |
| `.../FrameAPIModelSceneFrameDocumentation.lua:107` | `GetCameraPosition` | Camera readback |
| `.../FrameAPIModelSceneFrameDocumentation.lua:267` | `GetLightType` | Light model |
| `.../FrameAPIModelSceneFrameDocumentation.lua:280` | `GetNumActors` | Several actors per scene |
| `.../FrameAPIModelSceneFrameDocumentation.lua:333` | `Project3DPointTo2D` | 3D to 2D projection |
| `.../FrameAPIModelSceneFrameDocumentation.lua:353` | `SetAllowOverlappedModels` | Overlapping models |
| `.../FrameAPIModelSceneFrameDocumentation.lua:363` | `SetCameraFarClip` | Clip control |
| `.../FrameAPIModelSceneFrameDocumentation.lua:373` | `SetCameraFieldOfView` | FOV control |
| `.../FrameAPIModelSceneFrameDocumentation.lua:384` | `SetCameraNearClip` | Clip control |
| `.../FrameAPIModelSceneFrameDocumentation.lua:424` | `SetCameraPosition` | Camera placement |
| `.../FrameAPIModelSceneFrameDocumentation.lua:436` | `SetDesaturation` | Colour control |
| `.../FrameAPIModelSceneFrameDocumentation.lua:446` | `SetDrawLayer` | Layer ordering |
| `.../FrameAPIModelSceneFrameDocumentation.lua:456` | `SetFogColor` | Fog control |
| `.../FrameAPIModelSceneFrameDocumentation.lua:488` | `SetLightAmbientColor` | Light control |
| `.../FrameAPIModelSceneFrameDocumentation.lua:512` | `SetLightDirection` | Light control |
| `.../FrameAPIModelSceneFrameDocumentation.lua:546` | `SetLightVisible` | Light control |
| `.../FrameAPIModelSceneFrameDocumentation.lua:556` | `SetPaused` | Scene pause |
| `.../FrameAPIModelSceneFrameDocumentation.lua:567` | `SetViewInsets` | Viewport crop |
| `.../FrameAPIModelSceneFrameDocumentation.lua:577` | `SetViewTranslation` | Viewport shift |
| `.../FrameAPIModelSceneFrameDocumentation.lua:588` | `TakeActor` | Actor handover |
| `Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:32` | `GetAlpha` | Alpha query |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:34` | `SecretReturnsForAspect = { Enum.SecretAspect.Alpha }` | Alpha can be secret |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:46` | `GetAnimation` | Current animation query |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:112` | `GetModelFileID` | Model identity query |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:125` | `GetModelPath` | Model path query |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:252` | `IsLoaded` | Load signal |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:321` | `SecretArguments = "AllowedWhenUntainted"` | Secret-value rule |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:330` | `SetAlpha` | Actor alpha |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:332` | `SecretArgumentsAddAspect` | Alpha aspect |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:341` | `SetAnimation` | Animation with speed and offset |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:354` | `SetAnimationBlendOperation` | Blending control |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:374` | `SetGradientMask` | Effect control |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:399` | `SetModelByCreatureDisplayID` | Creature display source |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:415` | `SetModelByFileID` | File ID source |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:431` | `SetModelByPath` | Path source |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:447` | `SetModelByUnit` | Unit source |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:449` | `RequiresDeclassifiedUnitIdentity = true` | Unit identity restriction |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:469` | `SetModelByUnitCreatureDisplayID` | Unit display source |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:484` | `SetParticleOverrideScale` | Effect control |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:504` | `SetPlayerModelFromGlues` | Glue-only source |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:557` | `SetScale` | Actor scale |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:577` | `SetSpellVisualKit` | Visual kit |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:588` | `SetUseCenterForOrigin` | Pivot control |
| `.../FrameAPIModelSceneFrameActorBaseDocumentation.lua:626` | `TryOn` | Actor try-on |
| `Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorDocumentation.lua:10` | `AttachToMount` | Mount composition |
| `.../FrameAPIModelSceneFrameActorDocumentation.lua:42` | `DetachFromMount` | Mount composition |
| `.../FrameAPIModelSceneFrameActorDocumentation.lua:65` | `DressPlayerSlot` | Slot dressing |
| `.../FrameAPIModelSceneFrameActorDocumentation.lua:104` | `GetItemTransmogInfoList` | Transmog readback |
| `Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICharacterModelBaseDocumentation.lua:10` | `ApplySpellVisualKit` | Visual kit |
| `.../FrameAPICharacterModelBaseDocumentation.lua:12` | `SecretArguments = "AllowedWhenUntainted"` | Secret-value rule |
| `.../FrameAPICharacterModelBaseDocumentation.lua:31` | `FreezeAnimation` | Animation control |
| `.../FrameAPICharacterModelBaseDocumentation.lua:43` | `GetDisplayInfo` | Display query |
| `.../FrameAPICharacterModelBaseDocumentation.lua:82` | `HasAnimation` | Animation query |
| `.../FrameAPICharacterModelBaseDocumentation.lua:97` | `PlayAnimKit` | Anim kit |
| `.../FrameAPICharacterModelBaseDocumentation.lua:116` | `RefreshUnit` | Unit refresh |
| `.../FrameAPICharacterModelBaseDocumentation.lua:124` | `SetAnimation` | No speed argument |
| `.../FrameAPICharacterModelBaseDocumentation.lua:143` | `SetCamDistanceScale` | Camera helper |
| `.../FrameAPICharacterModelBaseDocumentation.lua:153` | `SetCreature` | Creature source |
| `.../FrameAPICharacterModelBaseDocumentation.lua:164` | `SetDisplayInfo` | Display source |
| `.../FrameAPICharacterModelBaseDocumentation.lua:185` | `SetItem` | Item source |
| `.../FrameAPICharacterModelBaseDocumentation.lua:197` | `SetItemAppearance` | Appearance source |
| `.../FrameAPICharacterModelBaseDocumentation.lua:209` | `SetKeepModelOnHide` | Model lifetime |
| `.../FrameAPICharacterModelBaseDocumentation.lua:219` | `SetPortraitZoom` | Camera helper |
| `.../FrameAPICharacterModelBaseDocumentation.lua:229` | `SetRotation` | Rotation |
| `.../FrameAPICharacterModelBaseDocumentation.lua:240` | `SetUnit` | Unit source |
| `.../FrameAPICharacterModelBaseDocumentation.lua:242` | `RequiresDeclassifiedUnitIdentity = true` | Unit identity restriction |
| `Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleModelAPIDocumentation.lua:220` | `GetModelFileID` | Model identity query |
| `.../SimpleModelAPIDocumentation.lua:356` | `HasAttachmentPoints` | Attachment query |
| `.../SimpleModelAPIDocumentation.lua:465` | `SetCameraTarget` | Camera helper |
| `.../SimpleModelAPIDocumentation.lua:477` | `SetCustomCamera` | Custom camera |
| `.../SimpleModelAPIDocumentation.lua:497` | `SetFacing` | Transform |
| `.../SimpleModelAPIDocumentation.lua:507` | `SetFogColor` | Fog |
| `.../SimpleModelAPIDocumentation.lua:540` | `SetGlow` | Glow |
| `.../SimpleModelAPIDocumentation.lua:563` | `SetLight` | Light |
| `.../SimpleModelAPIDocumentation.lua:574` | `SetModel` | Raw model source |
| `.../SimpleModelAPIDocumentation.lua:585` | `SetModelAlpha` | Model alpha |
| `.../SimpleModelAPIDocumentation.lua:605` | `SetModelScale` | Transform |
| `.../SimpleModelAPIDocumentation.lua:625` | `SetPaused` | Pause |
| `.../SimpleModelAPIDocumentation.lua:645` | `SetPosition` | Transform |
| `.../SimpleModelAPIDocumentation.lua:667` | `SetSequence` | Sequence |
| `.../SimpleModelAPIDocumentation.lua:688` | `SetShadowEffect` | Shadow |
| `.../SimpleModelAPIDocumentation.lua:710` | `SetUseGBuffer` | Restricted call |
| `.../SimpleModelAPIDocumentation.lua:712` | `HasRestrictions = true` | Restriction marker |
| `Interface/AddOns/Blizzard_APIDocumentationGenerated/SharedScriptObjectModelLightDocumentation.lua:6` | `Name = "ModelLight"` | Light table |
| `.../SharedScriptObjectModelLightDocumentation.lua:10` | `omnidirectional` | Light table field |
| `Interface/AddOns/Blizzard_APIDocumentationGenerated/UIModelInfoDocumentation.lua:11` | `AddActiveModelScene` | Scene registration |
| `.../UIModelInfoDocumentation.lua:57` | `GetModelSceneActorDisplayInfoByID` | Lookup by ID only |
| `.../UIModelInfoDocumentation.lua:73` | `GetModelSceneActorInfoByID` | Lookup by ID only |
| `.../UIModelInfoDocumentation.lua:105` | `GetModelSceneInfoByID` | Lookup by ID only |
| `.../UIModelInfoDocumentation.lua:128` | `UiModelSceneInfoUpdated` | Scene info event |
| `Interface/AddOns/Blizzard_APIDocumentationGenerated/UIFileAssetAPIDocumentation.lua:5` | `C_UIFileAsset` | FileAsset namespace |
| `.../UIFileAssetAPIDocumentation.lua:11` | `GetFileID` | FileAsset is a file ID or a path |
| `.../UIFileAssetAPIDocumentation.lua:27` | `IsKnownFile` | Shipped or loose file check |
| `Interface/AddOns/Blizzard_APIDocumentationGenerated/UIModelInfoSharedDocumentation.lua:6` | `ItemTryOnReason` | Try-on result enum |
| `Interface/AddOns/Blizzard_APIDocumentationGenerated/MountJournalDocumentation.lua:53` | `GetAllCreatureDisplayIDsForMountID` | Mount display IDs |
| `Interface/AddOns/Blizzard_APIDocumentationGenerated/TransmogItemsDocumentation.lua:521` | `GetItemInfo` | Item to appearance |
| `.../TransmogItemsDocumentation.lua:615` | `GetSourceInfo` | Source to item |
| `Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICinematicModelDocumentation.lua:82` | `SetCreatureData` | Cinematic model source |
| `Interface/AddOns/Blizzard_APIDocumentationGenerated/PetInfoDocumentation.lua:92` | `GetPetUIModelSceneID` | Current pet model scene |
| `Interface/AddOns/Blizzard_SharedXML/ModelSceneMixin.lua:7` | `ModelSceneActorTemplate` | Actor template |
| `.../ModelSceneMixin.lua:30` | `SetFromModelSceneID` | Scene loading |
| `.../ModelSceneMixin.lua:155` | `SetModelByUnit("player"` | Mount attachment path |
| `.../ModelSceneMixin.lua:197` | `GetPlayerActor` | Player actor lookup |
| `.../ModelSceneMixin.lua:321` | `Transform3DPointTo2D` | Projection helper |
| `Interface/AddOns/Blizzard_SharedXML/ModelSceneMixin.xml:9` | `ModelSceneMixinTemplate` | Optional template |
| `Interface/AddOns/Blizzard_SharedXML/ModelSceneMixin.xml:25` | `PanningModelSceneMixinTemplate` | Optional template |
| `Interface/AddOns/Blizzard_SharedXML/ModelSceneActorMixin.xml:6` | `OnModelLoaded` | Load script |
| `Interface/AddOns/Blizzard_SharedXMLBase/Pools.lua:570` | `CreateActor(name, template)` | Pooled actor creation |
| `Interface/AddOns/Blizzard_SharedXML/SecureUtil.lua:107` | `SetupPlayerForModelScene` | Preview player setup |
| `.../SecureUtil.lua:120` | `SetPlayerModelFromGlues` | Glue-only branch |
| `.../SecureUtil.lua:122` | `SetModelByUnit("player"` | Preview player model |
| `.../SecureUtil.lua:127` | `TryOn(itemModifiedAppearanceID)` | Preview try-on |
| `.../SecureUtil.lua:134` | `SetupItemPreviewActor` | Item/creature preview actor |
| `.../SecureUtil.lua:136` | `SetModelByCreatureDisplayID` | Creature display source |
| `Interface/AddOns/Blizzard_UIPanels_Game/Mainline/DressUpFrames.xml:82` | `ModelScene` inheriting panning template | Preview widget |
| `.../DressUpFrames.lua:102` | `playerActor:TryOn(link, ...)` | Link try-on |
| `.../DressUpFrames.lua:345` | `DRESS_UP_FRAME_MODEL_SCENE_ID = 596` | Preview scene ID |
| `.../DressUpFrames.lua:369` | `TransitionToModelSceneID` | Preview scene load |
| `.../DressUpFrames.lua:379` | `SetupPlayerForModelScene` | Preview player setup |
| `.../PaperDollFrame.lua:3001` | `SetModelByUnitCreatureDisplayID("pet")` | Unit display source |
| `.../PaperDollFrame.xml:616` | `CharacterModelScene` | Paper doll scene |
| `.../QuestFrame.lua:532` | `SetModelByUnit("player"` | NPC frame player model |
| `.../TabardFrame.lua:67` | `TabardModel:SetUnit("player")` | Tabard model |
| `Interface/AddOns/Blizzard_InspectUI/Mainline/InspectPaperDollFrame.xml:112` | `<PlayerModel name="InspectModelFrame"` | PlayerModel widget |
| `Interface/AddOns/Blizzard_InspectUI/Mainline/InspectPaperDollFrame.lua:84` | `SetUnit(InspectFrame.unit)` | Other-unit model |
| `Interface/AddOns/Blizzard_Collections/Shared/Blizzard_Wardrobe_Sets.lua:747` | `SetAutoDress(false)` | Dress-up widget |
| `.../Blizzard_Wardrobe_Sets.lua:748` | `SetUnit("player", false, ...)` | Dress-up player model |
| `Interface/AddOns/Blizzard_Collections/Mainline/Blizzard_Wardrobe.xml:4` | `DressUpModel name="WardrobeItemsModelTemplate"` | Wardrobe uses DressUpModel |
| `.../Blizzard_Wardrobe.xml:445` | `DressUpModel parentArray="Models"` | Wardrobe grid of DressUpModels |
| `Interface/AddOns/Blizzard_Collections/Shared/Blizzard_PetCollection.lua:1310` | `GetPetInfoBySpeciesID` | Pet display ID |
| `Interface/AddOns/Blizzard_TransmogShared/Blizzard_TransmogShared.lua:101` | `CreateFrame("DressUpModel"` | Hidden model oracle |
| `.../Blizzard_TransmogShared.lua:103` | `SetKeepModelOnHide(true)` | Hidden model lifetime |
| `.../Blizzard_TransmogShared.lua:109` | `SetItemAppearance` | Appearance-only model |
| `.../Blizzard_TransmogShared.lua:110` | `HasAttachmentPoints` | Data query on model |
| `Interface/AddOns/Blizzard_RecruitAFriend/RecruitAFriendFrame.lua:660` | `SetModel(1601381)` | Raw model ID |
| `Interface/AddOns/Blizzard_Commentator/CommentatorVictoryFanfare.lua:13` | `SetModelByFileID` | File ID source |
| `Interface/AddOns/Blizzard_HousingModelPreview/Blizzard_HousingModelPreview.lua:186` | `SetModelByFileID` | File ID source |
| `Interface/AddOns/Blizzard_GarrisonTemplates/Blizzard_GarrisonMissionTemplates.xml:819` | `<CinematicModel` | Cinematic model widget |

## Unknown

Status: four of nine resolved from source; five are classified as not answerable offline and
carry a numbered probe in `tools/ingame-model-tests/`. Each entry states one verdict, the
evidence, and the test that would settle a remaining question.

- **U1 — `ModelScene:CreateActor()` called with no arguments.**
  **Verdict:** Not answerable offline. The generated docs declare both arguments non-nilable
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:18`).
  Blizzard's actor pool always passes a name of `nil` plus a template
  (`Interface/AddOns/Blizzard_SharedXMLBase/Pools.lua:570`), so a nil name is exercised and a
  missing template is not. FPWeapons omits both (`FPWeapons/FPWeapons.lua:311`). Missing
  evidence: whether the C side substitutes a default template. Test: `IMT-1` calls `CreateActor`
  with four argument shapes and prints what returns.
- **U2 — `SetModelByPath` with a path string.**
  **Verdict:** Resolved. A `FileAsset` is a file ID or a path: `C_UIFileAsset.GetFileID`
  documents that a non-ID asset returns its file ID, or nil when the path is unknown to the
  client, and `C_UIFileAsset.IsKnownFile` accepts shipped assets and loose files
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/UIFileAssetAPIDocumentation.lua:11`,
  `:27`). `SetModelByPath` takes a `FileAsset`
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:431`).
  A path is therefore a valid argument form; whether a specific path renders is data, not API
  shape. Confirmation: `IMT-2`.
- **U3 — actor `TryOn` with a numeric appearance ID.**
  **Verdict:** Resolved. Blizzard passes numbers: `SetupPlayerForModelScene` loops over
  `itemModifiedAppearanceIDs` and calls `actor:TryOn(itemModifiedAppearanceID)`
  (`Interface/AddOns/Blizzard_SharedXML/SecureUtil.lua:127`). The `cstring` type in the actor doc
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:626`)
  is stale, not a constraint. Confirmation: `IMT-3`.
- **U4 — failure mode when unit identity is secret.**
  **Verdict:** Not answerable offline. The docs carry only the flag
  `RequiresDeclassifiedUnitIdentity`
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:449`,
  `Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICharacterModelBaseDocumentation.lua:242`)
  and do not define whether the call returns `false` or errors. Missing evidence: runtime
  behaviour for each unit token. Test: `IMT-4` probes `CanSetUnit` and `SetModelByUnit` for five
  tokens, to be run in the open world and inside an instance.
- **U5 — model calls in combat.**
  **Verdict:** Resolved, scoped to API-level restrictions. The only model call marked
  `HasRestrictions` is `SetUseGBuffer`
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleModelAPIDocumentation.lua:712`).
  No file that mentions `InCombatLockdown` also mentions a model widget, so no Blizzard model
  path is combat-gated. FPWeapons animates actors on combat swings
  (`FPWeapons/FPWeapons.lua:2032`), and its combat refusal applies to its own CVar write
  (`FPWeapons/FPWeapons.lua:2906`). Confirmation: `IMT-5`.
- **U6 — animation coverage and enumeration.**
  **Verdict:** Resolved for enumeration: no API lists a model's animations; queries are per ID
  (`HasAnimation` at `Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPICharacterModelBaseDocumentation.lua:82`,
  current animation at `Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:46`),
  and `SetAnimation` takes an ID
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameActorBaseDocumentation.lua:341`).
  Which IDs a given model accepts is per-model data. Sweep: `IMT-6` tries 19 IDs and reports the
  ones the model echoes back.
- **U7 — performance of several scenes and actors.**
  **Verdict:** Not answerable offline. No measurement exists in the source. Missing evidence:
  frame cost as actor count rises. Test: `IMT-7` builds 1, 4, 8 and 16 player actors and samples
  `GetFPS` for two seconds at each size.
- **U8 — composition with UI scale, strata and clipping.**
  **Verdict:** Not answerable offline. The controls exist
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameAPIModelSceneFrameDocumentation.lua:446`,
  `:567`) but composition is visual. Missing evidence: how the model honours parent alpha, view
  insets and layer order. Test: `IMT-8` sets each control and asks for a visual comparison
  against a known overlay.
- **U9 — `C_TransmogCollection.GetItemInfo` argument forms.**
  **Verdict:** Not answerable offline. The docs declare an `ItemInfo` argument and two returns
  (`Interface/AddOns/Blizzard_APIDocumentationGenerated/TransmogItemsDocumentation.lua:521`).
  FPWeapons passes a link or an item ID and reads the second return
  (`FPWeapons/FPWeapons.lua:1372`); no other call site exists in the source. Missing evidence:
  which forms this build accepts. Test: `IMT-9` calls it with a link, an item ID and a transmog
  info table, and prints the returns.
