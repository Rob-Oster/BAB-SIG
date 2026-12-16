ITEM.name = "Systems Toolkit"
ITEM.description = "A portable toolkit for diagnosing and manipulating control systems."
ITEM.category = "Tools"
ITEM.model = "models/illusion/eftcontainers/wirelesstransmitter.mdl"

ITEM.weight = 0.2
ITEM.width = 1
ITEM.height = 1

local function getPlugin(item)
	local plugin = ix.plugin.Get("locksystem") or ix.plugin.Get("doorlocks")

	if (plugin and plugin.TraceToolkitDoor) then
		return plugin
	end

	if (PLUGIN and PLUGIN.TraceToolkitDoor) then
		return PLUGIN
	end

	return plugin
end

ITEM.functions.HackUnlock = {
	name = "Hack Unlock",
	icon = "icon16/lock_open.png",
	OnCanRun = function(item)
		local plugin = getPlugin(item)

		return plugin and plugin.ToolkitCanShowHackUnlock and plugin:ToolkitCanShowHackUnlock(item) or false
	end,
	OnRun = function(item)
		if (not SERVER) then return false end

		local client = item.player
		local plugin = getPlugin(item)
		local door = plugin and plugin:TraceToolkitDoor(client)

		if (not plugin or not IsValid(door)) then return false end

		plugin:ToolkitHackDoor(client, door, false)

		return false
	end,
}

ITEM.functions.HackLock = {
	name = "Hack Lock",
	icon = "icon16/lock.png",
	OnCanRun = function(item)
		local plugin = getPlugin(item)

		return plugin and plugin.ToolkitCanShowHackLock and plugin:ToolkitCanShowHackLock(item) or false
	end,
	OnRun = function(item)
		if (not SERVER) then return false end

		local client = item.player
		local plugin = getPlugin(item)
		local door = plugin and plugin:TraceToolkitDoor(client)

		if (not plugin or not IsValid(door)) then return false end

		plugin:ToolkitHackDoor(client, door, true)

		return false
	end,
}

ITEM.functions.DisableDoor = {
	name = "Disable Door",
	icon = "icon16/wrench.png",
	OnCanRun = function(item)
		local plugin = getPlugin(item)
		local client = plugin and plugin.ToolkitGetClient and plugin:ToolkitGetClient(nil, item)

		if (not plugin or not plugin.ToolkitItemCanUseFromInventory or not plugin:ToolkitItemCanUseFromInventory(item)) then return false end
		if (not IsValid(client) or not client:GetCharacter()) then return false end

		local door = plugin:TraceToolkitDoor(client)

		if (not IsValid(door) or not plugin.IsDSDoorEntity or not plugin:IsDSDoorEntity(door)) then return false end
		if (door:GetNWBool("Inaccessible", false)) then return false end

		return plugin:GetSubskillDisplayTotal(client:GetCharacter(), "hacking") >= 15
	end,
	OnRun = function(item)
		if (not SERVER) then return false end

		local client = item.player
		local plugin = getPlugin(item)
		local door = plugin and plugin:TraceToolkitDoor(client)

		if (not plugin or not IsValid(door)) then return false end

		plugin:ToolkitDisableDSDoor(client, door, false)

		return false
	end,
}

ITEM.functions.DestroyLockingSystem = {
	name = "Destroy Locking System",
	icon = "icon16/cancel.png",
	OnCanRun = function(item)
		local plugin = getPlugin(item)
		local client = plugin and plugin.ToolkitGetClient and plugin:ToolkitGetClient(nil, item)

		if (not plugin or not plugin.ToolkitItemCanUseFromInventory or not plugin:ToolkitItemCanUseFromInventory(item)) then return false end
		if (not IsValid(client) or not client:GetCharacter()) then return false end

		local door = plugin:TraceToolkitDoor(client)

		if (not IsValid(door) or not plugin.IsDSDoorEntity or not plugin:IsDSDoorEntity(door)) then return false end
		if (door:GetNWBool("Inaccessible", false)) then return false end

		return plugin:GetSubskillDisplayTotal(client:GetCharacter(), "hacking") >= 30
	end,
	OnRun = function(item)
		if (not SERVER) then return false end

		local client = item.player
		local plugin = getPlugin(item)
		local door = plugin and plugin:TraceToolkitDoor(client)

		if (not plugin or not IsValid(door)) then return false end

		plugin:ToolkitDisableDSDoor(client, door, true)

		return false
	end,
}

ITEM.functions.EnableDoor = {
	name = "Enable Door",
	icon = "icon16/lock_open.png",
	OnCanRun = function(item)
		local plugin = getPlugin(item)

		return plugin and plugin.ToolkitCanShowEnableDoor and plugin:ToolkitCanShowEnableDoor(item) or false
	end,
	OnRun = function(item)
		if (not SERVER) then return false end

		local client = item.player
		local plugin = getPlugin(item)
		local door = plugin and plugin:TraceToolkitDoor(client)

		if (not plugin or not IsValid(door)) then return false end

		plugin:ToolkitRepairDSDoor(client, door, false)

		return false
	end,
}

ITEM.functions.RepairLockingSystem = {
	name = "Repair Locking System",
	icon = "icon16/wrench_orange.png",
	OnCanRun = function(item)
		local plugin = getPlugin(item)

		return plugin and plugin.ToolkitCanShowRepairLockingSystem and plugin:ToolkitCanShowRepairLockingSystem(item) or false
	end,
	OnRun = function(item)
		if (not SERVER) then return false end

		local client = item.player
		local plugin = getPlugin(item)
		local door = plugin and plugin:TraceToolkitDoor(client)

		if (not plugin or not IsValid(door)) then return false end

		plugin:ToolkitRepairDSDoor(client, door, true)

		return false
	end,
}
