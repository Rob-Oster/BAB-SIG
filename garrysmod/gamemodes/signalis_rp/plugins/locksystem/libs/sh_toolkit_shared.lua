-- Shared helpers for Systems Toolkit / Admin Door Tool item functions.
-- OnCanRun executes on the CLIENT for inventory menus, so everything here must work without sv_plugin.lua.

local PLUGIN = PLUGIN

function PLUGIN:GetLockPluginInstance()
	return ix.plugin.list["locksystem"] or ix.plugin.list["doorlocks"]
		or ix.plugin.Get("locksystem") or ix.plugin.Get("doorlocks")
end

--- Doors the toolkit may target (client + server safe; does not call server-only IsValidLockTarget).
function PLUGIN:IsToolkitDoorTarget(ent)
	if (not IsValid(ent)) then return false end
	if (ent:IsDoor()) then return true end

	if (self.IsDSDoorEntity and self:IsDSDoorEntity(ent)) then
		return true
	end

	return false
end

function PLUGIN:IsAdminDoorToolTarget(ent)
	return self:IsToolkitDoorTarget(ent)
end

function PLUGIN:TraceToolkitDoor(client, maxDist)
	if (not IsValid(client)) then return end

	maxDist = maxDist or 128

	local trace = util.TraceLine({
		start = client:GetShootPos(),
		endpos = client:GetShootPos() + client:GetAimVector() * maxDist,
		filter = client,
		mask = MASK_SOLID,
	})

	local ent = trace.Entity

	if (IsValid(ent) and self:IsToolkitDoorTarget(ent)) then
		return ent, trace
	end
end

function PLUGIN:TraceAdminDoorTool(client, maxDist)
	if (not IsValid(client)) then return end

	maxDist = maxDist or 128

	local trace = util.TraceLine({
		start = client:GetShootPos(),
		endpos = client:GetShootPos() + client:GetAimVector() * maxDist,
		filter = client,
		mask = MASK_SOLID,
	})

	local ent = trace.Entity

	if (IsValid(ent) and self:IsAdminDoorToolTarget(ent)) then
		return ent, trace
	end
end

function PLUGIN:DSDoorToolkitLockDestroyed(door)
	if (not IsValid(door) or not self:IsDSDoorEntity(door)) then return false end
	if (not door:GetNWBool("Inaccessible", false)) then return false end

	return door:GetNWBool("DSDoorSparks", false)
end

function PLUGIN:DSDoorToolkitMerelyDisabled(door)
	if (not IsValid(door) or not self:IsDSDoorEntity(door)) then return false end
	if (not door:GetNWBool("Inaccessible", false)) then return false end

	return not door:GetNWBool("DSDoorSparks", false)
end

function PLUGIN:ToolkitCanShowEnableDoor(item)
	local plugin = self
	local client = plugin:ToolkitGetClient(nil, item)
	local character = IsValid(client) and client:GetCharacter() or nil

	if (not plugin:ToolkitItemCanUseFromInventory(item)) then return false end
	if (not character) then return false end

	local door = plugin:TraceToolkitDoor(client)

	if (not plugin:DSDoorToolkitMerelyDisabled(door)) then return false end
	if (door:GetNWBool("InaccessibleAdmin", false)) then return false end

	return plugin:ToolkitCanRepairDSDoor(character, false)
end

function PLUGIN:ToolkitCanShowRepairLockingSystem(item)
	local plugin = self
	local client = plugin:ToolkitGetClient(nil, item)
	local character = IsValid(client) and client:GetCharacter() or nil

	if (not plugin:ToolkitItemCanUseFromInventory(item)) then return false end
	if (not character) then return false end

	local door = plugin:TraceToolkitDoor(client)

	if (not plugin:DSDoorToolkitLockDestroyed(door)) then return false end
	if (door:GetNWBool("InaccessibleAdmin", false)) then return false end

	return plugin:ToolkitCanRepairDSDoor(character, true)
end

--- Client-side menu visibility for Control System Daemon (server re-validates in UseControlSystemDaemon).
function PLUGIN:DaemonCanShowDestroy(item)
	local client = self:ToolkitGetClient(nil, item)
	local character = IsValid(client) and client:GetCharacter() or nil

	if (not self:ToolkitItemCanUseFromInventory(item)) then return false end
	if (not character) then return false end

	local door = self:TraceToolkitDoor(client)

	if (not IsValid(door) or not self:IsDSDoorEntity(door)) then return false end
	if (door:GetNWBool("Inaccessible", false)) then return false end

	return self:GetSubskillDisplayTotal(character, "hacking") >= (self.DAEMON_HACK_SKILL_MIN or 5)
end

