-- Options.lua
-- Scare list, on-screen editor, and slash commands. See docs/DESIGN.md.

local ADDON_NAME, ns = ...

-- luacheck: read globals GameFontNormal GameFontHighlightSmall GetCursorPosition ScrollUtil GameTooltip

local Config = ns.Config
local Logic = ns.Logic
local Core = ns.Core

local Options = {}
ns.Options = Options

-- The settings canvas is narrower and shorter than the screen. Keep everything
-- inside this box so no control lands outside the panel.
local PANEL_WIDTH = 620
local PANEL_HEIGHT = 500
local CONTENT_WIDTH = 560
local CONTENT_HEIGHT = 350
local LIST_WIDTH = 520
local ROW_HEIGHT = 30
local HANDLE_SIZE = 14
local SLIDER_WIDTH = 186

local HELP = {
	"DingScare commands:",
	"  /dingscare test - play a random enabled scare and show it in the panel",
	"  /dingscare finale - play the finale",
	"  /dingscare sim <level> - run the level-up path",
	"  /dingscare options - open the options panel",
}

local panel
local refreshPanel
local refreshFrame
local pendingRefresh = false
local category
local listScroll
local scrollChild
local scrollBar
local rows = {}
local rowIndex = {}
local highlightedID
local assetCountLabel
local enableCheck
local characterCheck
local delayMinRow
local delayMaxRow
local depthRow
local listSection
local updatingSliders = false

local overlay
local overlayImage
local overlaySheet
local overlayGroup
local overlayFlip
local editorSection
local editorLabel
local xRow
local yRow
local widthRow
local heightRow
local durationRow
local opacityRow
local loopsRow
local fadeDurationRow
local fadeInCheck
local fadeOutCheck
local shakeCheck
local editingID
local editingLayout
local editingDuration
local editingFrames
local editingIsFlipbook = false
local editingMinMs = 10
local editingMaxMs = 1000
local dragActive = false
local dragMode
local dragSignX = 1
local dragSignY = 1
local dragStartLayout
local dragStartX
local dragStartY

local function currentSettings()
	return Core.GetSettings()
end

local function printHelp()
	for _, line in ipairs(HELP) do
		print(line)
	end
end

local function parseLevel(argument)
	local level = tonumber(argument)
	if not level or level % 1 ~= 0 or level < 1 then
		return nil
	end
	return level
end

local function createLabel(parent, fontObject, text)
	local label = parent:CreateFontString(nil, "ARTWORK")
	label:SetFontObject(fontObject)
	label:SetText(text)
	return label
end

local function createButton(parent, text, width, onClick)
	local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	button:SetSize(width, 22)
	button:SetText(text)
	button:SetScript("OnClick", onClick)
	return button
end

local function createCheckbox(parent, text, onClick)
	local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	check:SetSize(24, 24)
	check.Text:SetText(text)
	check:SetScript("OnClick", onClick)
	return check
end

