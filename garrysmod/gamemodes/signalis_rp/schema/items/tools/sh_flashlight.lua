ITEM.name = "Handheld Flashlight"
ITEM.description = "A heavy handheld flashlight. It's powered by internal batteries and it's heavy enough to bludgeon someone with."
ITEM.model = "models/yukon/cod/props/military/cod_flashlight.mdl"
ITEM.width = 3
ITEM.height = 1
ITEM.category = "Tools"
ITEM.weight = 3.1 -- ~Maglite weight in kg (approx.)
ITEM.exRender = true
ITEM.iconCam = {
	pos = Vector(113.18, 94.97, 74.37),
	ang = Angle(25, 220, 90),
	fov = 5
}

local DATA_KEY = "flashlightOn"
local BACKPACK_NOTIFY = "Handheld flashlights cannot work from backpacks!"

if (CLIENT) then
	function ITEM:PaintOver(item, w, h)
		if (item:GetData(DATA_KEY, false)) then
			surface.SetDrawColor(110, 255, 110, 100)
		else
			surface.SetDrawColor(255, 110, 110, 100)
		end

		surface.DrawRect(w - 14, h - 14, 8, 8)
	end
end

if SERVER then
	ix.maglite = ix.maglite or {}
	ix.maglite.activeByPlayer = ix.maglite.activeByPlayer or {} -- [ply] = { [itemID] = true }

	local function getMainInventory(ply)
		if not IsValid(ply) then return nil end

		local char = ply.GetCharacter and ply:GetCharacter()
		if not char then return nil end

		return char.GetInventory and char:GetInventory() or nil
	end

	local function isItemInMainInventory(item, ply)
		if not item or not item.id or not IsValid(ply) then return false end

		local ent = item.GetEntity and item:GetEntity() or nil
		if IsValid(ent) then return false end

		local mainInv = getMainInventory(ply)
		if not mainInv or not mainInv.GetID then return false end
		if item.invID ~= mainInv:GetID() then return false end

		local inv = ix.item.inventories and ix.item.inventories[item.invID]
		if not inv or not inv.GetItemByID then return false end

		return inv:GetItemByID(item.id) == item
	end

	local function getItemOwner(item)
		if not item then return nil end

		if IsValid(item.player) then
			return item.player
		end

		if item.GetOwner then
			local owner = item:GetOwner()
			if IsValid(owner) then
				return owner
			end
		end

		local inv = ix.item.inventories and ix.item.inventories[item.invID]
		if inv and inv.GetOwner then
			local owner = inv:GetOwner()
			if IsValid(owner) then
				return owner
			end
		end

		return nil
	end

	local function unregisterItemForPlayer(ply, itemID)
		local bucket = ix.maglite.activeByPlayer[ply]
		if bucket then
			bucket[itemID] = nil

			if next(bucket) == nil then
				ix.maglite.activeByPlayer[ply] = nil
			end
		end
	end

	local function forceFlashlight(ply, enabled)
		if not IsValid(ply) then return end

		ply.ixMagliteBypass = true

		if enabled then
			ply:AllowFlashlight(true)
		end

		ply:Flashlight(enabled and true or false)

		if not enabled then
			local bucket = ix.maglite.activeByPlayer[ply]
			if not bucket or next(bucket) == nil then
				ply:AllowFlashlight(false)
			end
		end

		timer.Simple(0, function()
			if IsValid(ply) then
				ply.ixMagliteBypass = nil
			end
		end)
	end

	local function syncPlayerFlashlight(ply)
		if not IsValid(ply) then return end

		local bucket = ix.maglite.activeByPlayer[ply]
		if not bucket then
			forceFlashlight(ply, false)
			return
		end

		local shouldBeOn = false

		for itemID, _ in pairs(bucket) do
			local item = ix.item.instances[itemID]
			if item and item.GetData and item:GetData(DATA_KEY, false) and isItemInMainInventory(item, ply) then
				shouldBeOn = true
			else
				bucket[itemID] = nil

				if item and item.SetData then
					item:SetData(DATA_KEY, false)
				end
			end
		end

		if next(bucket) == nil then
			ix.maglite.activeByPlayer[ply] = nil
		end

		forceFlashlight(ply, shouldBeOn)
	end

	local function stopThinkTimer(itemID)
		timer.Remove("ixMagliteThink_" .. tostring(itemID))
	end

	local function turnOffFromBackpack(item, ply)
		if not item or not item:GetData(DATA_KEY, false) then return end

		item:SetData(DATA_KEY, false)
		stopThinkTimer(item.id)

		if IsValid(ply) then
			unregisterItemForPlayer(ply, item.id)
			syncPlayerFlashlight(ply)
			ply:Notify(BACKPACK_NOTIFY)
		end
	end

	local function startThinkTimer(itemID)
		stopThinkTimer(itemID)

		timer.Create("ixMagliteThink_" .. tostring(itemID), 0.5, 0, function()
			local item = ix.item.instances[itemID]
			if not item then
				stopThinkTimer(itemID)
				return
			end

			if not item.GetData or not item:GetData(DATA_KEY, false) then
				stopThinkTimer(itemID)
				return
			end

			local owner = getItemOwner(item)
			if not IsValid(owner) or not isItemInMainInventory(item, owner) then
				turnOffFromBackpack(item, owner)
				return
			end

			syncPlayerFlashlight(owner)
		end)
	end

	ix.maglite.DATA_KEY = DATA_KEY
	ix.maglite.GetItemOwner = getItemOwner
	ix.maglite.IsItemInMainInventory = isItemInMainInventory
	ix.maglite.ForceFlashlight = forceFlashlight
	ix.maglite.SyncPlayerFlashlight = syncPlayerFlashlight
	ix.maglite.UnregisterItemForPlayer = unregisterItemForPlayer
	ix.maglite.StartThinkTimer = startThinkTimer
	ix.maglite.StopThinkTimer = stopThinkTimer
	ix.maglite.TurnOffFromBackpack = turnOffFromBackpack

	hook.Add("PlayerDisconnected", "ixMaglite_CleanupDisconnect", function(ply)
		ix.maglite.activeByPlayer[ply] = nil
	end)

	hook.Add("CharacterLoaded", "ixMaglite_CharLoadedOff", function(char)
		local ply = char and char.GetPlayer and char:GetPlayer()
		if not IsValid(ply) then return end

		ix.maglite.activeByPlayer[ply] = nil
		forceFlashlight(ply, false)
	end)
