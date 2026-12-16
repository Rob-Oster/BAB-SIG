-- PAC3 integration for Helix's "Character" tab overview.
--
-- Helix renders the F1 menu's character overview inside its own cam.Start3D
-- + render.SuppressEngineLighting + stencil block (see GM:RenderScreenspaceEffects
-- in helix/gamemode/core/hooks/cl_hooks.lua). The block draws the player and
-- their active weapon into the stencil "kept clear" area, then fires the
-- DrawCharacterOverview hook for plugins to add anything else that should
-- share the same bright, unblurred treatment. Everything OUTSIDE that
-- stencil mask gets a blurred + darkened overlay drawn on top (the menu
-- background), which is the "blur" the user sees on the rest of the screen.
--
-- Out of the box only the player's bare model + held weapon are added to
-- the mask. PAC3 outfit parts flagged Hide / NoDraw / Alpha 0 / "nodraw" /
-- "hide" in the part name normally skip pac.RenderOverride, so their
-- silhouette is missing from the stencil mask and the menu blur bleeds
-- through as a ghost halo (common around replaced/hidden hair). A dedicated
-- stencil-silhouette pass draws those hidden parts into the mask without
-- making them visible.
--
-- Visible PAC parts are still handled either by this file or by Helix's stock
-- plugins/pac.lua DrawCharacterOverview hook. We self-unregister the visible
-- pass if the stock hook is present to avoid double-drawing outfits.

if (SERVER) then
	return
end

local STENCIL_SILHOUETTE_MAT = Material("models/error/new light1")

local HOOK_STENCIL = "ixHavenRpgPACStencilSilhouette"
local HOOK_OVERVIEW = "ixHavenRpgPACCharacterOverview"
local HOOK_MODELVIEW = "ixHavenRpgPACModelView"
local STOCK_HOOK_NAME = "PAC3 Integration"

local function stockHelixPacHookActive(hookName)
	local hooks = hook.GetTable() or {}
	local registered = hooks[hookName]

	if (!istable(registered)) then
		return false
	end

	return registered[STOCK_HOOK_NAME] ~= nil
end

local function getOverviewSubject()
	local client = LocalPlayer()

	if (!IsValid(client)) then
		return nil
	end

	local target = client.GetObserverTarget and client:GetObserverTarget()

	return IsValid(target) and target or client
end

local function partNameMatchesHiddenLabel(part)
	if (!part or !part.GetName) then
		return false
	end

	local name = string.lower(tostring(part:GetName() or ""))

	return name:find("nodraw", 1, true) != nil or name:find("hide", 1, true) != nil
end

local function partCountsForStencilSilhouette(part)
	if (!part or !part.IsValid or !part:IsValid()) then
		return false
	end

	if (part.Hide == true) then
		return true
	end

	if (part.NoDraw == true) then
		return true
	end

	local alpha = tonumber(part.Alpha)

	if (alpha != nil and alpha <= 0) then
		return true
	end

	return partNameMatchesHiddenLabel(part)
end

local function partCanDrawSilhouette(part)
	if (!part or !part.IsValid or !part:IsValid()) then
		return false
	end

	if (!part.OnDraw and !part.DrawModel) then
		return false
	end

	return partCountsForStencilSilhouette(part)
end