local function attachTooltip(frame, title, text)
	frame:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(title)
		GameTooltip:AddLine(text, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	frame:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
end

local function attachRowTooltip(row, text)
	attachTooltip(row.slider, row.label:GetText(), text)
	attachTooltip(row.field, row.label:GetText(), text)
end

local function createSlider(parent, minValue, maxValue, step)
	local slider = CreateFrame("Slider", nil, parent, "PropertySliderTemplate")
	slider:SetOrientation("HORIZONTAL")
	slider:SetSize(SLIDER_WIDTH, 16)
	slider:SetMinMaxValues(minValue, maxValue)
	slider:SetValueStep(step)
	slider:SetObeyStepOnDrag(true)
	slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
	return slider
end

-- A labelled slider with a click-to-type number field instead of a readout.
local function createSliderRow(parent, labelText, minValue, maxValue, step, format, onValue)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(SLIDER_WIDTH + 4, 52)

	local label = createLabel(row, GameFontNormal, labelText)
	label:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
	label:SetJustifyH("LEFT")

	local slider = createSlider(row, minValue, maxValue, step)
	slider:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -30)

	local function displayValue(position)
		if row.fromSlider then
			return row.fromSlider(position)
		end
		return position
	end

	local function sliderValue(display)
		if row.toSlider then
			return row.toSlider(display)
		end
		return display
	end

	local function refresh()
		local fmt = row.format
		local value = displayValue(slider:GetValue())
		local text
		if type(fmt) == "function" then
			text = fmt(value)
		else
			text = string.format(fmt, value)
		end
		row.field:SetText(text)
	end

	local function commit(text)
		if updatingSliders then
			return
		end
		if text == nil then
			refresh()
			return
		end
		local value = tonumber(text)
		if not value then
			refresh()
			return
		end
		if row.fromSlider then
			updatingSliders = true
			slider:SetValue(sliderValue(value))
			updatingSliders = false
			onValue(displayValue(slider:GetValue()))
			refresh()
			return
		end
		value = math.floor((value / row.step) + 0.5) * row.step
		-- Kill float dust so 0.1 steps compare and display cleanly.
		value = tonumber(string.format("%.4f", value))
		updatingSliders = true
		slider:SetValue(value)
		updatingSliders = false
		onValue(slider:GetValue())
		refresh()
	end

	local field = CreateFrame("EditBox", nil, row)
	field:SetSize(64, 20)
	field:SetAutoFocus(false)
	field:SetFontObject(GameFontHighlightSmall)
	field:SetTextColor(1, 1, 1)
	field:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)

	local fieldBackground = field:CreateTexture(nil, "BACKGROUND")
	fieldBackground:SetAllPoints(field)
	fieldBackground:SetColorTexture(0, 0, 0, 0.35)

	local cancelling = false

	field:SetScript("OnEditFocusGained", function()
		fieldBackground:SetColorTexture(0.2, 0.35, 0.6, 0.55)
	end)
	field:SetScript("OnEditFocusLost", function(self)
		fieldBackground:SetColorTexture(0, 0, 0, 0.35)
		if cancelling then
			return
		end
		commit(self:GetText())
	end)
	field:SetScript("OnEnterPressed", function(self)
		commit(self:GetText())
		self:ClearFocus()
	end)
	field:SetScript("OnEscapePressed", function(self)
		-- Restore the stored value first: ClearFocus fires OnEditFocusLost.
		local fmt = row.format
		local value = displayValue(slider:GetValue())
		if type(fmt) == "function" then
			self:SetText(fmt(value))
		else
			self:SetText(string.format(fmt, value))
		end
		cancelling = true
		self:ClearFocus()
		cancelling = false
	end)

	slider:SetScript("OnValueChanged", function(_, value)
		if updatingSliders then
			return
		end
		onValue(displayValue(value))
		refresh()
	end)

	row.slider = slider
	row.field = field
	row.refresh = refresh
	row.label = label
	row.format = format
	row.step = step
	return row
end

-- Editor overlay.

local function applyOverlay(layout)
	if not overlay then
		return
	end
	local worldWidth = WorldFrame:GetWidth()
	local worldHeight = WorldFrame:GetHeight()
	overlay:ClearAllPoints()
	overlay:SetSize(layout.width * worldWidth, layout.height * worldHeight)
	overlay:SetPoint(
		"CENTER",
		WorldFrame,
		"CENTER",
		(layout.x - 0.5) * worldWidth,
		(0.5 - layout.y) * worldHeight
	)
end

local function persistLayout()
	if editingID and editingLayout then
		Core.SetLayout(editingID, editingLayout)
	end
end

local function syncEditorFields()
	if not editingLayout or not xRow then
		return
	end
	updatingSliders = true
	xRow.slider:SetValue(editingLayout.x)
	yRow.slider:SetValue(editingLayout.y)
	widthRow.slider:SetValue(editingLayout.width)
	heightRow.slider:SetValue(editingLayout.height)
	updatingSliders = false
	xRow.refresh()
	yRow.refresh()
	widthRow.refresh()
	heightRow.refresh()
	if durationRow and editingDuration then
		local display = editingDuration
		if editingIsFlipbook and editingFrames then
			local ms = Logic.FrameTimeMs(editingDuration, editingFrames)
			display = Logic.FrameTimeToSlider(ms, editingMinMs, editingMaxMs)
		end
		updatingSliders = true
		durationRow.slider:SetValue(display)
		updatingSliders = false
		durationRow.refresh()
	end
end

local function setEditingLayout(layout, persist)
	editingLayout = Logic.ClampLayout(layout)
	applyOverlay(editingLayout)
	syncEditorFields()
	if persist then
		persistLayout()
	end
end