end

ITEM.functions.TurnOn = {
	name = "Turn on",
	icon = "icon16/lightbulb.png",
	OnCanRun = function(item)
		return not IsValid(item.entity) and item:GetData(DATA_KEY, false) != true
	end,
	OnRun = function(item)
		local ply = item.player
		if not IsValid(ply) then return false end

		if not ix.maglite or not ix.maglite.IsItemInMainInventory or not ix.maglite.IsItemInMainInventory(item, ply) then
			ply:Notify(BACKPACK_NOTIFY)
			return false
		end

		item:SetData(DATA_KEY, true)

		local bucket = ix.maglite.activeByPlayer[ply] or {}
		ix.maglite.activeByPlayer[ply] = bucket
		bucket[item.id] = true

		ix.maglite.ForceFlashlight(ply, true)
		ix.maglite.StartThinkTimer(item.id)

		return false
	end
}

ITEM.functions.TurnOff = {
	name = "Turn off",
	icon = "icon16/lightbulb_off.png",
	OnCanRun = function(item)
		return not IsValid(item.entity) and item:GetData(DATA_KEY, false) == true
	end,
	OnRun = function(item)
		item:SetData(DATA_KEY, false)

		if ix.maglite and ix.maglite.StopThinkTimer then
			ix.maglite.StopThinkTimer(item.id)
		end

		local ply = item.player
		if not IsValid(ply) and ix.maglite and ix.maglite.GetItemOwner then
			ply = ix.maglite.GetItemOwner(item)
		end

		if IsValid(ply) and ix.maglite then
			ix.maglite.UnregisterItemForPlayer(ply, item.id)
			ix.maglite.SyncPlayerFlashlight(ply)
		end

		return false
	end
}

ITEM:Hook("drop", function(item)
	if (item:GetData(DATA_KEY, false) and SERVER and ix.maglite) then
		local ply = item.player or (ix.maglite.GetItemOwner and ix.maglite.GetItemOwner(item))
		item:SetData(DATA_KEY, false)
		ix.maglite.StopThinkTimer(item.id)

		if IsValid(ply) then
			ix.maglite.UnregisterItemForPlayer(ply, item.id)
			ix.maglite.SyncPlayerFlashlight(ply)
		end
	end
end)

function ITEM:OnTransferred(curInv, inventory)
	if (CLIENT or not self:GetData(DATA_KEY, false)) then return end
	if not ix.maglite then return end

	local ply = self.player or (ix.maglite.GetItemOwner and ix.maglite.GetItemOwner(self))

	if not IsValid(ply) and isfunction(curInv.GetOwner) then
		ply = curInv:GetOwner()
	end

	if not IsValid(ply) then return end

	local mainInv = ply:GetCharacter() and ply:GetCharacter():GetInventory()
	if mainInv and inventory and inventory.GetID and inventory:GetID() == mainInv:GetID() then
		return
	end

	ix.maglite.TurnOffFromBackpack(self, ply)
end
