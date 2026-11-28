-- Core.lua
-- Events, SavedVariables, scheduling, Register(). See docs/DESIGN.md.

local ADDON_NAME, ns = ...

local Config = ns.Config
local Logic = ns.Logic
local Player = ns.Player

local Core = {}
ns.Core = Core

local registry = {}
local finaleID = nil
local history = {}
local pendingTimer = nil
local savedVariablesReady = false

-- SavedVariables.

local function ensureTable(parent, key)
	local value = parent[key]
	if type(value) ~= "table" then
		value = {}
		parent[key] = value
	end
	return value
end

local function applyDefaults(settings)
	for key, default in pairs(Config.DEFAULTS) do
		if settings[key] == nil then
			if type(default) == "table" then
				settings[key] = {}
			else
				settings[key] = default
			end
		end
	end
	if type(settings.disabledAssets) ~= "table" then
		settings.disabledAssets = {}
	end
	if type(settings.layouts) ~= "table" then
		settings.layouts = {}
	end
	if type(settings.durations) ~= "table" then
		settings.durations = {}
	end
	if type(settings.opacity) ~= "table" then
		settings.opacity = {}
	end
	if type(settings.loops) ~= "table" then
		settings.loops = {}
	end
	if type(settings.fades) ~= "table" then
		settings.fades = {}
	end
	if type(settings.effects) ~= "table" then
		settings.effects = {}
	end
	return settings
end

-- Runs every migration step above the stored version, then stamps the current one.
local function migrate(db)
	local from = tonumber(db.schemaVersion) or 0
	local target = Config.SCHEMA_VERSION
	for version = from + 1, target do
		local step = Config.MIGRATIONS[version]
		if step then
			step(db)
		end
	end
	db.schemaVersion = target
end

local function initSavedVariables()
	DingScareDB = type(DingScareDB) == "table" and DingScareDB or {}
	DingScareCharDB = type(DingScareCharDB) == "table" and DingScareCharDB or {}
	migrate(DingScareDB)
	migrate(DingScareCharDB)
	applyDefaults(ensureTable(DingScareDB, "settings"))
	applyDefaults(ensureTable(DingScareCharDB, "settings"))
	if type(DingScareCharDB.useCharacterSettings) ~= "boolean" then
		DingScareCharDB.useCharacterSettings = false
	end
	savedVariablesReady = true
end

-- Returns the active settings table, or nil before ADDON_LOADED.
function Core.GetSettings()
	if not savedVariablesReady then
		return nil
	end
	if DingScareCharDB.useCharacterSettings then
		return DingScareCharDB.settings
	end
	return DingScareDB.settings
end

-- Registry and public API.

local function chatError(message)
	print("|cffff5555DingScare:|r " .. message)
end

function Core.Register(def)
	local ok, reason = Logic.ValidateAsset(def, { maxDuration = Config.MAX_DURATION })
	if not ok then
		chatError(string.format("asset '%s' rejected: %s", tostring(def and def.id), reason))
		return false
	end
	if registry[def.id] then
		chatError(string.format("asset '%s' rejected: duplicate id", def.id))
		return false
	end
	registry[def.id] = def
	if ns.Options and ns.Options.Refresh then
		ns.Options.Refresh()
	end
	return true
end

function Core.SetFinale(id)
	if type(id) ~= "string" or not registry[id] then
		chatError(string.format("finale '%s' is not registered", tostring(id)))
		return false
	end
	finaleID = id
	return true
end

function Core.GetFinale()
	if not finaleID then
		return nil
	end
	return registry[finaleID]
end

-- Per-scare extras. All fall back to neutral values before SavedVariables load.

local function resolveAsset(assetOrId)
	if type(assetOrId) == "string" then
		return registry[assetOrId]
	end
	if type(assetOrId) == "table" then
		return assetOrId
	end
	return nil
end

function Core.GetOpacity(assetOrId)
	local asset = resolveAsset(assetOrId)
	local settings = Core.GetSettings()
	local stored = settings and asset and settings.opacity[asset.id] or nil
	return Logic.ResolveOpacity(stored)
end

function Core.SetOpacity(assetOrId, value)
	local settings = Core.GetSettings()
	local asset = resolveAsset(assetOrId)
	if not settings or not asset or type(value) ~= "number" then
		return nil
	end
	local resolved = Logic.ResolveOpacity(value)
	settings.opacity[asset.id] = resolved
	return resolved
