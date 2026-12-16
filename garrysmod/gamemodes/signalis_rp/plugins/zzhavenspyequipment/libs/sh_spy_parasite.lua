ix.spy = ix.spy or {}

ix.spy.PARASITE_TOOLTIP_LINE = "There is a small device attached."
-- Old awareness subskill flat; mapped via LegacyFlatToRank → Perception (Legendary at 32).
ix.spy.PARASITE_AWARENESS_THRESHOLD = 32

function ix.spy.GetViewerAwarenessSkill(character)
	return ix.spy.GetViewerSubskillTotal(character, "awareness")
end

function ix.spy.CanDetachParasiteDevice(hostItem, client)
	if (!ix.spy.CanDetectParasiteDevice(hostItem, client)) then
		return false
	end

	local character = IsValid(client) and client:GetCharacter()

	return ix.spy.CharacterHasInventoryItem(character, "systems_toolkit")
end

function ix.spy.GetParasiteDeviceID(hostItem)
	return ix.spy.NormalizeItemID(hostItem and hostItem:GetData("spyParasiteDeviceID"))
end

function ix.spy.GetParasiteDeviceItem(hostItem)
	local deviceID = ix.spy.GetParasiteDeviceID(hostItem)

	if (!deviceID) then
		return
	end

	return ix.item.instances[deviceID]
end

function ix.spy.GetParasiteHostItemID(deviceItem)
	return ix.spy.NormalizeItemID(deviceItem and deviceItem:GetData("parasiteHostItemID"))
end

function ix.spy.GetParasiteHostItem(deviceItem)
	local hostID = ix.spy.GetParasiteHostItemID(deviceItem)

	if (!hostID) then
		return
	end

	return ix.item.instances[hostID]
end

function ix.spy.IsParasiteDevice(item)
	return ix.spy.GetParasiteHostItemID(item) != nil
end

function ix.spy.HostItemHasParasite(hostItem)
	return ix.spy.GetParasiteDeviceID(hostItem) != nil
end

function ix.spy.IsParasiteInstaller(client, hostItem)
	if (!IsValid(client) or !hostItem) then
		return false
	end

	local character = client:GetCharacter()
	local charID = character and character:GetID()
	local installerCharID = tonumber(hostItem:GetData("spyParasiteInstallerCharID"))

	if (charID and installerCharID and charID == installerCharID) then
		return true
	end

	return false
end

function ix.spy.CanDetectParasiteDevice(hostItem, client)
	if (!hostItem or !ix.spy.HostItemHasParasite(hostItem)) then
		return false
	end

	client = client or (CLIENT and LocalPlayer() or nil)

	if (IsValid(client) and ix.spy.IsParasiteInstaller(client, hostItem)) then
		return true
	end

	local character

	if (IsValid(client)) then
		character = client:GetCharacter()
	else
		character = ix.spy.GetTooltipViewerCharacter(hostItem)
	end

	return ix.spy.ViewerMeetsRequirement(character, "parasite_detect")
end

ix.spy.PARASITE_DETACH_FUNCTION = {
	name = "Detach Device",
	tip = "Remove the concealed listening device from this item.",
	icon = "icon16/link_break.png",
	OnRun = function(item)
		if (SERVER and IsValid(item.player)) then
			local ok, err = ix.spy.DetachParasiteDevice(item.player, item)

			if (!ok) then
				item.player:Notify(err or "Could not detach the device.")
			end
		end

		return false
	end,
	OnCanRun = function(item)
		item.player = item.player or (CLIENT and LocalPlayer() or nil)

		if (!item.player) then
			return false
		end

		return ix.spy.CanDetachParasiteDevice(item, item.player)
			and ix.spy.PlayerCanAccessItem(item.player, item)
	end,
}

function ix.spy.EnsureParasiteDetachFunction(itemTable)
	if (!itemTable or !ix.spy.PARASITE_DETACH_FUNCTION) then
		return
	end

	itemTable.functions = itemTable.functions or {}
	itemTable.functions.DetachSpyDevice = ix.spy.PARASITE_DETACH_FUNCTION
end

-- Forge instances keep their own functions table, which hides definition actions.
function ix.spy.PrepareItemInventoryAction(item)
	if (!item or !ix.spy.PARASITE_DETACH_FUNCTION or !rawget(item, "functions")) then
		return
	end

	item.functions.DetachSpyDevice = ix.spy.PARASITE_DETACH_FUNCTION
end

function ix.spy.RegisterParasiteHostFunctions()
	for _, itemTable in pairs(ix.item.list) do
		if (itemTable._spyParasiteHostRegistered) then
			continue
		end

		ix.spy.EnsureParasiteDetachFunction(itemTable)
		itemTable._spyParasiteHostRegistered = true
	end
end

hook.Add("InitializedPlugins", "ixSpyParasiteHostFunctions", function()
	ix.spy.RegisterParasiteHostFunctions()
end)

if (CLIENT) then
	hook.Add("CreateItemInteractionMenu", "ixSpyParasiteDetachMenu", function(panel, menu, item)
		if (item) then
			ix.spy.PrepareItemInventoryAction(item)
		end
	end)
end

function ix.spy.ClearParasiteHostData(hostItem)
	if (!hostItem or !hostItem.SetData) then
		return
	end

	hostItem:SetData("spyParasiteDeviceID", nil)
	hostItem:SetData("spyParasiteInstallerCharID", nil)
	hostItem:SetData("spyParasiteInstallerPlayerID", nil)
end

function ix.spy.ClearParasiteDeviceData(deviceItem)
	if (!deviceItem or !deviceItem.SetData) then
		return
	end

	deviceItem:SetData("parasiteHostItemID", nil)
	deviceItem:SetData("adhereMode", nil)
end

function ix.spy.IsSpyParasiteCapableItem(item)
	return istable(item)
		and ix.spy.IsAdherablePlantedDevice(item)
		and !ix.spy.IsParasiteDevice(item)
end

function ix.spy.CanHostSpyParasite(hostItem, deviceItem)
	if (!hostItem or !hostItem.GetID or !ix.spy.IsSpyParasiteCapableItem(deviceItem)) then
		return false
	end

	if (hostItem:GetID() == deviceItem:GetID()) then
		return false
	end

	if (ix.spy.IsAdherablePlantedDevice(hostItem) or ix.spy.IsParasiteDevice(hostItem)) then
		return false
	end

	if (ix.spy.HostItemHasParasite(hostItem)) then
		return false
	end

	return true
end

function ix.spy.ResolveItemWorldPosition(item, depth)
	depth = (depth or 0) + 1

	if (!item or depth > 12) then
		return
	end

	if (IsValid(item.entity)) then
		return item.entity:GetPos()
	end

	local ent = ix.spy.FindItemEntity(item:GetID())

	if (IsValid(ent)) then
		return ent:GetPos()
	end

	local owner = ix.spy.GetItemInventoryOwner(item)

	if (IsValid(owner)) then
		return owner:GetPos()
	end

	local invID = tonumber(item.invID)

	if (!invID or invID <= 0) then
		return
	end

	local inventory = ix.item.inventories[invID]

	if (!inventory) then
		return
	end

	if (inventory.storageInfo and IsValid(inventory.storageInfo.entity)) then
		return inventory.storageInfo.entity:GetPos()
	end

	if (inventory.vars and inventory.vars.isBag) then
		for _, bagItem in pairs(ix.item.instances) do
			if (bagItem.isBag and tonumber(bagItem:GetData("id")) == invID) then
				return ix.spy.ResolveItemWorldPosition(bagItem, depth)
			end
		end
	end

	return nil
end