local function collectPacRoots(entity)
	local roots = {}
	local seen = {}

	local function add(part)
		if (!part or !part.IsValid or !part:IsValid() or seen[part]) then
			return
		end

		seen[part] = true
		roots[#roots + 1] = part
	end

	if (istable(entity.pac_outfits)) then
		for _, root in pairs(entity.pac_outfits) do
			add(root)
		end
	end

	local entParts = _G.pac_local_parts and _G.pac_local_parts[entity]

	if (istable(entParts)) then
		for _, part in pairs(entParts) do
			if (part:IsValid() and part.HasParent and !part:HasParent()) then
				add(part)
			end
		end
	end

	return roots
end

local function walkPacPartTree(part, callback)
	if (!part or !part.IsValid or !part:IsValid()) then
		return
	end

	callback(part)

	local children = part.GetChildren and part:GetChildren()

	if (!istable(children)) then
		return
	end

	for i = 1, #children do
		walkPacPartTree(children[i], callback)
	end
end

local function restorePartDrawState(part, state)
	part.Alpha = state.alpha
	part.Hide = state.hide
	part.draw_hidden = state.draw_hidden
	part.last_hidden = state.last_hidden
	part.Enabled = state.enabled
end

local function capturePartDrawState(part)
	return {
		alpha = part.Alpha,
		hide = part.Hide,
		draw_hidden = part.draw_hidden,
		last_hidden = part.last_hidden,
		enabled = part.Enabled,
	}
end

local function forcePartVisibleForSilhouette(part)
	part.last_hidden = false
	part.draw_hidden = false
	part.Hide = false
	part.Enabled = true

	if ((tonumber(part.Alpha) or 1) <= 0) then
		part.Alpha = 1
	end
end

local function drawEntitySilhouette(ent, part, pos, ang)
	if (!IsValid(ent)) then
		return
	end

	if (part and part.PreEntityDraw and pos and ang) then
		pcall(part.PreEntityDraw, part, ent, pos, ang)
	end

	render.SetColorModulation(1, 1, 1)
	render.SetBlend(0)
	render.ModelMaterialOverride(STENCIL_SILHOUETTE_MAT)

	ent.pac_drawing_model = true

	if (pos and ang and part and !part.skip_orient) then
		ent:SetRenderOrigin(pos)
		ent:SetRenderAngles(ang)

		if (part.ApplyMatrix) then
			pcall(part.ApplyMatrix, part)
		end

		ent:DrawModel()
		ent:SetRenderOrigin()
		ent:SetRenderAngles()
	else
		ent:DrawModel()
	end

	ent.pac_drawing_model = false
	render.ModelMaterialOverride()
	render.SetBlend(1)

	if (part and part.PostEntityDraw and pos and ang) then
		pcall(part.PostEntityDraw, part, ent, pos, ang)
	end
end

local function drawHiddenPartSilhouette(part, drawType)
	if (!partCanDrawSilhouette(part)) then
		return
	end

	local ent = part.GetOwner and part:GetOwner()

	if (!IsValid(ent)) then
		return
	end

	local state = capturePartDrawState(part)

	forcePartVisibleForSilhouette(part)

	if (part.GetDrawPosition) then
		local pos, ang = part:GetDrawPosition()

		pcall(drawEntitySilhouette, ent, part, pos, ang)
	elseif (part.Draw) then
		pcall(part.Draw, part, drawType)
	else
		pcall(drawEntitySilhouette, ent, part)
	end

	restorePartDrawState(part, state)

	if (pac and pac.ResetBones) then
		pcall(pac.ResetBones, ent)
	end
end

local function renderPacHiddenPartsForStencil(entity)
	if (!IsValid(entity) or !pac or !pac.RenderOverride) then
		return
	end

	pcall(pac.RenderOverride, entity, "update_legacy_bones")

	local roots = collectPacRoots(entity)

	if (#roots < 1) then
		return
	end

	for i = 1, #roots do
		walkPacPartTree(roots[i], function(part)
			drawHiddenPartSilhouette(part, "opaque")
			drawHiddenPartSilhouette(part, "translucent")
		end)
	end
end

local function safeRenderPacParts(entity)
	if (!IsValid(entity) or !pac or !pac.RenderOverride) then
		return
	end

	pcall(pac.RenderOverride, entity, "opaque")
	pcall(pac.RenderOverride, entity, "translucent", true)
end

-- Always run: expands the Helix stencil mask with hidden PAC silhouettes.
hook.Add("DrawCharacterOverview", HOOK_STENCIL, function()
	local subject = getOverviewSubject()

	if (!IsValid(subject)) then
		return
	end

	renderPacHiddenPartsForStencil(subject)
end)

hook.Add("DrawCharacterOverview", HOOK_OVERVIEW, function()
	if (stockHelixPacHookActive("DrawCharacterOverview")) then
		hook.Remove("DrawCharacterOverview", HOOK_OVERVIEW)
		return
	end

	local subject = getOverviewSubject()

	if (!IsValid(subject)) then
		return
	end

	safeRenderPacParts(subject)
end)

hook.Add("DrawHelixModelView", HOOK_MODELVIEW, function(panel, entity)
	if (stockHelixPacHookActive("DrawHelixModelView")) then
		hook.Remove("DrawHelixModelView", HOOK_MODELVIEW)
		return
	end

	if (!IsValid(entity)) then
		return
	end

	local client = LocalPlayer()

	if (!IsValid(client) or !client.GetCharacter or !client:GetCharacter()) then
		return
	end

	renderPacHiddenPartsForStencil(entity)
	safeRenderPacParts(entity)
end)
