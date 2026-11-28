-- Config.lua
-- Constants and SavedVariables defaults.
-- Scares are independent assets. There are no tiers.

local ADDON_NAME, ns = ...

local Config = {}
ns.Config = Config

Config.ADDON_NAME = ADDON_NAME
Config.SCHEMA_VERSION = 2

-- Longest allowed asset duration in seconds.
Config.MAX_DURATION = 10

-- Shortest allowed duration, and the fallback when nothing sets one.
Config.MIN_DURATION = 0.1
Config.DEFAULT_DURATION = 1.5

-- Smallest editable width or height, as a fraction of the screen.
Config.MIN_SIZE = 0.05

-- Largest editable width or height, as a fraction of the screen.
-- Twice the screen lets a portrait frame fill the width and crop at the top and bottom.
Config.MAX_SIZE = 2

-- Per-scare extras: opacity, flipbook passes, fades, and procedural shake.
Config.MIN_OPACITY = 0.05
Config.MAX_LOOPS = 10
Config.MIN_FADE = 0.05
Config.MAX_FADE = 2
Config.DEFAULT_FADE = 0.3

-- Geometry defaults for an asset that sets none. All values are screen fractions.
-- x and y are the center. width and height are fractions of the screen axes.
Config.DEFAULT_LAYOUT = { x = 0.5, y = 0.5, width = 0.4, height = 0.4 }

-- Sound channel for every scare. Never change this to a channel the user may have muted.
Config.SOUND_CHANNEL = "Master"

-- Frame strata for the scare frame.
Config.STRATA = "FULLSCREEN_DIALOG"

-- Allowed file extensions. Lowercase.
Config.TEXTURE_EXTENSIONS = { tga = true, blp = true, png = true, jpg = true, jpeg = true }
Config.SOUND_EXTENSIONS = { ogg = true, mp3 = true }

-- Migration steps, keyed by the schema version that introduces them.
-- Core runs every step above the stored version. See Core.lua.
Config.MIGRATIONS = {
	-- Version 2 replaced the tier model. Asset ids changed, so per-asset state resets.
	[2] = function(db)
		local settings = db.settings
		if type(settings) == "table" then
			settings.disabledAssets = {}
			settings.layouts = {}
		end
	end,
}

-- SavedVariables defaults. Core fills missing keys from this table.
Config.DEFAULTS = {
	enabled = true,
	delayMin = 0.3,
	delayMax = 1.0,
	repeatDepth = 2,
	disabledAssets = {}, -- [assetID] = true
	layouts = {},        -- [assetID] = { x, y, width, height }
	durations = {},      -- [assetID] = seconds
	opacity = {},        -- [assetID] = 0.05..1
	loops = {},          -- [assetID] = 1..Config.MAX_LOOPS. Flipbook passes only.
	fades = {},          -- [assetID] = { fadeIn = bool, fadeOut = bool, duration = seconds }
	effects = {},        -- [assetID] = { shake = bool }
}
