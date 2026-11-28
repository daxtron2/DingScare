-- Logic.lua
-- Pure functions: validation, pool, picker, delay, finale check, layout math.
-- No WoW API. See docs/DESIGN.md and docs/TASKS.md.

local ADDON_NAME, ns = ... -- luacheck: ignore 211

local Config = ns.Config

local Logic = {}
ns.Logic = Logic

local function isInteger(value)
	return type(value) == "number" and value > 0 and value % 1 == 0
end

local function extension(path)
	return string.match(path, "%.([%w]+)$")
end

local function endsWithAllowedExtension(path, allowed)
	local ext = extension(path)
	if ext == nil then
		return nil
	end
	return allowed[string.lower(ext)] == true
end

local function clamp(value, low, high)
	if value < low then
		return low
	end
	if value > high then
		return high
	end
	return value
end

-- Collects the scares that can be drawn, sorted by id.
-- assets may be a list or a map keyed by id.
function Logic.BuildPool(assets, disabled)
	local pool = {}
	for key, asset in pairs(assets) do
		local id = type(key) == "number" and asset.id or key
		if not asset.finaleOnly and not (disabled and disabled[id]) then
			pool[#pool + 1] = asset
		end
	end
	table.sort(pool, function(a, b)
		return a.id < b.id
	end)
	return pool
end

-- Picks one asset at random, avoiding the recent history window.
-- Pools no larger than the window keep only the last pick out.
function Logic.Pick(pool, history, depth, rng)
	local count = #pool
	if count == 0 then
		return nil
	end
	if count == 1 then
		return pool[1]
	end

	local window = depth or 0
	if window >= count then
		window = 1
	end

	local excluded = {}
	for i = math.max(1, #history - window + 1), #history do
		excluded[history[i]] = true
	end

	local candidates = {}
	for i = 1, count do
		if not excluded[pool[i].id] then
			candidates[#candidates + 1] = pool[i]
		end
	end
	if #candidates == 0 then
		candidates = pool
	end

	local index = math.floor(rng() * #candidates) + 1
	if index > #candidates then
		index = #candidates
	end
	if index < 1 then
		index = 1
	end
	return candidates[index]
end

-- Appends a pick and trims the history to the window. Always keeps one entry.
function Logic.PushHistory(history, id, depth)
	history[#history + 1] = id
	local keep = depth or 0
	if keep < 1 then
		keep = 1
	end
	while #history > keep do
		table.remove(history, 1)
	end
	return history
end

-- Uniform delay between min and max. Negative values clamp to 0.
function Logic.RandomDelay(minDelay, maxDelay, rng)
	local lo, hi = minDelay, maxDelay
	if hi < lo then
		lo, hi = hi, lo
	end
	if lo < 0 then
		lo = 0
	end
	if hi < 0 then
		hi = 0
	end
	if hi == lo then
		return lo
	end
	return lo + (hi - lo) * rng()
end

function Logic.IsFinale(level, cap)
	return cap ~= nil and cap > 0 and level == cap
end

local function validateSound(sound)
	if type(sound) == "string" then
		if sound == "" then
			return false, "sound path is empty"
		end
		if endsWithAllowedExtension(sound, Config.SOUND_EXTENSIONS) ~= true then
			return false, "sound must end in .ogg or .mp3"
		end
		return true
	end
	if type(sound) == "number" then
		if not isInteger(sound) then
			return false, "sound FileDataID must be a positive integer"
		end
		return true
	end
	return false, "sound is required"
end

local function validateTexture(texture)
	if type(texture) == "string" then
		if texture == "" then
			return false, "texture path is empty"
		end
		local allowed = endsWithAllowedExtension(texture, Config.TEXTURE_EXTENSIONS)
		if allowed == false then
			return false, "texture must end in .tga, .blp, .png, .jpg, or .jpeg"
		end
		return true
	end
	if type(texture) == "number" then
		if not isInteger(texture) then
			return false, "texture FileDataID must be a positive integer"
		end
		return true
	end
	return false, "texture is required"
end

local GEOMETRY_FIELDS = { "x", "y", "width", "height" }

-- Returns true, or false plus a reason string.
function Logic.ValidateAsset(def, limits)
	if type(def) ~= "table" then
		return false, "asset must be a table"
	end
	if type(def.id) ~= "string" or def.id == "" then
		return false, "missing or empty id"
	end
	local assetType = def.type
	if assetType ~= "image" and assetType ~= "flipbook" then
		return false, "type must be image or flipbook"
	end

	local soundOk, soundReason = validateSound(def.sound)
	if not soundOk then
		return false, soundReason
	end
	local textureOk, textureReason = validateTexture(def.texture)
	if not textureOk then
		return false, textureReason
	end

	if def.duration ~= nil then
		if type(def.duration) ~= "number" or def.duration <= 0 or def.duration > limits.maxDuration then
			return false, "duration must be greater than 0 and at most " .. tostring(limits.maxDuration)
		end
	end

	for _, field in ipairs(GEOMETRY_FIELDS) do
		local value = def[field]
		if value ~= nil then
			if type(value) ~= "number" then
				return false, field .. " must be a number"
			end
			if field == "x" or field == "y" then
				if value < 0 or value > 1 then
					return false, field .. " must be between 0 and 1"
				end
			elseif value <= 0 or value > Config.MAX_SIZE then
				return false, field .. " must be greater than 0 and at most " .. tostring(Config.MAX_SIZE)
			end
		end
	end

	if assetType == "flipbook" then
		for _, field in ipairs({ "rows", "columns", "frames", "frameWidth", "frameHeight" }) do
			if not isInteger(def[field]) then
				return false, "flipbook needs a positive integer " .. field
			end
		end
		if def.frames > def.rows * def.columns then
			return false, "flipbook frames exceed rows times columns"
		end
	end

	return true
end

-- Clamps one layout to legal screen fractions. Returns a new table.
function Logic.ClampLayout(layout)
	return {
		x = clamp(layout.x or Config.DEFAULT_LAYOUT.x, 0, 1),
		y = clamp(layout.y or Config.DEFAULT_LAYOUT.y, 0, 1),
		width = clamp(layout.width or Config.DEFAULT_LAYOUT.width, Config.MIN_SIZE, Config.MAX_SIZE),
		height = clamp(layout.height or Config.DEFAULT_LAYOUT.height, Config.MIN_SIZE, Config.MAX_SIZE),
	}
end

-- Merges an asset's own geometry and its saved override. Returns a new table.
function Logic.ResolveLayout(def, override)
	local merged = {
		x = def.x or Config.DEFAULT_LAYOUT.x,
		y = def.y or Config.DEFAULT_LAYOUT.y,
		width = def.width or Config.DEFAULT_LAYOUT.width,
		height = def.height or Config.DEFAULT_LAYOUT.height,
	}
	if override then
		merged.x = override.x or merged.x
		merged.y = override.y or merged.y
		merged.width = override.width or merged.width
		merged.height = override.height or merged.height
	end
	return Logic.ClampLayout(merged)
end

-- Moves a layout by a pixel delta. Returns a new table.
function Logic.DragLayout(start, dxPixels, dyPixels, frameWidth, frameHeight)
	local layout = Logic.ClampLayout(start)
	if frameWidth <= 0 or frameHeight <= 0 then
		return layout
	end
	layout.x = clamp(layout.x + dxPixels / frameWidth, 0, 1)
	layout.y = clamp(layout.y + dyPixels / frameHeight, 0, 1)
	return layout
end

-- Playback length for one scare: saved override, then the asset's own value.
function Logic.ResolveDuration(def, override)
	local value
	if type(override) == "number" then
		value = override
	elseif type(def) == "table" and type(def.duration) == "number" then
		value = def.duration
	else
		value = Config.DEFAULT_DURATION
	end
	return clamp(value, Config.MIN_DURATION, Config.MAX_DURATION)
end

-- Milliseconds each frame is shown, for a flipbook.
function Logic.FrameTimeMs(duration, frames)
	if type(duration) ~= "number" or type(frames) ~= "number" or frames <= 0 then
		return 0
	end
	return duration * 1000 / frames
end

-- Total flipbook duration for a per-frame time in milliseconds.
function Logic.DurationFromFrameTime(ms, frames)
	if type(ms) ~= "number" or type(frames) ~= "number" or frames <= 0 then
		return Config.DEFAULT_DURATION
	end
	return clamp(ms / 1000 * frames, Config.MIN_DURATION, Config.MAX_DURATION)
end

-- Slider position 0-1 for a frame time. Squared so 10-100 ms gets most of the travel.
function Logic.FrameTimeToSlider(ms, minMs, maxMs)
	if maxMs <= minMs then
		return 0
	end
	return math.sqrt(clamp((ms - minMs) / (maxMs - minMs), 0, 1))
end

-- Opacity for one scare. Falls back to fully opaque.
function Logic.ResolveOpacity(value)
	if type(value) ~= "number" then
		return 1
	end
	return clamp(value, Config.MIN_OPACITY, 1)
end

-- Flipbook passes. Rounded, at least one, at most the configured maximum.
function Logic.ResolveLoops(value)
	if type(value) ~= "number" then
		return 1
	end
	return math.floor(clamp(value + 0.5, 1, Config.MAX_LOOPS))
end

-- Fade settings for one scare. Missing fields fall back to off.
function Logic.ResolveFade(override)
	local fadeIn = type(override) == "table" and override.fadeIn == true
	local fadeOut = type(override) == "table" and override.fadeOut == true
	local duration = Config.DEFAULT_FADE
	if type(override) == "table" and type(override.duration) == "number" then
		duration = clamp(override.duration, Config.MIN_FADE, Config.MAX_FADE)
	end
	return { fadeIn = fadeIn, fadeOut = fadeOut, duration = duration }
end

-- Seconds one playback lasts. Flipbook passes repeat the one-pass duration.
function Logic.PlaybackLength(duration, loops, isFlipbook)
	local value = duration or Config.DEFAULT_DURATION
	if not isFlipbook then
		return value
	end
	return value * Logic.ResolveLoops(loops)
end

-- Frame time in milliseconds for a slider position 0-1.
function Logic.SliderToFrameTime(position, minMs, maxMs)
	local t = clamp(position, 0, 1)
	return minMs + (maxMs - minMs) * t * t
end

-- Resizes from one corner while the opposite corner stays put.
-- outX/outY are outward pixel deltas (positive grows). signX/signY name the dragged corner.
function Logic.ResizeFromCorner(start, outX, outY, frameWidth, frameHeight, signX, signY)
	local layout = Logic.ClampLayout(start)
	if frameWidth <= 0 or frameHeight <= 0 then
		return layout
	end
	local width = clamp(layout.width + outX / frameWidth, Config.MIN_SIZE, Config.MAX_SIZE)
	local height = clamp(layout.height + outY / frameHeight, Config.MIN_SIZE, Config.MAX_SIZE)
	local deltaWidth = width - layout.width
	local deltaHeight = height - layout.height
	layout.width = width
	layout.height = height
	-- Moving one edge by d shifts the center by d/2 toward that edge.
	-- The center stays on screen, so a pinned corner holds only while the width or height
	-- stays within twice the pinned edge's distance from the nearest screen edge.
	layout.x = clamp(layout.x + signX * deltaWidth / 2, 0, 1)
	layout.y = clamp(layout.y + signY * deltaHeight / 2, 0, 1)
	return layout
end
