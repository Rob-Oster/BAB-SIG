-- Custom stool registration (same approach as Haven's Farming).
-- Helix's tools/ folder calls CreateConVars BEFORE the stool file sets ClientConVar.
-- We load from stools/ ourselves: include first, then CreateConVars, then install onto gmod_tool.

ix.haven = ix.haven or {}
ix.haven.rpg = ix.haven.rpg or {}

local rpg = ix.haven.rpg

rpg.STOOL_MODES = rpg.STOOL_MODES or {}
rpg.STOOL_MODES.haven_cent = "stools/sh_haven_cent.lua"
rpg.STOOL_MODES.haven_combat = "stools/sh_haven_combat.lua"
rpg.STOOL_MODES.haven_cent_mover = "stools/sh_haven_cent_mover.lua"
rpg.STOOL_MODES.haven_mass_insanity = "stools/sh_haven_mass_insanity.lua"

local function patchSandboxTool(tool)
	if (!istable(tool)) then
		return
	end

	tool.Objects = tool.Objects or {}

	tool.GetSWEP = tool.GetSWEP or function(self)
		return self.SWEP
	end

	tool.GetWeapon = tool.GetWeapon or function(self)
		return self.SWEP or self.Weapon
	end

	tool.GetOwner = tool.GetOwner or function(self)
		if (IsValid(self.Owner)) then
			return self.Owner
		end

		local wep = self:GetWeapon()

		if (IsValid(wep)) then
			return wep:GetOwner()
		end
	end

	tool.GetMode = tool.GetMode or function(self)
		return self.Mode
	end

	tool.ReleaseGhostEntity = tool.ReleaseGhostEntity or function() end
	tool.StartGhostEntity = tool.StartGhostEntity or function() end
	tool.MakeGhostEntity = tool.MakeGhostEntity or function() end
	tool.UpdateData = tool.UpdateData or function() end

	tool.ClearObjects = tool.ClearObjects or function(self)
		self.Objects = {}
	end

	tool.CheckObjects = tool.CheckObjects or function(self)
		self.Objects = self.Objects or {}

		for _, v in pairs(self.Objects) do
			if (istable(v) and IsValid(v.Ent) and !v.Ent:IsWorld() and !v.Ent:IsValid()) then
				self:ClearObjects()
				break
			end
		end
	end

	tool.FreezeMovement = tool.FreezeMovement or function()
		return false
	end

	-- Sandbox gmod_tool always calls toolObject:DrawHUD() with no nil check.
	-- Helix ix.meta.tool has no DrawHUD (unlike sandbox ToolObj), so stools that
	-- omit it (e.g. haven_combat) hard-error every HUD frame.
	tool.DrawHUD = tool.DrawHUD or function() end

	tool.GetHelpText = tool.GetHelpText or function()
		return ""
	end

	tool.Allowed = tool.Allowed or function(self)
		if (CLIENT) then
			return true
		end

		if (self.AllowedCVar and isfunction(self.AllowedCVar.GetBool)) then
			return self.AllowedCVar:GetBool()
		end

		return true
	end

	tool.Deploy = tool.Deploy or function() end
	tool.Holster = tool.Holster or function() end
	tool.Think = tool.Think or function() end
	tool.Init = tool.Init or function() end
end

function rpg.InstallToolInstance(wep, owner, name, proto)
	if (!IsValid(wep) or !istable(proto)) then
		return nil
	end

	owner = owner or wep:GetOwner()

	local copy = table.Copy(proto)

	copy.Mode = name
	copy.SWEP = wep
	copy.Owner = owner
	copy.Weapon = wep

	patchSandboxTool(copy)

	if (isfunction(copy.Init)) then
		copy:Init()
	end

	wep.Tool = wep.Tool or {}
	wep.Tool[name] = copy

	return copy
end

function rpg.EnsureToolAllowConvar(mode)
	if (!SERVER) then
		return
	end

	mode = tostring(mode or "")

	if (mode == "") then
		return
	end

	local cvarName = "toolmode_allow_" .. mode

	if (!GetConVar(cvarName)) then
		CreateConVar(cvarName, "1", FCVAR_NOTIFY)
	end
end

function rpg.RegisterStools()
	local swep = weapons.GetStored("gmod_tool")

	if (!swep or !swep.Tool) then
		return false
	end

	local folder = rpg.pluginFolder

	if (!folder) then
		return false
	end

	local registered = false

	for mode, relativePath in pairs(rpg.STOOL_MODES) do
		if (!swep.Tool[mode] or !swep.Tool[mode].ixSf2eStoolRegistered) then
			local tool = ix.meta.tool:Create()
			tool.Mode = mode

			TOOL = tool
			ix.util.Include(folder .. relativePath)
			TOOL = nil

			-- After stool body sets ClientConVar (fixes Helix tools/ timing).
			tool:CreateConVars()
			tool.ixSf2eStoolRegistered = true
			swep.Tool[mode] = tool
			registered = true
		end

		if (swep.Tool[mode]) then
			patchSandboxTool(swep.Tool[mode])
		end

		rpg.EnsureToolAllowConvar(mode)
	end

	rpg.RefreshAllToolguns()

	if (CLIENT and registered) then
		RunConsoleCommand("spawnmenu_reload")
	end

	return registered
end

function rpg.RefreshToolgun(ply)
	if (!IsValid(ply)) then
		return false
	end

	local wep = ply:GetWeapon("gmod_tool")

	if (!IsValid(wep)) then
		wep = ply:GetActiveWeapon()
	end

	if (!IsValid(wep) or wep:GetClass() != "gmod_tool") then
		return false
	end

	local stored = weapons.GetStored("gmod_tool")

	if (!stored or !stored.Tool) then
		return false
	end

	if (wep.Tool == stored.Tool) then
		local isolated = {}

		for key, value in pairs(wep.Tool or stored.Tool) do
			isolated[key] = value
		end

		wep.Tool = isolated
	end

	if (isfunction(wep.InitializeTools)) then
		wep:InitializeTools()
	end

	for mode in pairs(rpg.STOOL_MODES) do
		local proto = stored.Tool[mode]

		if (proto) then
			rpg.InstallToolInstance(wep, ply, mode, proto)
		end
	end

	return true
end

function rpg.RefreshAllToolguns()
	for _, ply in ipairs(player.GetAll()) do
		rpg.RefreshToolgun(ply)
	end
end

hook.Add("CanTool", "ixSf2eHavenStools", function(client, trace, mode)
	if (rpg.STOOL_MODES and rpg.STOOL_MODES[mode]) then
		return IsValid(client) and client:IsAdmin()
	end
end)

if (SERVER) then
	concommand.Add("ix_sf2e_refresh_toolgun", function(ply)
		if (!IsValid(ply)) then
			return
		end

		rpg.RefreshToolgun(ply)
	end)

	hook.Add("WeaponEquip", "ixSf2eRefreshToolgun", function(wep, ply)
		if (IsValid(wep) and wep:GetClass() == "gmod_tool") then
			rpg.RefreshToolgun(ply)
		end
	end)
end