local function syncPerScareFields()
	if not editingID or not opacityRow then
		return
	end
	local fade = Core.GetFade(editingID)
	updatingSliders = true
	opacityRow.slider:SetValue(Core.GetOpacity(editingID))
	loopsRow.slider:SetValue(Core.GetLoops(editingID))
	fadeDurationRow.slider:SetValue(fade.duration)
	updatingSliders = false
	opacityRow.refresh()
	loopsRow.refresh()
	fadeDurationRow.refresh()
	fadeInCheck:SetChecked(fade.fadeIn)
	fadeOutCheck:SetChecked(fade.fadeOut)
	shakeCheck:SetChecked(Core.GetShake(editingID))
	loopsRow:SetShown(editingIsFlipbook)
end

local function onDragUpdate()
	if not dragActive or not dragStartLayout then
		return
	end
	local cursorX, cursorY = GetCursorPosition()
	local scale = overlay:GetEffectiveScale()
	local deltaX = cursorX / scale - dragStartX
	local deltaY = cursorY / scale - dragStartY
	local worldWidth = WorldFrame:GetWidth()
	local worldHeight = WorldFrame:GetHeight()
	local nextLayout
	if dragMode == "move" then
		-- Cursor up is positive, screen fractions count down from the top.
		nextLayout = Logic.DragLayout(dragStartLayout, deltaX, -deltaY, worldWidth, worldHeight)
	else
		-- Each corner grows outward and pins the opposite corner.
		nextLayout = Logic.ResizeFromCorner(
			dragStartLayout,
			deltaX * dragSignX,
			-deltaY * dragSignY,
			worldWidth,
			worldHeight,
			dragSignX,
			dragSignY
		)
	end
	setEditingLayout(nextLayout, false)
end

local function endDrag()
	if not dragActive then
		return
	end
	dragActive = false
	dragMode = nil
	dragStartLayout = nil
	if overlay then
		overlay:SetScript("OnUpdate", nil)
	end
	persistLayout()
end

local function beginDrag(mode, signX, signY)
	if not editingLayout or not overlay then
		return
	end
	dragActive = true
	dragMode = mode
	dragSignX = signX or 1
	dragSignY = signY or 1
	dragStartLayout = {
		x = editingLayout.x,
		y = editingLayout.y,
		width = editingLayout.width,
		height = editingLayout.height,
	}
	local cursorX, cursorY = GetCursorPosition()
	local scale = overlay:GetEffectiveScale()
	dragStartX, dragStartY = cursorX / scale, cursorY / scale
	overlay:SetScript("OnUpdate", onDragUpdate)
end

local function createHandle(point, signX, signY)
	local handle = CreateFrame("Button", nil, overlay)
	handle:SetSize(HANDLE_SIZE, HANDLE_SIZE)
	handle:SetPoint(point, overlay, point, 0, 0)
	handle.signX = signX
	handle.signY = signY
	local fill = handle:CreateTexture(nil, "OVERLAY")
	fill:SetAllPoints(handle)
	fill:SetColorTexture(1, 0.82, 0.2, 0.9)
	handle:SetScript("OnMouseDown", function()
		beginDrag("resize", signX, signY)
	end)
	handle:SetScript("OnMouseUp", endDrag)
	return handle
end

local function createOverlay()
	overlay = CreateFrame("Frame", nil, WorldFrame)
	overlay:SetFrameStrata(Config.STRATA)
	overlay:SetIgnoreParentScale(true)
	overlay:SetScale(UIParent:GetScale())
	overlay:EnableMouse(true)
	overlay:Hide()

	local backdrop = overlay:CreateTexture(nil, "BACKGROUND")
	backdrop:SetAllPoints(overlay)
	backdrop:SetColorTexture(1, 1, 1, 0.06)

	overlayImage = overlay:CreateTexture(nil, "ARTWORK")
	overlayImage:SetAllPoints(overlay)
	overlayImage:Hide()

	-- The sheet gets its own texture and group, like Player does, so a stopped
	-- FlipBook can never leave a still image windowed to a frame region.
	overlaySheet = overlay:CreateTexture(nil, "ARTWORK")
	overlaySheet:SetAllPoints(overlay)
	overlaySheet:Hide()

	overlayGroup = overlaySheet:CreateAnimationGroup()
	overlayGroup:SetLooping("REPEAT")
	overlayFlip = overlayGroup:CreateAnimation("FlipBook")

	overlay:SetScript("OnMouseDown", function()
		beginDrag("move", 1, 1)
	end)
	overlay:SetScript("OnMouseUp", endDrag)

	createHandle("TOPLEFT", -1, -1)
	createHandle("TOPRIGHT", 1, -1)
	createHandle("BOTTOMLEFT", -1, 1)
	createHandle("BOTTOMRIGHT", 1, 1)
