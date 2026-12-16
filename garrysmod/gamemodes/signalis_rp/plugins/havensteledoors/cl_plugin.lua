include("derma/cl_teledoor_ui.lua")
include("derma/cl_teledoor_editor.lua")
include("derma/cl_teledoor_travel.lua")
include("derma/cl_teledoor_password.lua")

-- Single table: avoids Lua "local below closure" pitfalls and nil globals in Think hook.
local fade = {
	alpha = 0,
	target = 0,
	speed = 6,
	hooked = false
}

local function runFadeThink()
	if not fade or not fade.hooked then return end
	-- Extra hardening: never arithmetic on nil (e.g. stale hook after bad reload / old file).
	fade.alpha = tonumber(fade.alpha) or 0
	fade.target = tonumber(fade.target) or 0
	fade.speed = math.max(0.01, tonumber(fade.speed) or 6)
	local ft = FrameTime()
	if math.abs(fade.alpha - fade.target) < 0.02 then
		fade.alpha = fade.target
		if fade.alpha == 0 then
			hook.Remove("Think", "ixTeleDoorFade")
			fade.hooked = false
		end
		return
	end
	fade.alpha = Lerp(ft * fade.speed, fade.alpha, fade.target)
end

local function teleFadeHUD()
	if fade.alpha <= 0.002 then return end
	surface.SetDrawColor(0, 0, 0, math.Clamp(fade.alpha * 255, 0, 255))
	surface.DrawRect(0, 0, ScrW(), ScrH())
end

net.Receive("ixTeleDoor_Fade", function()
	local mode = net.ReadUInt(3)
	local dur = math.Clamp(net.ReadFloat(), 0.02, 30)
	fade.speed = math.max(0.5, 6 / dur)

	if mode == 0 then
		fade.target = 1
	elseif mode == 1 then
		fade.target = 1
	elseif mode == 2 then
		fade.target = 0
	else
		fade.target = 0
		fade.alpha = 0
	end

	if not fade.hooked then
		fade.hooked = true
		hook.Add("Think", "ixTeleDoorFade", runFadeThink)
	end
end)

hook.Add("HUDPaint", "ixTeleDoorFadeHUD", teleFadeHUD)

-- Helix keeps the same ix.gui.entityInfo panel while aim stays on one entity; NW updates never re-run
-- OnPopulateEntityInfo, so the tooltip would stay stale after admin Apply until look-away. Drop it when data changes.
local function teledoorTooltipSignature(ent)
	if not IsValid(ent) then return "" end
	return table.concat({
		ent:GetTDName() or "",
		"\t",
		ent:GetTDDesc() or "",
		"\t",
		tostring(ent:GetTDAccessible()),
		"\t",
		tostring(ent:GetTDHidden()),
		"\t",
		tostring(ent:GetTDHasPassword()),
		"\t",
		ent:TD_GetAccessMsg() or "",
		"\t",
		ent:GetTDNoun() or ""
	})
end

hook.Add("Think", "ixTeleDoor_EntityInfoRefresh", function()
	local p = ix.gui and ix.gui.entityInfo
	if not IsValid(p) or not p.bEntity then return end
	local ent = p:GetEntity()
	if not IsValid(ent) or ent:GetClass() ~= TELEDOOR.CLASS then return end
	local sig = teledoorTooltipSignature(ent)
	if p.ixTeleDoorTipSig == nil then
		p.ixTeleDoorTipSig = sig
		return
	end
	if p.ixTeleDoorTipSig ~= sig then
		p.ixTeleDoorTipSig = nil
		p:Remove()
		ix.gui.entityInfo = nil
	end
end)

properties.Add("havensteledoors_edit", {
	MenuLabel = "#properties.edit",
	Order = 950,
	MenuIcon = "icon16/pencil.png",

	Filter = function(self, entity, client)
		if not IsValid(entity) or entity:GetClass() ~= TELEDOOR.CLASS then return false end
		if not IsValid(client) or not client:IsAdmin() then return false end
		return true
	end,

	Action = function(self, entity)
		if not IsValid(entity) then return end
		if IsValid(ix.gui.TeleDoorEditor) then ix.gui.TeleDoorEditor:Remove() end
		local p = vgui.Create("ixTeleDoorEditor")
		ix.gui.TeleDoorEditor = p
		p.OnRemove = function()
			if ix.gui.TeleDoorEditor == p then ix.gui.TeleDoorEditor = nil end
		end
		p:SetEntity(entity)
		p:MakePopup()
	end
})