end

function Core.GetLoops(assetOrId)
	local asset = resolveAsset(assetOrId)
	local settings = Core.GetSettings()
	local stored = settings and asset and settings.loops[asset.id] or nil
	return Logic.ResolveLoops(stored)
end

function Core.SetLoops(assetOrId, value)
	local settings = Core.GetSettings()
	local asset = resolveAsset(assetOrId)
	if not settings or not asset or type(value) ~= "number" then
		return nil
	end
	local resolved = Logic.ResolveLoops(value)
	settings.loops[asset.id] = resolved
	return resolved
end

function Core.GetFade(assetOrId)
	local asset = resolveAsset(assetOrId)
	local settings = Core.GetSettings()
	local stored = settings and asset and settings.fades[asset.id] or nil
	return Logic.ResolveFade(stored)
end

function Core.SetFade(assetOrId, fade)
	local settings = Core.GetSettings()
	local asset = resolveAsset(assetOrId)
	if not settings or not asset or type(fade) ~= "table" then
		return nil
	end
	local resolved = Logic.ResolveFade(fade)
	settings.fades[asset.id] = resolved
	return resolved
end

function Core.GetShake(assetOrId)
	local asset = resolveAsset(assetOrId)
	local settings = Core.GetSettings()
	local stored = settings and asset and settings.effects[asset.id] or nil
	return type(stored) == "table" and stored.shake == true
end

function Core.SetShake(assetOrId, enabled)
	local settings = Core.GetSettings()
	local asset = resolveAsset(assetOrId)
	if not settings or not asset then
		return false
	end
	settings.effects[asset.id] = { shake = enabled == true }
	return enabled == true
end

-- Everything the player needs for one run.
function Core.GetPlayback(assetOrId)
	local asset = resolveAsset(assetOrId)
	if not asset then
		return nil
	end
	local duration = Core.GetDuration(asset)
	local fade = Core.GetFade(asset)
	local isFlipbook = asset.type == "flipbook"
	local loops = isFlipbook and Core.GetLoops(asset) or 1
	return {
		duration = duration,
		loops = loops,
		totalDuration = Logic.PlaybackLength(duration, loops, isFlipbook),
		opacity = Core.GetOpacity(asset),
		fadeIn = fade.fadeIn,
		fadeOut = fade.fadeOut,
		fadeDuration = fade.duration,
		shake = Core.GetShake(asset),
	}
end