end

local function showEditorImage(asset)
	overlayGroup:Stop()
	if asset.type == "flipbook" then
		overlaySheet:SetTexture(asset.texture)
		overlaySheet:Show()
		overlayImage:SetTexture(nil)
		overlayImage:Hide()
		overlayFlip:SetFlipBookRows(asset.rows)
		overlayFlip:SetFlipBookColumns(asset.columns)
		overlayFlip:SetFlipBookFrames(asset.frames)
		overlayFlip:SetFlipBookFrameWidth(asset.frameWidth)
		overlayFlip:SetFlipBookFrameHeight(asset.frameHeight)
		overlayFlip:SetDuration(editingDuration or asset.duration or 1.5)
		overlayGroup:Play()
	else
		overlayImage:SetTexture(asset.texture)
		overlayImage:Show()
		overlaySheet:SetTexture(nil)
		overlaySheet:Hide()
	end
end

local function refreshOverlayDuration()
	if not editingDuration or not overlayFlip then
		return
	end
	if not editingIsFlipbook then
		return
	end
	overlayFlip:SetDuration(editingDuration)
	if overlayGroup and overlayGroup:IsPlaying() then
		overlayGroup:Stop()
		overlayGroup:Play()
	end
end

local function configureDurationRow()
	if not durationRow then
		return
	end
	-- Changing the range can clamp the current value and fire OnValueChanged.
	updatingSliders = true
	if editingIsFlipbook and editingFrames then
		editingMinMs = 10
		editingMaxMs = math.min(1000, math.max(20, math.floor(Config.MAX_DURATION * 1000 / editingFrames)))
		durationRow.label:SetText("Frame time")
		durationRow.format = "%.0f ms"
		durationRow.toSlider = function(ms)
			return Logic.FrameTimeToSlider(ms, editingMinMs, editingMaxMs)
		end
		durationRow.fromSlider = function(position)
			return Logic.SliderToFrameTime(position, editingMinMs, editingMaxMs)
		end
		durationRow.slider:SetMinMaxValues(0, 1)
		durationRow.slider:SetValueStep(0.001)
	else
		durationRow.label:SetText("Duration")
		durationRow.format = "%.2f s"
		durationRow.step = 0.05
		durationRow.toSlider = nil
		durationRow.fromSlider = nil
		durationRow.slider:SetMinMaxValues(Config.MIN_DURATION, Config.MAX_DURATION)
		durationRow.slider:SetValueStep(0.05)
	end
	updatingSliders = false
end

local function startEditing(asset)
	if not overlay then
		createOverlay()
	end
	editingID = asset.id
	editingLayout = Core.GetLayout(asset.id)
	editingDuration = Core.GetDuration(asset.id)
	editingFrames = asset.type == "flipbook" and asset.frames or nil
	editingIsFlipbook = editingFrames ~= nil
	configureDurationRow()
	showEditorImage(asset)
	applyOverlay(editingLayout)
	syncEditorFields()
	syncPerScareFields()
	editorLabel:SetText(asset.id)
	listSection:Hide()
	editorSection:Show()
	overlay:Show()
end

local function stopEditing()
	endDrag()
	if overlayGroup then
		overlayGroup:Stop()
	end
	if overlayImage then
		overlayImage:SetTexture(nil)
		overlayImage:Hide()
	end
	if overlaySheet then
		overlaySheet:SetTexture(nil)
		overlaySheet:Hide()
	end
	editingID = nil
	editingLayout = nil
	editingDuration = nil
	editingFrames = nil
	editingIsFlipbook = false
	if overlay then
		overlay:Hide()
	end
	if editorSection then
		editorSection:Hide()
	end
	if listSection then
		listSection:Show()
	end
end

-- Scare list.

local function applyHighlight()
	for id, row in pairs(rows) do
		row.highlight:SetShown(id == highlightedID)
	end
end

