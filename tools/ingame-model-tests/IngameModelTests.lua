local ADDON_NAME, ns = ...

-- Dev-only probes for docs/3D_MODEL_FRAMEWORK.md, section "Unknown".
-- Run with /imt <test>, /imt all, or /imt list. Each test prints IMT-<n> lines.
-- Nothing here is loaded by DingScare. Copy this folder to Interface/AddOns to use it.
--
-- Scenes belong to the test that made them: a test starts with Begin(), registers its scenes
-- through NewScene(), and ends with Finish(). /imt all runs the automatic tests in series, so
-- a slow model load in one test cannot be wiped by the next one.

IngameModelTests = IngameModelTests or {}
local T = IngameModelTests

local function out(fmt, ...)
	-- print, not chat: keeps the lines in the default chat frame and in chat logs
	print("|cff33ff99IMT|r " .. string.format(fmt, ...))
end

local currentContext

local function CleanupScenes(list)
	for _, frame in ipairs(list or {}) do
		pcall(frame.Hide, frame)
		pcall(frame.ClearScene, frame)
	end
end

local function Begin()
	if currentContext then
		CleanupScenes(currentContext.scenes)
	end
	currentContext = { scenes = {} }
	return currentContext
end

local function Finish(context, done)
	CleanupScenes(context.scenes)
	if currentContext == context then
		currentContext = nil
	end
	if done then
		done()
	end
end

