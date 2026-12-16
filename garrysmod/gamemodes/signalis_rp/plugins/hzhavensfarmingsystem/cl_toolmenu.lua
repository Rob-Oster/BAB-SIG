if not CLIENT then
	return
end

ix.farm = ix.farm or {}
ix.farm.toolDraft = ix.farm.toolDraft or {}

local CATEGORY = "Haven's Farming"

language.Add("tool.growingzone.name", "Growing Zone")
language.Add("tool.growingzone.desc", "Place polygon points on terrain to define a growing zone.")
language.Add("tool.growingzone.left", "Add a polygon point on the terrain.")
language.Add("tool.growingzone.right", "Confirm the zone (requires at least 3 points).")
language.Add("tool.growingzone.reload", "Undo the last point.")

hook.Add("AddToolMenuCategories", "ixFarmToolCategory", function()
	spawnmenu.AddToolCategory("Main", CATEGORY, CATEGORY)
end)

hook.Add("PopulateToolMenu", "ixFarmGrowingZoneTool", function()
	spawnmenu.AddToolMenuOption(
		"Main",
		CATEGORY,
		"growingzone",
		"#tool.growingzone.name",
		"gmod_tool growingzone",
		"growingzone"
	)
end)

local activateTool = spawnmenu.ActivateTool

function spawnmenu.ActivateTool(mode, noCommand)
	if mode == "growingzone" then
		ix.farm.RefreshToolgun(LocalPlayer())
		RunConsoleCommand("ix_farm_refresh_toolgun")
	end

	if activateTool then
		return activateTool(mode, noCommand)
	end
end

hook.Add("InitPostEntity", "ixFarmRefreshToolgun", function()
	timer.Simple(1, function()
		if IsValid(LocalPlayer()) then
			ix.farm.RefreshToolgun(LocalPlayer())
		end
	end)
end)

net.Receive(ix.farm.NET.TOOL_DRAFT, function()
	local count = net.ReadUInt(16)
	local draft = {}

	for i = 1, count do
		draft[i] = net.ReadVector()
	end

	LocalPlayer().ixFarmToolDraftClient = draft
	ix.farm.toolDraft = draft
end)

local function getDraft()
	local ply = LocalPlayer()

	if not IsValid(ply) then
		return {}
	end

	return ply.ixFarmToolDraftClient or ix.farm.toolDraft or {}
end

function ix.farm.GetToolDraftPoints()
	return getDraft()
end

hook.Add("PostDrawTranslucentRenderables", "ixFarmToolDraftPreview", function()
	local ply = LocalPlayer()

	if not IsValid(ply) then
		return
	end

	local wep = ply:GetActiveWeapon()

	if not IsValid(wep) or wep:GetClass() ~= "gmod_tool" then
		return
	end

	if ply:GetInfo("gmod_toolmode") ~= "growingzone" then
		return
	end

	local draft = getDraft()
	local tr = ply:GetEyeTrace()

	render.SetColorMaterial()

	if tr.Hit then
		render.DrawWireframeSphere(tr.HitPos, 6, 8, 8, Color(120, 220, 140, 180))

		if #draft > 0 then
			render.DrawLine(draft[#draft], tr.HitPos, Color(120, 220, 140, 180), true)
		end
	end

	if #draft == 0 then
		return
	end

	for i, pt in ipairs(draft) do
		render.DrawWireframeSphere(pt, 6, 8, 8, Color(120, 220, 140))

		local nextPt = draft[i + 1]

		if nextPt then
			render.DrawLine(pt, nextPt, Color(120, 220, 140), true)
		end
	end

	if #draft >= 3 then
		render.DrawLine(draft[#draft], draft[1], Color(120, 220, 140, 80), true)
	end
end)