local function createScareRow(asset, index)
	local row = CreateFrame("Frame", nil, scrollChild)
	row:SetSize(LIST_WIDTH - 20, ROW_HEIGHT)
	row:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, -((index - 1) * ROW_HEIGHT))

	local highlight = row:CreateTexture(nil, "BACKGROUND")
	highlight:SetAllPoints(row)
	highlight:SetColorTexture(1.0, 0.82, 0.2, 0.18)
	highlight:Hide()

	local check = createCheckbox(row, "", function(self)
		local settings = currentSettings()
		if not settings then
			return
		end
		if self:GetChecked() then
			settings.disabledAssets[asset.id] = nil
		else
			settings.disabledAssets[asset.id] = true
		end
	end)
	check:SetPoint("LEFT", row, "LEFT", 0, 0)

	local settings = currentSettings()
	check:SetChecked(settings ~= nil and not settings.disabledAssets[asset.id])
	attachTooltip(check, "Scare enabled", "Include this scare in random level-up picks and in /dingscare test.")

	local displayID = asset.id
	if #displayID > 24 then
		displayID = displayID:sub(1, 21) .. "..."
	end
	local label = createLabel(row, GameFontNormal, string.format("%s  (%s)", displayID, asset.type))
	label:SetPoint("LEFT", check, "RIGHT", 6, 0)
	label:SetWidth(230)
	label:SetJustifyH("LEFT")
	label:SetWordWrap(false)

	local edit = createButton(row, "Edit", 50, function()
		if editingID == asset.id then
			stopEditing()
		else
			startEditing(asset)
		end
	end)
	edit:SetPoint("RIGHT", row, "RIGHT", -196, 0)
	attachTooltip(edit, "Edit", "Open the on-screen editor for position, size, timing, opacity, fades, and shake.")

	local preview = createButton(row, "Preview", 66, function()
		Core.Preview(asset)
	end)
	preview:SetPoint("RIGHT", row, "RIGHT", -124, 0)
	attachTooltip(preview, "Preview", "Play this scare now with its sound.")

	local listen = createButton(row, "Listen", 58, function()
		Core.PreviewSound(asset)
	end)
	listen:SetPoint("RIGHT", row, "RIGHT", -58, 0)
	attachTooltip(listen, "Listen", "Play only this scare's sound at the volume mastered into the file.")

	row.highlight = highlight
	row.check = check
	row.assetID = asset.id
	return row
end

-- ScrollUtil owns the range, thumb, and wheel; we only hide the bar when the list fits.
local function syncScrollBar()
	if not listScroll or not scrollBar then
		return
	end
	scrollBar:SetShown(listScroll:GetVerticalScrollRange() > 0)
end