local function NewScene(context, width, height)
	local frame = CreateFrame("ModelScene", nil, UIParent)
	frame:SetSize(width or 240, height or 240)
	frame:SetPoint("CENTER")
	frame:SetAlpha(0)
	frame:Show()
	context.scenes[#context.scenes + 1] = frame
	return frame
end

local function NewActor(scene, template)
	local ok, actor = pcall(scene.CreateActor, scene, nil, template or "ModelSceneActorTemplate")
	if not ok or not actor then
		return nil, tostring(actor)
	end
	pcall(actor.SetAlpha, actor, 0)
	return actor
end

-- Wait until the actor reports loaded, then run callback. Gives up after 5 seconds.
local function WhenLoaded(actor, callback, tries)
	tries = tries or 0
	local ok, loaded = pcall(actor.IsLoaded, actor)
	if ok and loaded then
		callback(true)
		return
	end
	if tries >= 20 then
		callback(false)
		return
	end
	C_Timer.After(0.25, function() WhenLoaded(actor, callback, tries + 1) end)
end

-- IMT-1: ModelScene:CreateActor argument shapes.
function T.CreateActorArity(done)
	local context = Begin()
	local scene = NewScene(context)
	local cases = {
		{ "no args", function() return scene:CreateActor() end },
		{ "nil name + template", function() return scene:CreateActor(nil, "ModelSceneActorTemplate") end },
		{ "name + template", function() return scene:CreateActor("IMT", "ModelSceneActorTemplate") end },
		{ "name only", function() return scene:CreateActor("IMT") end },
	}
	for _, case in ipairs(cases) do
		local ok, result = pcall(case[2])
		out("IMT-1 %-22s ok=%s result=%s", case[1], tostring(ok), tostring(result))
		if ok and result then
			pcall(result.SetAlpha, result, 0)
		end
	end
	out("IMT-1 done: which shapes return an actor")
	Finish(context, done)
end

-- IMT-2: SetModelByPath and FileAsset path handling.
function T.ModelByPath(done)
	local context = Begin()
	local scene = NewScene(context)
	local actor = NewActor(scene)
	if not actor then
		out("IMT-2 SKIP no actor")
		return Finish(context, done)
	end
	pcall(actor.SetModelByUnit, actor, "player", false, true)
	WhenLoaded(actor, function(loaded)
		out("IMT-2 loaded=%s", tostring(loaded))
		local okPath, path = pcall(actor.GetModelPath, actor)
		out("IMT-2 GetModelPath ok=%s path=%s", tostring(okPath), tostring(path))
		if C_UIFileAsset and path then
			local okKnown, known = pcall(C_UIFileAsset.IsKnownFile, path)
			out("IMT-2 IsKnownFile(path) ok=%s known=%s", tostring(okKnown), tostring(known))
			local okID, id = pcall(C_UIFileAsset.GetFileID, path)
			out("IMT-2 GetFileID(path) ok=%s id=%s", tostring(okID), tostring(id))
		end
		local okPathSet, result = pcall(actor.SetModelByPath, actor, path)
		out("IMT-2 SetModelByPath(path) ok=%s returned=%s", tostring(okPathSet), tostring(result))
		local okBogus, bogus = pcall(actor.SetModelByPath, actor, "Creature\\IMT\\IMT.m2")
		out("IMT-2 SetModelByPath(bogus) ok=%s returned=%s", tostring(okBogus), tostring(bogus))
		Finish(context, done)
	end)
end

-- IMT-3: actor TryOn with a numeric appearance ID.
function T.NumericTryOn(done)
	local context = Begin()
	local scene = NewScene(context)
	local actor = NewActor(scene)
	if not actor then
		out("IMT-3 SKIP no actor")
		return Finish(context, done)
	end
	pcall(actor.SetModelByUnit, actor, "player", false, true)
	WhenLoaded(actor, function()
		local okInfo, info = pcall(actor.GetItemTransmogInfo, actor, 16)
		out("IMT-3 GetItemTransmogInfo(16) ok=%s info=%s", tostring(okInfo), tostring(info))
		local id = okInfo and type(info) == "table" and info.appearanceID or nil
		if type(id) == "number" and id > 0 then
			local okTry, reason = pcall(actor.TryOn, actor, id, "MAINHANDSLOT")
			local success = Enum.ItemTryOnReason and reason == Enum.ItemTryOnReason.Success
			out("IMT-3 TryOn(number=%s) ok=%s reason=%s success=%s", tostring(id), tostring(okTry),
				tostring(reason), tostring(success))
		else
			out("IMT-3 no numeric appearanceID on the main hand")
		end
		local link = GetInventoryItemLink("player", 16)
		if link then
			local okTry, reason = pcall(actor.TryOn, actor, link, "MAINHANDSLOT")
			out("IMT-3 TryOn(link) ok=%s reason=%s", tostring(okTry), tostring(reason))
		end
		Finish(context, done)
	end)
end

-- IMT-4: unit identity and SetModelByUnit. Run in the open world and in an instance.
function T.Identity(done)
	local context = Begin()
	local scene = NewScene(context)
	local actor = NewActor(scene)
	if not actor then
		out("IMT-4 SKIP no actor")
		return Finish(context, done)
	end
	out("IMT-4 InCombatLockdown=%s", tostring(InCombatLockdown()))
	for _, token in ipairs({ "player", "target", "focus", "pet", "party1" }) do
		local okCan, can = pcall(actor.CanSetUnit, actor, token)
		local okSet, result = pcall(actor.SetModelByUnit, actor, token, false, true)
		out("IMT-4 %-7s CanSetUnit ok=%s can=%s | SetModelByUnit ok=%s result=%s",
			token, tostring(okCan), tostring(can), tostring(okSet), tostring(result))
	end
	out("IMT-4 run again with a target selected, then inside a dungeon or raid")
	Finish(context, done)
end

-- IMT-5: model calls in combat. /imt combat or /imt 5, then pull a mob.
local combatFrame

function T.Combat(done)
	local context = Begin()
	local scene = NewScene(context)
	local actor = NewActor(scene)
	if not actor then
		out("IMT-5 SKIP no actor")
		return Finish(context, done)
	end
	if combatFrame then
		combatFrame:UnregisterAllEvents()
	end
	combatFrame = CreateFrame("Frame")
	local function Probe(tag)
		local okUnit, unitResult = pcall(actor.SetModelByUnit, actor, "player", false, true)
		local okAnim, animResult = pcall(actor.SetAnimation, actor, 58, 0, 1)
		local okCam, camResult = pcall(scene.SetCameraPosition, scene, 0, 0, 0)
		local okView, viewResult = pcall(scene.SetViewInsets, scene, 0, 0, 0, 0)
		local okTry, tryResult = pcall(actor.TryOn, actor, "item:6948")
		out("IMT-5 %-8s lockdown=%s unit=%s/%s anim=%s/%s cam=%s/%s view=%s/%s tryon=%s/%s",
			tag, tostring(InCombatLockdown()),
			tostring(okUnit), tostring(unitResult), tostring(okAnim), tostring(animResult),
			tostring(okCam), tostring(camResult), tostring(okView), tostring(viewResult),
			tostring(okTry), tostring(tryResult))
	end
	combatFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
	combatFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
	combatFrame:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" then
			Probe("enter")
		else
			Probe("leave")
			combatFrame:UnregisterAllEvents()
			out("IMT-5 done: compare enter and leave lines")
			Finish(context, done)
		end
	end)
	out("IMT-5 armed: pull a mob, then let combat drop. Two probe lines will print.")