if (SERVER) then
	function PLUGIN:UseControlSystemDaemon(client, door, item)
		if (not IsValid(client) or not IsValid(door) or not self.IsDSDoor or not self:IsDSDoor(door)) then return false end

		local character = client:GetCharacter()

		if (not character) then return false end

		if (door:GetNWBool(self.DS_DOOR_NW_INACCESSIBLE or "Inaccessible", false)) then
			client:Notify("This door's locking system is already disabled or destroyed.")
			return false
		end

		local hacking = self:GetSubskillDisplayTotal(character, "hacking")
		local skillMin = self.DAEMON_HACK_SKILL_MIN or 5

		if (hacking < skillMin) then
			client:Notify(string.format("Not enough hacking. (Need %d)", skillMin))
			return false
		end

		if (not self.RunToolkitTimedAction or not self.DSDoorToolkitDisable) then
			client:Notify("Door locks system is not ready.")
			return false
		end

		local destroyTime = self.DAEMON_DESTROY_TIME or 5

		self:RunToolkitTimedAction(client, door, destroyTime, "Injecting control daemon...", function(ply, ent)
			if (not self:DSDoorToolkitDisable(ent, true)) then return end

			ply:Notify("Locking system destroyed.")

			if (item and item.Remove) then
				item:Remove()
			end

			if (self.LogLock and self.BuildLockLog) then
				self:LogLock(ply, self:BuildLockLog("DAEMON_DESTROY", ent, "skill", skillMin))
			end
		end)

		return true
	end
end

function PLUGIN:GetSubskillDisplayTotal(character, subskillKey)
	if (not character) then return 0 end

	local rpg = ix.haven and ix.haven.rpg or nil

	if (rpg and rpg.ComputeDisplayStatTotal and rpg.subskills and rpg.subskills.list) then
		local def = rpg.subskills.list[subskillKey]

		if (def) then
			local _, total = rpg.ComputeDisplayStatTotal(character, "subskill", subskillKey, def)

			return math.max(math.floor(tonumber(total) or 0), 0)
		end
	end

	if (character.GetSubskill) then
		return math.max(math.floor(tonumber(character:GetSubskill(subskillKey, 0)) or 0), 0)
	end

	return 0
end

PLUGIN.TOOLKIT_REPAIR_SUBSKILL_MIN = 20
PLUGIN.DAEMON_HACK_SKILL_MIN = 5
PLUGIN.DAEMON_DESTROY_TIME = 5

--- True if the character can enable/repair an inaccessible DS door with the Systems Toolkit.
function PLUGIN:ToolkitCanRepairDSDoor(character, wantFullRepair)
	if (not character) then return false end

	local repair = self:GetSubskillDisplayTotal(character, "repair")

	if (repair >= self.TOOLKIT_REPAIR_SUBSKILL_MIN) then
		return true
	end

	local hacking = self:GetSubskillDisplayTotal(character, "hacking")
	local systems = self:GetSubskillDisplayTotal(character, "systems")
	local skillReq = wantFullRepair and 30 or 15

	return hacking >= skillReq or systems >= skillReq
end

function PLUGIN:ToolkitItemCanUseFromInventory(item)
	return item and not IsValid(item.entity)
end

function PLUGIN:ToolkitGetClient(client, item)
	if (IsValid(client)) then return client end
	if (item and IsValid(item.player)) then return item.player end

	return LocalPlayer()
end

local function toolkitHackDoorVisible(item)
	local client = PLUGIN:ToolkitGetClient(nil, item)
	local character = IsValid(client) and client:GetCharacter() or nil

	if (not PLUGIN:ToolkitItemCanUseFromInventory(item)) then return false end
	if (not character) then return false end

	local door = PLUGIN:TraceToolkitDoor(client)

	if (not IsValid(door)) then return false end

	if (PLUGIN:IsDSDoorEntity(door) and door:GetNWBool("Inaccessible", false)) then
		return false
	end

	return true, door, PLUGIN:GetSubskillDisplayTotal(character, "hacking")
end

--- Client-side menu visibility for Hack Unlock (server re-validates in ToolkitHackDoor).
function PLUGIN:ToolkitCanShowHackUnlock(item)
	local visible, door, hacking = toolkitHackDoorVisible(item)

	if (not visible) then return false end
	if (hacking < 10) then return false end

	if (door:GetNWBool("Locked", false)) then return true end

	-- Map doors with digilock/deadlock may not network Locked; server validates state.
	return not (self.IsDSDoorEntity and self:IsDSDoorEntity(door))
end

--- Client-side menu visibility for Hack Lock (server re-validates in ToolkitHackDoor).
function PLUGIN:ToolkitCanShowHackLock(item)
	local visible, door, hacking = toolkitHackDoorVisible(item)

	if (not visible) then return false end
	if (hacking < 15) then return false end

	if (not door:GetNWBool("Locked", false)) then return true end

	-- Map doors with digilock/deadlock may not network Locked; server validates state.
	return not (self.IsDSDoorEntity and self:IsDSDoorEntity(door))
end