local function rebuildRows()
	for _, row in pairs(rows) do
		row:Hide()
	end
	rows = {}
	rowIndex = {}
	if not scrollChild then
		return
	end
	local assets = Core.GetAssets()
	for index, asset in ipairs(assets) do
		rows[asset.id] = createScareRow(asset, index)
		rowIndex[asset.id] = index
	end
	scrollChild:SetSize(LIST_WIDTH - 20, math.max(1, #assets * ROW_HEIGHT))
	syncScrollBar()
	applyHighlight()
	if assetCountLabel then
		assetCountLabel:SetText(string.format("Scares (%d)", #assets))
	end
end

refreshPanel = function()
	local settings = currentSettings()
	if not settings then
		-- The client can show the panel before ADDON_LOADED initialises the DB.
		pendingRefresh = true
		if not refreshFrame then
			refreshFrame = CreateFrame("Frame")
			refreshFrame:RegisterEvent("ADDON_LOADED")
			refreshFrame:RegisterEvent("PLAYER_LOGIN")
			refreshFrame:SetScript("OnEvent", function(self)
				if not currentSettings() then
					return
				end
				self:UnregisterAllEvents()
				refreshFrame = nil
				pendingRefresh = false
				refreshPanel()
			end)
		end
		return
	end
	pendingRefresh = false
	enableCheck:SetChecked(settings.enabled and true or false)
	characterCheck:SetChecked(DingScareCharDB.useCharacterSettings and true or false)
	updatingSliders = true
	delayMinRow.slider:SetValue(settings.delayMin)
	delayMaxRow.slider:SetValue(settings.delayMax)
	depthRow.slider:SetValue(settings.repeatDepth)
	updatingSliders = false
	delayMinRow.refresh()
	delayMaxRow.refresh()
	depthRow.refresh()
	rebuildRows()
	if editingID and not rowIndex[editingID] then
		stopEditing()
	end
end

local function buildPanel()
	local frame = CreateFrame("Frame", nil, UIParent)
	frame:SetSize(PANEL_WIDTH, PANEL_HEIGHT)

	local master = createCheckbox(frame, "Enable scares", function(self)
		local settings = currentSettings()
		if settings then
			settings.enabled = self:GetChecked() and true or false
		end
	end)
	master:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -14)
	enableCheck = master
	attachTooltip(master, "Enable scares", "Turn every level-up scare on or off. The per-character switch chooses which settings table is used.")

	local character = createCheckbox(frame, "Use per-character settings", function(self)
		DingScareCharDB.useCharacterSettings = self:GetChecked() and true or false
		refreshPanel()
	end)
	character:SetPoint("TOPLEFT", master, "TOPLEFT", 250, 0)
	characterCheck = character
	attachTooltip(character, "Use per-character settings", "When checked, this character uses its own delay, depth, enable state, and per-scare settings instead of the account settings.")

	delayMinRow = createSliderRow(frame, "Delay minimum", 0, 5, 0.1, "%.1f s", function(value)
		local settings = currentSettings()
		if not settings then
			return
		end
		settings.delayMin = value
		if settings.delayMax < value then
			settings.delayMax = value
			updatingSliders = true
			delayMaxRow.slider:SetValue(value)
			updatingSliders = false
			delayMaxRow.refresh()
		end
	end)
	delayMinRow:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -48)
	attachRowTooltip(delayMinRow, "Shortest wait after the ding before the scare starts, in seconds.")

	delayMaxRow = createSliderRow(frame, "Delay maximum", 0, 5, 0.1, "%.1f s", function(value)
		local settings = currentSettings()
		if not settings then
			return
		end
		settings.delayMax = value
		if settings.delayMin > value then
			settings.delayMin = value
			updatingSliders = true
			delayMinRow.slider:SetValue(value)
			updatingSliders = false
			delayMinRow.refresh()
		end
	end)
	delayMaxRow:SetPoint("TOPLEFT", frame, "TOPLEFT", 216, -48)
	attachRowTooltip(delayMaxRow, "Longest wait after the ding. Each trigger picks a random delay between the minimum and maximum.")

	depthRow = createSliderRow(frame, "Repeat depth", 0, 10, 1, "%d", function(value)
		local settings = currentSettings()
		if not settings then
			return
		end
		settings.repeatDepth = math.floor(value + 0.5)
	end)
	depthRow:SetPoint("TOPLEFT", frame, "TOPLEFT", 416, -48)
	attachRowTooltip(depthRow, "How many recent scares stay out of the random pick. Higher values avoid repeats for longer.")

	local randomButton = createButton(frame, "Play random", 100, function()
		local asset = Core.TestRandom()
		if asset then
			Options.FocusAsset(asset.id)
		end
	end)
	randomButton:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -106)
	attachTooltip(randomButton, "Play random", "Play a random enabled scare now and jump to its row.")

	assetCountLabel = createLabel(frame, GameFontNormal, "Scares")
	assetCountLabel:SetPoint("LEFT", randomButton, "RIGHT", 12, 0)

	listSection = CreateFrame("Frame", nil, frame)
	listSection:SetSize(CONTENT_WIDTH, CONTENT_HEIGHT)
	listSection:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -140)

	listScroll = CreateFrame("ScrollFrame", nil, listSection)
	listScroll:SetSize(LIST_WIDTH, CONTENT_HEIGHT)
	listScroll:SetPoint("TOPLEFT", listSection, "TOPLEFT", 0, 0)
	listScroll:EnableMouseWheel(true)

	scrollChild = CreateFrame("Frame", nil, listScroll)
	scrollChild:SetSize(LIST_WIDTH - 20, 1)
	listScroll:SetScrollChild(scrollChild)

	scrollBar = CreateFrame("EventFrame", nil, listSection, "MinimalScrollBar")
	scrollBar:SetPoint("TOPLEFT", listScroll, "TOPRIGHT", 6, 0)
	scrollBar:SetPoint("BOTTOMLEFT", listScroll, "BOTTOMRIGHT", 6, 0)

	ScrollUtil.InitScrollFrameWithScrollBar(listScroll, scrollBar)
	listScroll:HookScript("OnScrollRangeChanged", function(self)
		scrollBar:SetShown(self:GetVerticalScrollRange() > 0)
	end)

	editorSection = CreateFrame("Frame", nil, frame)
	editorSection:SetSize(CONTENT_WIDTH, CONTENT_HEIGHT)
	editorSection:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -140)
	editorSection:Hide()

	editorLabel = createLabel(editorSection, GameFontNormal, "")
	editorLabel:SetPoint("TOPLEFT", editorSection, "TOPLEFT", 0, 0)

	local editorHint = createLabel(editorSection, GameFontHighlightSmall, "Drag the scare or a corner handle. Click a value to type it. Duration sets one pass; Passes multiplies it.")
	editorHint:SetPoint("TOPLEFT", editorLabel, "BOTTOMLEFT", 0, -2)

	local done = createButton(editorSection, "Done", 70, function()
		stopEditing()
	end)
	done:SetPoint("TOPRIGHT", editorSection, "TOPRIGHT", 0, 0)
	attachTooltip(done, "Done", "Close the editor and return to the scare list.")

	xRow = createSliderRow(editorSection, "X", 0, 1, 0.01, "%.2f", function(value)
		if not editingLayout then
			return
		end
		editingLayout.x = value
		setEditingLayout(editingLayout, true)
	end)
	xRow:SetPoint("TOPLEFT", editorSection, "TOPLEFT", 0, -40)
	attachRowTooltip(xRow, "Horizontal center of the scare as a fraction of the screen width.")

	yRow = createSliderRow(editorSection, "Y", 0, 1, 0.01, "%.2f", function(value)
		if not editingLayout then
			return
		end
		editingLayout.y = value
		setEditingLayout(editingLayout, true)
	end)
	yRow:SetPoint("TOPLEFT", editorSection, "TOPLEFT", 200, -40)
	attachRowTooltip(yRow, "Vertical center of the scare as a fraction of the screen height.")

	widthRow = createSliderRow(editorSection, "Width", Config.MIN_SIZE, Config.MAX_SIZE, 0.01, "%.2f", function(value)
		if not editingLayout then
			return
		end
		editingLayout.width = value
		setEditingLayout(editingLayout, true)
	end)
	widthRow:SetPoint("TOPLEFT", editorSection, "TOPLEFT", 0, -110)
	attachRowTooltip(widthRow, "Width as a fraction of the screen. Above 1 crops beyond the screen edges.")

	heightRow = createSliderRow(editorSection, "Height", Config.MIN_SIZE, Config.MAX_SIZE, 0.01, "%.2f", function(value)
		if not editingLayout then
			return
		end
		editingLayout.height = value
		setEditingLayout(editingLayout, true)
	end)
	heightRow:SetPoint("TOPLEFT", editorSection, "TOPLEFT", 200, -110)
	attachRowTooltip(heightRow, "Height as a fraction of the screen. Above 1 crops beyond the screen edges.")

	durationRow = createSliderRow(editorSection, "Duration", Config.MIN_DURATION, Config.MAX_DURATION, 0.05, "%.2f s", function(value)
		if not editingID then
			return
		end
		local seconds = value
		if editingIsFlipbook and editingFrames then
			seconds = Logic.DurationFromFrameTime(value, editingFrames)
		end
		editingDuration = Core.SetDuration(editingID, seconds) or seconds
		syncEditorFields()
		refreshOverlayDuration()
	end)
	durationRow:SetPoint("TOPLEFT", editorSection, "TOPLEFT", 0, -180)
	attachRowTooltip(durationRow, "Images: seconds per playback. Flipbooks: milliseconds per frame for one pass.")

	opacityRow = createSliderRow(editorSection, "Opacity", Config.MIN_OPACITY, 1, 0.05, "%.2f", function(value)
		if not editingID then
			return
		end
		Core.SetOpacity(editingID, value)
	end)
	opacityRow:SetPoint("TOPLEFT", editorSection, "TOPLEFT", 200, -180)
	attachRowTooltip(opacityRow, "Maximum alpha of the scare. Fade in and fade out ramp toward it.")

	loopsRow = createSliderRow(editorSection, "Passes", 1, Config.MAX_LOOPS, 1, "%d", function(value)
		if not editingID then
			return
		end
		Core.SetLoops(editingID, value)
	end)
	loopsRow:SetPoint("TOPLEFT", editorSection, "TOPLEFT", 0, -250)
	attachRowTooltip(loopsRow, "Total flipbook passes, first included. Display time is one pass multiplied by this.")

	fadeDurationRow = createSliderRow(editorSection, "Fade duration", Config.MIN_FADE, Config.MAX_FADE, 0.05, "%.2f s", function(value)
		if not editingID then
			return
		end
		local fade = Core.GetFade(editingID)
		fade.duration = value
		Core.SetFade(editingID, fade)
	end)
	fadeDurationRow:SetPoint("TOPLEFT", editorSection, "TOPLEFT", 200, -250)
	attachRowTooltip(fadeDurationRow, "Seconds used by fade in and by fade out.")

	fadeInCheck = createCheckbox(editorSection, "Fade in", function(self)
		if not editingID then
			return
		end
		local fade = Core.GetFade(editingID)
		fade.fadeIn = self:GetChecked() and true or false
		Core.SetFade(editingID, fade)
	end)
	fadeInCheck:SetPoint("TOPLEFT", editorSection, "TOPLEFT", 0, -305)
	attachTooltip(fadeInCheck, "Fade in", "Ramp alpha from zero to the opacity value at the start.")

	fadeOutCheck = createCheckbox(editorSection, "Fade out", function(self)
		if not editingID then
			return
		end
		local fade = Core.GetFade(editingID)
		fade.fadeOut = self:GetChecked() and true or false
		Core.SetFade(editingID, fade)
	end)
	fadeOutCheck:SetPoint("TOPLEFT", editorSection, "TOPLEFT", 120, -305)
	attachTooltip(fadeOutCheck, "Fade out", "Ramp alpha from the opacity value to zero at the end.")

	shakeCheck = createCheckbox(editorSection, "Shake", function(self)
		if not editingID then
			return
		end
		Core.SetShake(editingID, self:GetChecked() and true or false)
	end)
	shakeCheck:SetPoint("TOPLEFT", editorSection, "TOPLEFT", 260, -305)
	attachTooltip(shakeCheck, "Shake", "Add a procedural sine shake while the scare plays.")

	frame:SetScript("OnShow", refreshPanel)
	frame:SetScript("OnHide", stopEditing)

	panel = frame
	return frame
