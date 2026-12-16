--[[
	Client ore helpers: ghost bodygroups + mining tooltip multiplier + survey tooltip refresh.
]]

if (!CLIENT) then
	return
end

ix.ore = ix.ore or {}

function ix.ore.RollGhostBodygroup()
	return ix.ore.RollBodyVariant and ix.ore.RollBodyVariant() or math.random(0, 2)
end

function ix.ore.ApplyGhostBodygroup(ghost, bodygroup)
	if (ix.ore.ApplyBodyVariant) then
		ix.ore.ApplyBodyVariant(ghost, bodygroup)
		return
	end

	if (!IsValid(ghost)) then
		return
	end

	bodygroup = math.Clamp(math.floor(tonumber(bodygroup) or 0), 0, 2)

	if (ghost:GetNumBodyGroups() > 0) then
		ghost:SetBodygroup(0, bodygroup)
	end
end

function ix.ore.GetLocalMiningMultiplier()
	local client = LocalPlayer()
	local character = IsValid(client) and client:GetCharacter() or nil

	if (!character) then
		return 0
	end

	return math.max(0, math.floor(tonumber(ix.ore.GetMiningHitPoints(character, client)) or 0))
end

local function refreshOreEntityInfo()
	local panel = ix.gui and ix.gui.entityInfo

	if (IsValid(panel)) then
		panel:Remove()
	end
end

net.Receive("ixOreSurveyStarted", function()
	-- Drop stale (empty) look tooltip so Helix rebuilds with Surveying / Can be Mined.
	refreshOreEntityInfo()

	-- NetworkVar may arrive a tick later; refresh again shortly after.
	timer.Create("ixOreSurveyTooltipRefresh", 0.05, 3, refreshOreEntityInfo)
end)

-- If survey mode flips while aimed, force Helix entity info to rebuild.
hook.Add("Think", "ixOreSurveyTooltipThink", function()
	local client = LocalPlayer()

	if (!IsValid(client)) then
		return
	end

	local ent = ix.buildable and ix.buildable.GetAimedBuildable and ix.buildable.GetAimedBuildable(client)

	if (!IsValid(ent) or !(ix.ore.IsOreEntity and ix.ore.IsOreEntity(ent))) then
		client.ixOreTooltipWatchKey = nil
		return
	end

	local decon = ent.GetDeconstructing and ent:GetDeconstructing() or false
	local points = math.floor(tonumber(ent.GetDeconstructPoints and ent:GetDeconstructPoints()) or 0)
	local key = ent:EntIndex() .. ":" .. tostring(decon) .. ":" .. tostring(points > 0)

	if (client.ixOreTooltipWatchKey == nil) then
		client.ixOreTooltipWatchKey = key
		return
	end

	if (client.ixOreTooltipWatchKey != key) then
		client.ixOreTooltipWatchKey = key
		refreshOreEntityInfo()
	end
end)
