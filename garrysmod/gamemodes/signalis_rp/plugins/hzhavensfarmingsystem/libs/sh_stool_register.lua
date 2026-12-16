ix.farm = ix.farm or {}

ix.farm.STOOL_MODES = ix.farm.STOOL_MODES or {
	growingzone = "stools/sh_growingzone.lua",
}

local function patchSandboxTool(tool)
	if not istable(tool) then
		return
	end

	tool.Objects = tool.Objects or {}

	tool.GetSWEP = function(self)
		return self.SWEP
	end

	tool.GetWeapon = function(self)
		return self.SWEP or self.Weapon
	end

	tool.GetOwner = function(self)
		if IsValid(self.Owner) then
			return self.Owner
		end

		local wep = self:GetWeapon()

		if IsValid(wep) then
			return wep:GetOwner()
		end
	end

	tool.GetMode = function(self)
		return self.Mode
	end

	tool.ReleaseGhostEntity = function() end
	tool.StartGhostEntity = function() end
	tool.MakeGhostEntity = function() end
	tool.UpdateData = function() end

	tool.ClearObjects = function(self)
		self.Objects = {}
	end

	tool.CheckObjects = function(self)
		self.Objects = self.Objects or {}

		for _, v in pairs(self.Objects) do
			if istable(v) and IsValid(v.Ent) and not v.Ent:IsWorld() and not v.Ent:IsValid() then
				self:ClearObjects()
				break
			end
		end
	end

	tool.FreezeMovement = function()
		return false
	end

	tool.DrawHUD = function() end

	tool.GetHelpText = function()
		return ""
	end

	tool.Allowed = function(self)
		if CLIENT then
			return true
		end

		if self.AllowedCVar and isfunction(self.AllowedCVar.GetBool) then
			return self.AllowedCVar:GetBool()
		end

		return true
	end

	tool.Deploy = function() end
	tool.Holster = function() end
	tool.Think = function() end
	tool.Init = tool.Init or function() end
end

function ix.farm.InstallToolInstance(wep, owner, name, proto)
	if not IsValid(wep) or not istable(proto) then
		return nil
	end

	owner = owner or wep:GetOwner()

	local copy = table.Copy(proto)

	copy.Mode = name
	copy.SWEP = wep
	copy.Owner = owner
	copy.Weapon = wep

	patchSandboxTool(copy)

	if isfunction(copy.Init) then
		copy:Init()
	end

	wep.Tool = wep.Tool or {}
	wep.Tool[name] = copy

	return copy
end

function ix.farm.RegisterStools()
	local swep = weapons.GetStored("gmod_tool")

	if not swep or not swep.Tool then
		return false
	end

	local folder = ix.farm.pluginFolder

	if not folder then
		return false
	end

	local registered = false

	for mode, relativePath in pairs(ix.farm.STOOL_MODES) do
		if not swep.Tool[mode] or not swep.Tool[mode].ixFarmStoolRegistered then
			local tool = ix.meta.tool:Create()
			tool.Mode = mode

			TOOL = tool
			ix.util.Include(folder .. relativePath)
			TOOL = nil

			tool:CreateConVars()
			tool.ixFarmStoolRegistered = true
			swep.Tool[mode] = tool
			registered = true
		end

		if swep.Tool[mode] then
			patchSandboxTool(swep.Tool[mode])
		end
	end

	ix.farm.RefreshAllToolguns()

	if CLIENT and registered then
		RunConsoleCommand("spawnmenu_reload")
	end

	return registered
end

function ix.farm.RefreshToolgun(ply)
	if not IsValid(ply) then
		return false
	end

	local wep = ply:GetWeapon("gmod_tool")

	if not IsValid(wep) then
		wep = ply:GetActiveWeapon()
	end

	if not IsValid(wep) or wep:GetClass() ~= "gmod_tool" then
		return false
	end

	local stored = weapons.GetStored("gmod_tool")

	if not stored or not stored.Tool then
		return false
	end

	if wep.Tool == stored.Tool then
		local isolated = {}

		for key, value in pairs(wep.Tool or stored.Tool) do
			isolated[key] = value
		end

		wep.Tool = isolated
	end

	if isfunction(wep.InitializeTools) then
		wep:InitializeTools()
	end

	for mode in pairs(ix.farm.STOOL_MODES) do
		local proto = stored.Tool[mode]

		if proto then
			ix.farm.InstallToolInstance(wep, ply, mode, proto)
		end
	end

	local tool = wep:GetToolObject("growingzone")

	return istable(tool) and isfunction(tool.ReleaseGhostEntity) and isfunction(tool.UpdateData)
end

function ix.farm.RefreshAllToolguns()
	for _, ply in ipairs(player.GetAll()) do
		ix.farm.RefreshToolgun(ply)
	end
end

function ix.farm.EnsureToolAllowConvar(mode)
	if not SERVER then
		return
	end

	mode = tostring(mode or "")

	if mode == "" then
		return
	end

	local cvarName = "toolmode_allow_" .. mode

	if not GetConVar(cvarName) then
		CreateConVar(cvarName, "1", FCVAR_NOTIFY)
	end
end

hook.Add("CanTool", "ixFarmGrowingZoneTool", function(client, trace, mode)
	if mode == "growingzone" and IsValid(client) and client:IsAdmin() then
		return true
	end
end)

local function growingZoneFallbackTrace(owner)
	return {
		Hit = true,
		HitPos = owner:GetShootPos(),
		HitNormal = Vector(0, 0, 1),
		Entity = game.GetWorld(),
	}
end

local function runGrowingZoneRightClick(wep, owner, trace)
	local tool = wep:GetToolObject("growingzone")

	if not istable(tool) or not isfunction(tool.RightClick) then
		return false
	end

	if not tool:Allowed() then
		return false
	end

	trace = trace or growingZoneFallbackTrace(owner)

	if gamemode.Call("CanTool", owner, trace, "growingzone", tool, 2) == false then
		return false
	end

	return tool:RightClick(trace) ~= false
end

if SERVER then
	hook.Add("WeaponSecondaryAttack", "ixFarmGrowingZoneConfirm", function(wep)
		if not IsValid(wep) or wep:GetClass() ~= "gmod_tool" then
			return
		end

		local owner = wep:GetOwner()

		if not IsValid(owner) or not owner:IsPlayer() then
			return
		end

		if owner:GetInfo("gmod_toolmode") ~= "growingzone" then
			return
		end

		local trace = isfunction(wep.DoToolTrace) and wep:DoToolTrace() or nil

		if trace and trace.Hit then
			return
		end

		runGrowingZoneRightClick(wep, owner, growingZoneFallbackTrace(owner))

		return true
	end)

	concommand.Add("ix_farm_refresh_toolgun", function(ply)
		if not IsValid(ply) then
			return
		end

		ix.farm.RefreshToolgun(ply)
	end)

	hook.Add("WeaponEquip", "ixFarmRefreshToolgun", function(wep, ply)
		if IsValid(wep) and wep:GetClass() == "gmod_tool" then
			ix.farm.RefreshToolgun(ply)
		end
	end)
end