function Core.GetAssets()
	local list = {}
	for _, asset in pairs(registry) do
		list[#list + 1] = asset
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	return list
end

DingScare = DingScare or {}

-- The leading parameter takes the colon-call self and is unused.
function DingScare.Register(_, def)
	return Core.Register(def)
end

function DingScare.SetFinale(_, id)
	return Core.SetFinale(id)
end

function DingScare.GetAssets(_)
	return Core.GetAssets()
end

-- Geometry. Values are screen fractions, stored per asset id.

function Core.GetLayout(assetOrId)
	local asset = assetOrId
	if type(assetOrId) == "string" then
		asset = registry[assetOrId]
	end
	if type(asset) ~= "table" then
		return Logic.ClampLayout({})
	end
	local settings = Core.GetSettings()
	local override = settings and settings.layouts[asset.id] or nil
	return Logic.ResolveLayout(asset, override)
end

function Core.SetLayout(assetOrId, layout)
	local settings = Core.GetSettings()
	local asset = assetOrId
	if type(assetOrId) == "string" then
		asset = registry[assetOrId]
	end
	if not settings or type(asset) ~= "table" or type(layout) ~= "table" then
		return nil
	end
	local clamped = Logic.ClampLayout(layout)
	settings.layouts[asset.id] = clamped
	return clamped
end

-- Playback length. The saved override wins over the asset's own duration.
function Core.GetDuration(assetOrId)
	local asset = assetOrId
	if type(assetOrId) == "string" then
		asset = registry[assetOrId]
	end
	if type(asset) ~= "table" then
		return Logic.ResolveDuration(nil)
	end
	local settings = Core.GetSettings()
	local override = settings and settings.durations[asset.id] or nil
	return Logic.ResolveDuration(asset, override)
end

function Core.SetDuration(assetOrId, seconds)
	local settings = Core.GetSettings()
	local asset = assetOrId
	if type(assetOrId) == "string" then
		asset = registry[assetOrId]
	end
	if not settings or type(asset) ~= "table" or type(seconds) ~= "number" then
		return nil
	end
	local clamped = Logic.ResolveDuration(asset, seconds)
	settings.durations[asset.id] = clamped
	return clamped
end

-- Picking and playback.

local function currentPool(settings)
	return Logic.BuildPool(registry, settings.disabledAssets)
end

local function pickRandom(settings)
	local pool = currentPool(settings)
	if #pool == 0 then
		return nil
	end
	local asset = Logic.Pick(pool, history, settings.repeatDepth, math.random)
	if asset then
		Logic.PushHistory(history, asset.id, settings.repeatDepth)
	end
	return asset
end

local function stopPending()
	if pendingTimer then
		pendingTimer:Cancel()
		pendingTimer = nil
	end
end

local function play(asset)
	Player.Play(asset, Core.GetLayout(asset), Core.GetPlayback(asset))
end

local function schedule(asset)
	local settings = Core.GetSettings()
	if not settings then
		return
	end
	stopPending()
	Player.Stop()
	Player.Preload(asset)
	local delay = Logic.RandomDelay(settings.delayMin, settings.delayMax, math.random)
	pendingTimer = C_Timer.NewTimer(delay, function()
		pendingTimer = nil
		play(asset)
	end)
end

-- Plays one asset now, ignoring the delay and the enabled list. Used by the panel.
function Core.Preview(asset)
	if type(asset) ~= "table" then
		return false
	end
	stopPending()
	Player.Stop()
	play(asset)
	return true
end

-- Plays only the sound, at the loudness mastered into the file.
function Core.PreviewSound(asset)
	if type(asset) ~= "table" or not asset.sound then
		return false
	end
	Player.PlaySound(asset.sound)
	return true
end

-- Plays one registered asset by id, enabled or not.
function Core.PlayById(id)
	local asset = registry[id]
	if not asset then
		return false
	end
	stopPending()
	Player.Stop()
	play(asset)
	return true
end

-- Plays a random enabled scare now, with no delay. Used by /dingscare test.
-- Returns the asset it played, or nil when nothing is enabled.
function Core.TestRandom()
	local settings = Core.GetSettings()
	if not settings then
		return nil
	end
	local asset = pickRandom(settings)
	if not asset then
		return nil
	end
	stopPending()
	Player.Stop()
	play(asset)
	return asset
end

function Core.PlayFinale()
	local finale = Core.GetFinale()
	if not finale then
		return false
	end
	stopPending()
	Player.Stop()
	play(finale)
	return true
end

-- Level-up trigger.

local function isSecretValue(value)
	if type(issecretvalue) ~= "function" then
		return false
	end
	return issecretvalue(value) == true
end

local function resolveLevel(payloadLevel)
	if type(payloadLevel) == "number" and not isSecretValue(payloadLevel) then
		return payloadLevel
	end
	local fallback = UnitLevel("player")
	if type(fallback) == "number" and not isSecretValue(fallback) then
		return fallback
	end
	return nil
end

local function maxPlayerLevel()
	local getCap = GetMaxLevelForPlayerExpansion
	if type(getCap) ~= "function" then
		return nil
	end
	local ok, cap = pcall(getCap)
	if not ok or type(cap) ~= "number" or isSecretValue(cap) then
		return nil
	end
	return cap
end

local function runLevelUp(level)
	local settings = Core.GetSettings()
	if not settings or not settings.enabled then
		return
	end
	local resolvedLevel = resolveLevel(level)
	if not resolvedLevel then
		return
	end
	if Logic.IsFinale(resolvedLevel, maxPlayerLevel()) then
		local finale = Core.GetFinale()
		if finale then
			schedule(finale)
			return
		end
	end
	local asset = pickRandom(settings)
	if asset then
		schedule(asset)
	end
end

function Core.SimulateLevelUp(level)
	runLevelUp(level)
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_LEVEL_UP")
eventFrame:SetScript("OnEvent", function(_, event, ...)
	if event == "ADDON_LOADED" then
		local addonName = ...
		if addonName == ADDON_NAME then
			initSavedVariables()
		end
	elseif event == "PLAYER_LEVEL_UP" then
		runLevelUp(...)
	end
end)