end

-- Builds the panel and registers the category once. Safe to call from any path.
function Options.Initialize()
	if category then
		return
	end
	if not panel then
		buildPanel()
	end
	category = Settings.RegisterCanvasLayoutCategory(panel, "DingScare")
	Settings.RegisterAddOnCategory(category)
end

function Options.Open()
	Options.Initialize()
	Settings.OpenToCategory(category:GetID())
end

-- Called when a pack registers more scares. Redraws only while the panel is visible.
function Options.Refresh()
	if panel and panel:IsShown() and currentSettings() then
		refreshPanel()
	end
end

-- Opens the panel on one scare: scrolls its row into view and highlights it.
function Options.FocusAsset(id)
	highlightedID = id
	Options.Open()
	stopEditing()
	if not rowIndex[id] then
		refreshPanel()
	end
	local index = rowIndex[id]
	if index and listScroll then
		listScroll:SetVerticalScroll((index - 1) * ROW_HEIGHT)
	end
	applyHighlight()
end

function Options.HandleSlash(input)
	local command, argument = string.match(input or "", "^(%S*)%s*(.-)%s*$")
	command = string.lower(command or "")
	argument = argument or ""

	if command == "" then
		printHelp()
	elseif command == "test" then
		local asset = Core.TestRandom()
		if asset then
			Options.FocusAsset(asset.id)
		else
			print("DingScare: no enabled scares")
		end
	elseif command == "finale" then
		if not Core.PlayFinale() then
			print("DingScare: no finale scare is registered")
		end
	elseif command == "sim" then
		local level = parseLevel(argument)
		if not level then
			printHelp()
		else
			Core.SimulateLevelUp(level)
		end
	elseif command == "options" then
		Options.Open()
	else
		printHelp()
	end
end

SLASH_DINGSCARE1 = "/dingscare"
SlashCmdList.DINGSCARE = Options.HandleSlash

-- Registers the category as soon as the client finishes loading this addon,
-- so it sits under AddOns without running a command first.
local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(_, _, addonName)
	if addonName == ADDON_NAME then
		Options.Initialize()
		if pendingRefresh and panel then
			refreshPanel()
		end
	end
end)