end

-- IMT-6: which animation IDs a loaded character model accepts.
function T.Animations(done)
	local context = Begin()
	local scene = NewScene(context)
	local actor = NewActor(scene)
	if not actor then
		out("IMT-6 SKIP no actor")
		return Finish(context, done)
	end
	pcall(actor.SetModelByUnit, actor, "player", false, true)
	WhenLoaded(actor, function()
		local ids = { 0, 58, 60, 69, 212, 650, 654, 890, 900, 904, 918, 922, 1040,
			1088, 1092, 1104, 1108, 1110, 1132 }
		local accepted = {}
		for _, id in ipairs(ids) do
			local ok, err = pcall(actor.SetAnimation, actor, id, 0, 1)
			local okGet, current = pcall(actor.GetAnimation, actor)
			if ok and okGet and current == id then
				accepted[#accepted + 1] = tostring(id)
			elseif not ok then
				out("IMT-6 id=%d error=%s", id, tostring(err))
			end
		end
		out("IMT-6 accepted=%s", table.concat(accepted, ","))
		out("IMT-6 empty list would mean GetAnimation does not echo the set value")
		Finish(context, done)
	end)
end

-- IMT-7: cost of many scene actors. Uses GetFPS, so close other heavy UI first.
function T.Performance(done)
	local context = Begin()
	local counts = { 1, 4, 8, 16 }
	local index = 1
	local function Step()
		if index > #counts then
			out("IMT-7 done")
			return Finish(context, done)
		end
		local count = counts[index]
		CleanupScenes(context.scenes)
		context.scenes = {}
		local scene = NewScene(context, 320, 320)
		for _ = 1, count do
			local actor = NewActor(scene, "ModelSceneActorTemplate")
			if actor then
				pcall(actor.SetModelByUnit, actor, "player", false, true)
				pcall(actor.SetAlpha, actor, 1)
			end
		end
		pcall(scene.Show, scene)
		pcall(scene.SetAlpha, scene, 1)
		-- let the models load and settle, then sample fps for two seconds
		C_Timer.After(2.5, function()
			local sampler = CreateFrame("Frame")
			local elapsed, frames, sum = 0, 0, 0
			sampler:SetScript("OnUpdate", function(self, delta)
				elapsed = elapsed + delta
				frames = frames + 1
				sum = sum + GetFPS()
				if elapsed >= 2 then
					self:SetScript("OnUpdate", nil)
					local average = frames > 0 and sum / frames or 0
					out("IMT-7 actors=%d fps~%.1f", count, average)
					index = index + 1
					Step()
				end
			end)
		end)
	end
	Step()
end

-- IMT-8: draw layer, view insets, alpha and parent-alpha composition. Needs your eyes.
-- Manual test: the scene stays up after the prints, until the next test or cleanup.
function T.Composition(done)
	local context = Begin()
	local parent = CreateFrame("Frame", nil, UIParent)
	parent:SetSize(360, 360)
	parent:SetPoint("CENTER")
	parent:SetAlpha(0.5)
	local scene = CreateFrame("ModelScene", nil, parent)
	scene:SetAllPoints(parent)
	context.scenes[#context.scenes + 1] = parent
	context.scenes[#context.scenes + 1] = scene
	local actor = NewActor(scene)
	if actor then
		pcall(actor.SetModelByUnit, actor, "player", false, true)
		pcall(actor.SetAlpha, actor, 1)
	end
	pcall(scene.SetViewInsets, scene, 0.15, 0.15, 0.15, 0.15)
	local texture = parent:CreateTexture(nil, "OVERLAY")
	texture:SetColorTexture(1, 0, 0, 0.35)
	texture:SetSize(120, 120)
	texture:SetPoint("CENTER", 0, 0)
	local okLayer, layer, sub = pcall(scene.GetDrawLayer, scene)
	out("IMT-8 initial layer ok=%s layer=%s sub=%s", tostring(okLayer), tostring(layer), tostring(sub))
	pcall(scene.SetDrawLayer, scene, "BACKGROUND")
	local okB, layerB = pcall(scene.GetDrawLayer, scene)
	out("IMT-8 after SetDrawLayer(BACKGROUND) ok=%s layer=%s", tostring(okB), tostring(layerB))
	pcall(scene.SetDrawLayer, scene, "HIGH")
	local okH, layerH = pcall(scene.GetDrawLayer, scene)
	out("IMT-8 after SetDrawLayer(HIGH) ok=%s layer=%s", tostring(okH), tostring(layerH))
	local okView, insets = pcall(scene.GetViewInsets, scene)
	out("IMT-8 GetViewInsets ok=%s insets=%s", tostring(okView), tostring(insets))
	pcall(scene.Show, scene)
	pcall(scene.SetAlpha, scene, 1)
	pcall(parent.Show, parent)
	out("IMT-8 look: does the model honour the 0.5 parent alpha, the insets crop, and the layer order against the red square?")
	-- no Finish here: the scene stays visible for the visual check
	if done then
		done()
	end
end

-- IMT-9: C_TransmogCollection.GetItemInfo argument forms seen in FPWeapons.
function T.GetItemInfo(done)
	local context = Begin()
	local link = GetInventoryItemLink("player", 16)
	local itemID = link and tonumber(link:match("item:(%d+)")) or nil
	local function Call(tag, value)
		local ok, a, b, c = pcall(C_TransmogCollection.GetItemInfo, value)
		out("IMT-9 %-12s ok=%s returns=%s", tag, tostring(ok),
			tostring(a) .. "," .. tostring(b) .. "," .. tostring(c))
	end
	if link then
		Call("link", link)
	end
	if itemID then
		Call("itemID", itemID)
	end
	local scene = NewScene(context)
	local actor = NewActor(scene)
	if not actor then
		out("IMT-9 SKIP no actor")
		return Finish(context, done)
	end
	pcall(actor.SetModelByUnit, actor, "player", false, true)
	WhenLoaded(actor, function()
		local okInfo, info = pcall(actor.GetItemTransmogInfo, actor, 16)
		out("IMT-9 actor info ok=%s info=%s", tostring(okInfo), tostring(info))
		if okInfo and type(info) == "table" then
			Call("ItemInfo", info)
		end
		out("IMT-9 compare which forms return a usable appearance ID")
		Finish(context, done)
	end)
end

-- dispatcher
local tests = {
	[1] = { "CreateActorArity", "CreateActor argument shapes" },
	[2] = { "ModelByPath", "SetModelByPath and FileAsset paths" },
	[3] = { "NumericTryOn", "actor TryOn with a numeric appearance ID" },
	[4] = { "Identity", "unit identity and SetModelByUnit (world and instance)" },
	[5] = { "Combat", "model calls in combat (pull a mob)" },
	[6] = { "Animations", "animation IDs a character model accepts" },
	[7] = { "Performance", "actor count against GetFPS" },
	[8] = { "Composition", "draw layer, insets, parent alpha (visual)" },
	[9] = { "GetItemInfo", "C_TransmogCollection.GetItemInfo forms" },
}

local AUTOMATIC = { 1, 2, 3, 6, 7, 9 }
local queue = {}

local function Run(number, done)
	local test = tests[number]
	if not test then
		out("no test %s", tostring(number))
		if done then
			done()
		end
		return
	end
	local finished = false
	local function FinishOnce()
		if finished then
			return
		end
		finished = true
		if done then
			done()
		end
	end
	out("running IMT-%d: %s", number, test[2])
	local ok, err = pcall(T[test[1]], FinishOnce)
	if not ok then
		out("IMT-%d ERROR %s", number, tostring(err))
		FinishOnce()
	end
end

local function RunNext()
	local number = table.remove(queue, 1)
	if number then
		Run(number, RunNext)
	else
		out("IMT all: finished")
	end
end

local function List()
	for number = 1, #tests do
		out("IMT-%d %s", number, tests[number][2])
	end
	out("usage: /imt <1-9> | /imt all | /imt combat")
end

SLASH_INGAMEMODELTESTS1 = "/imt"
SlashCmdList["INGAMEMODELTESTS"] = function(message)
	local command = tostring(message or ""):lower():match("^%s*(.-)%s*$")
	if command == "" or command == "list" then
		List()
		return
	end
	if command == "all" then
		if queue[1] then
			out("IMT all is already running; wait for the finished line")
			return
		end
		queue = {}
		for _, number in ipairs(AUTOMATIC) do
			queue[#queue + 1] = number
		end
		out("IMT all: running %d tests in series; manual tests left: /imt 4, /imt 5, /imt 8",
			#queue)
		RunNext()
		return
	end
	if command == "combat" then
		Run(5)
		return
	end
	Run(tonumber(command))
end
