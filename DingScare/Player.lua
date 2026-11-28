-- Player.lua
-- Scare frame, textures, flipbook animation, sound. See docs/DESIGN.md.

local ADDON_NAME, ns = ... -- luacheck: ignore 211
-- luacheck: read globals GetTime

local Config = ns.Config

local Player = {}
ns.Player = Player

-- One insecure frame, parented to WorldFrame so it survives Alt+Z.
-- The mouse is never enabled here, so clicks pass through.
local frame = CreateFrame("Frame", nil, WorldFrame)
frame:SetAllPoints(WorldFrame)
frame:SetFrameStrata(Config.STRATA)
frame:SetIgnoreParentScale(true)
frame:SetScale(UIParent:GetScale())
frame:Hide()

-- Static images use this texture.
local texture = frame:CreateTexture(nil, "ARTWORK")
texture:SetTexture(nil)

-- Flipbook sheets use their own texture and animation group.
local sheet = frame:CreateTexture(nil, "ARTWORK")
sheet:SetTexture(nil)
sheet:Hide()

local flipGroup = sheet:CreateAnimationGroup()
flipGroup:SetLooping("NONE")
local flip = flipGroup:CreateAnimation("FlipBook")

local soundHandle
local token = 0
local current
local run

-- Shake travel, as a fraction of the screen axis, and its angular rate.
local SHAKE_AMPLITUDE = 0.012
local SHAKE_SPEED = 42

local function clear()
	run = nil
	frame:SetScript("OnUpdate", nil)
	frame:SetAlpha(1)
	frame:Hide()
	flipGroup:Stop()
	texture:SetTexture(nil)
	texture:ClearAllPoints()
	texture:Hide()
	sheet:SetTexture(nil)
	sheet:ClearAllPoints()
	sheet:Hide()
	if soundHandle then
		StopSound(soundHandle)
		soundHandle = nil
	end
	current = nil
end

-- Screen fractions become anchors on the frame, which fills WorldFrame.
local function place(target, layout)
	local width = frame:GetWidth()
	local height = frame:GetHeight()
	target:ClearAllPoints()
	target:SetSize(layout.width * width, layout.height * height)
	target:SetPoint(
		"CENTER",
		frame,
		"CENTER",
		(layout.x - 0.5) * width,
		(0.5 - layout.y) * height
	)
end

local function applyCurrent()
	if not current then
		return
	end
	if current.asset.type == "flipbook" then
		place(sheet, current.layout)
	else
		place(texture, current.layout)
	end
end

-- Stops the current scare and clears the textures so the client can release them.
function Player.Stop()
	token = token + 1
	clear()
end

-- Loads the texture while the frame stays hidden.
function Player.Preload(asset)
	if not asset or not asset.texture then
		return
	end
	if asset.type == "flipbook" then
		sheet:SetTexture(asset.texture)
	else
		texture:SetTexture(asset.texture)
	end
end

-- Plays a sound file once, on the Master channel. Used by previews.
function Player.PlaySound(sound)
	if not sound then
		return
	end
	if soundHandle then
		StopSound(soundHandle)
		soundHandle = nil
	end
	local willPlay, handle = PlaySoundFile(sound, Config.SOUND_CHANNEL)
	if willPlay then
		soundHandle = handle
	end
end

local function playFlipbook(asset, duration)
	flip:SetFlipBookRows(asset.rows)
	flip:SetFlipBookColumns(asset.columns)
	flip:SetFlipBookFrames(asset.frames)
	flip:SetFlipBookFrameWidth(asset.frameWidth)
	flip:SetFlipBookFrameHeight(asset.frameHeight)
	flip:SetDuration(duration)
	-- The driver stops at pass count * duration. Repeating here keeps frame timing exact.
	flipGroup:SetLooping("REPEAT")
	flipGroup:Play()
end

-- One OnUpdate drives the fade curve, the shake offset, and pass restarts.
local function update()
	if not run then
		return
	end
	local elapsed = GetTime() - run.start
	if elapsed >= run.totalDuration then
		Player.Stop()
		return
	end

	local fadeDuration = math.min(run.fadeDuration, run.totalDuration)
	local alpha = run.opacity
	if fadeDuration > 0 then
		if run.fadeIn and elapsed < fadeDuration then
			alpha = alpha * (elapsed / fadeDuration)
		end
		if run.fadeOut and elapsed > run.totalDuration - fadeDuration then
			local remaining = run.totalDuration - elapsed
			alpha = math.min(alpha, run.opacity * (remaining / fadeDuration))
		end
	end
	frame:SetAlpha(alpha)

	if run.shake then
		local target = run.asset.type == "flipbook" and sheet or texture
		place(target, {
			x = run.layout.x + math.sin(elapsed * SHAKE_SPEED) * SHAKE_AMPLITUDE,
			y = run.layout.y + math.cos(elapsed * SHAKE_SPEED * 0.77) * SHAKE_AMPLITUDE,
			width = run.layout.width,
			height = run.layout.height,
		})
	end
end

function Player.Play(asset, layout, playback)
	Player.Stop()
	playback = playback or {}
	local duration = playback.duration or asset.duration or 1.5
	local loops = asset.type == "flipbook" and (playback.loops or 1) or 1

	current = { asset = asset, layout = layout }

	if asset.type == "flipbook" then
		place(sheet, layout)
		sheet:SetTexture(asset.texture)
		sheet:Show()
		texture:SetTexture(nil)
		texture:Hide()
		playFlipbook(asset, duration)
	else
		place(texture, layout)
		texture:SetTexture(asset.texture)
		texture:Show()
		sheet:SetTexture(nil)
		sheet:Hide()
	end

	if asset.sound then
		Player.PlaySound(asset.sound)
	end

	local opacity = playback.opacity or 1
	frame:SetAlpha(opacity)
	run = {
		asset = asset,
		layout = layout,
		start = GetTime(),
		duration = duration,
		totalDuration = playback.totalDuration or (duration * loops),
		opacity = opacity,
		fadeIn = playback.fadeIn == true,
		fadeOut = playback.fadeOut == true,
		fadeDuration = playback.fadeDuration or Config.DEFAULT_FADE,
		shake = playback.shake == true,
	}
	frame:SetScript("OnUpdate", update)
	frame:Show()
end

-- Re-places the running scare after a scale or resolution change.
local function rescale()
	frame:SetScale(UIParent:GetScale())
	applyCurrent()
end

frame:RegisterEvent("UI_SCALE_CHANGED")
frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
frame:SetScript("OnEvent", rescale)
