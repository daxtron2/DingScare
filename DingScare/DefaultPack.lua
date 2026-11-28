-- DefaultPack.lua
-- Bundled placeholder scares. Same block format as the UserMedia pack. See docs/ASSET_SPEC.md.

local ADDON_NAME, ns = ... -- luacheck: ignore 211

-- BEGIN DingScare image placeholder.scare1
DingScare:Register({
	id = "placeholder.scare1",
	type = "image",
	texture = "Interface\\AddOns\\DingScare\\media\\placeholder\\scare1.png",
	sound = "Interface\\AddOns\\DingScare\\media\\placeholder\\scare1.ogg",
	duration = 1.0,
})
-- END DingScare image placeholder.scare1
-- BEGIN DingScare image placeholder.scare2
DingScare:Register({
	id = "placeholder.scare2",
	type = "image",
	texture = "Interface\\AddOns\\DingScare\\media\\placeholder\\scare2.png",
	sound = "Interface\\AddOns\\DingScare\\media\\placeholder\\scare2.ogg",
	duration = 1.0,
})
-- END DingScare image placeholder.scare2
-- BEGIN DingScare image placeholder.scare3
DingScare:Register({
	id = "placeholder.scare3",
	type = "image",
	texture = "Interface\\AddOns\\DingScare\\media\\placeholder\\scare3.png",
	sound = "Interface\\AddOns\\DingScare\\media\\placeholder\\scare3.ogg",
	duration = 1.0,
})
-- END DingScare image placeholder.scare3
-- BEGIN DingScare image placeholder.scare4
DingScare:Register({
	id = "placeholder.scare4",
	type = "image",
	texture = "Interface\\AddOns\\DingScare\\media\\placeholder\\scare4.png",
	sound = "Interface\\AddOns\\DingScare\\media\\placeholder\\scare4.ogg",
	duration = 1.0,
})
-- END DingScare image placeholder.scare4
-- BEGIN DingScare image placeholder.scare5
DingScare:Register({
	id = "placeholder.scare5",
	type = "image",
	texture = "Interface\\AddOns\\DingScare\\media\\placeholder\\scare5.png",
	sound = "Interface\\AddOns\\DingScare\\media\\placeholder\\scare5.ogg",
	duration = 1.0,
})
-- END DingScare image placeholder.scare5
-- BEGIN DingScare image placeholder.scare6
DingScare:Register({
	id = "placeholder.scare6",
	type = "image",
	texture = "Interface\\AddOns\\DingScare\\media\\placeholder\\scare6.png",
	sound = "Interface\\AddOns\\DingScare\\media\\placeholder\\scare6.ogg",
	duration = 1.0,
})
-- END DingScare image placeholder.scare6
-- BEGIN DingScare flipbook placeholder.flipbook
DingScare:Register({
	id = "placeholder.flipbook",
	type = "flipbook",
	texture = "Interface\\AddOns\\DingScare\\media\\placeholder\\flipbook.png",
	sound = "Interface\\AddOns\\DingScare\\media\\placeholder\\scare6.ogg",
	duration = 1.0,
	rows = 4,
	columns = 4,
	frames = 16,
	frameWidth = 128,
	frameHeight = 128,
})
-- END DingScare flipbook placeholder.flipbook
-- BEGIN DingScare image placeholder.finale
DingScare:Register({
	id = "placeholder.finale",
	type = "image",
	texture = "Interface\\AddOns\\DingScare\\media\\placeholder\\finale.png",
	sound = "Interface\\AddOns\\DingScare\\media\\placeholder\\finale.ogg",
	duration = 0.5,
})
-- END DingScare image placeholder.finale
DingScare:SetFinale("placeholder.finale")
