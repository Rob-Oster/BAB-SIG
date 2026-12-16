ix.farm = ix.farm or {}

-- Kept for backwards compatibility with older includes.
function ix.farm.SyncGmodToolgun(ply)
	if IsValid(ply) then
		return ix.farm.RefreshToolgun(ply)
	end

	return ix.farm.RefreshAllToolguns()
end

function ix.farm.HookGmodToolgun()
	ix.farm.RegisterStools()
end

function ix.farm.EnsureToolPrototype(proto)
	if not istable(proto) then
		return proto
	end

	if not isfunction(proto.Init) then
		proto.Init = function() end
	end

	return proto
end

function ix.farm.ActivateGrowingZoneTool(ply)
	if CLIENT then
		ix.farm.RefreshToolgun(ply or LocalPlayer())
		RunConsoleCommand("ix_farm_refresh_toolgun")
		RunConsoleCommand("gmod_tool", "growingzone")
	elseif SERVER and IsValid(ply) then
		ix.farm.EnsureToolAllowConvar("growingzone")
		ix.farm.RefreshToolgun(ply)
		ply:ConCommand("gmod_toolmode growingzone")
		ply:SelectWeapon("gmod_tool")
	end
end
