
ITEM.name = "Glowstick"
ITEM.model = Model("models/eternalis/items/technical/glowstick.mdl")
ITEM.description = "A small, disposable light source that can be activated by bending the stick."
ITEM.skin = 0

ITEM.weight = 0.1

local glowstickLife = 60 * 60 * 4
local glowstickFadeRatio = 0.5
local glowstickBrightness = 1
local glowstickRange = 256 * 7

-- Everything is derived from the item's "stopIn" timestamp, so nothing has to poll:
--   * Server: one player netvar (ixGlowstickStopIn = latest stopIn of a lit glowstick in their
--     main inventory) written only when an item is activated, moved, removed, or a character
--     loads. Dropped glowsticks get a single expiry timer to swap their skin.
--   * Client: draws the lights itself and works out fade/expiry from CurTime().

local function IntensityFromStop(stopIn)
	local remaining = math.max(0, (tonumber(stopIn) or 0) - CurTime())

	if (remaining <= 0) then
		return 0
	end

	local fadeDuration = glowstickLife * glowstickFadeRatio

	if (remaining >= fadeDuration) then
		return 1
	end

	return remaining / fadeDuration
end

local function GetGlowstickIntensity(item)
	if (!item or !item:GetData("activated")) then
		return 0
	end

	return IntensityFromStop(item:GetData("stopIn", 0))
end

local function IsGlowstickLit(item)
	return GetGlowstickIntensity(item) > 0
end

function ITEM:GetSkin()
	return IsGlowstickLit(self) and 1 or 0
end

local QueueCarrierRefresh = function() end

if (SERVER) then
	-- Remove lights/timers left by the old polling version on a live reload.
	timer.Remove("GlowstickChecks")

	if (istable(ixGlowstickLights)) then
		for _, light in pairs(ixGlowstickLights) do
			if (IsValid(light)) then
				light:Remove()
			end
		end

		ixGlowstickLights = nil
	end

	local function RefreshCarrier(client)
		if (!IsValid(client)) then
			return
		end

		local character = client:GetCharacter()
		local inventory = character and character:GetInventory()
		local latest = 0

		if (inventory) then
			-- onlyMain: glowsticks packed inside bags don't light the wearer.
			for _, item in pairs(inventory:GetItems(true)) do
				if (item.uniqueID == "glowstick" and item:GetData("activated")) then
					local stopIn = tonumber(item:GetData("stopIn", 0)) or 0

					if (stopIn > latest) then
						latest = stopIn
					end
				end
			end
		end

		local value = latest > CurTime() and latest or nil

		-- Helix broadcasts on every SetNetVar call, so only write real changes.
		if (client:GetNetVar("ixGlowstickStopIn") != value) then
			client:SetNetVar("ixGlowstickStopIn", value)
		end
	end

	local queued = {}

	-- Deferred a tick so slot tables have settled; several events in one tick cost one scan.
	QueueCarrierRefresh = function(client)
		if (!IsValid(client) or !client:IsPlayer() or queued[client]) then
			return
		end

		queued[client] = true

		timer.Simple(0, function()
			queued[client] = nil
			RefreshCarrier(client)
		end)
	end

	local function InventoryOwner(inventory)
		if (istable(inventory) and inventory.GetOwner) then
			local owner = inventory:GetOwner()

			if (IsValid(owner) and owner:IsPlayer()) then
				return owner
			end
		end
	end

	local function SyncWorldEntity(item, entity)
		if (!IsValid(entity)) then
			return
		end

		local intensity = GetGlowstickIntensity(item)

		entity:SetSkin(intensity > 0 and 1 or 0)

		local timerID = "ixGlowstickExpire" .. item:GetID()

		if (intensity <= 0) then
			timer.Remove(timerID)
			return
		end

		local remaining = (tonumber(item:GetData("stopIn", 0)) or 0) - CurTime()

		timer.Create(timerID, math.max(remaining, 0.1), 1, function()
			if (IsValid(entity)) then
				entity:SetSkin(0)
			end
		end)
	end

	function ITEM:OnEntityCreated(entity)
		SyncWorldEntity(self, entity)
	end

	function ITEM:OnTransferred(oldInventory, newInventory)
		QueueCarrierRefresh(InventoryOwner(oldInventory))
		QueueCarrierRefresh(InventoryOwner(newInventory))
	end

	hook.Add("InventoryItemRemoved", "ixGlowstickCarry", function(inventory, item)
		if (item and item.uniqueID == "glowstick") then
			QueueCarrierRefresh(InventoryOwner(inventory))
		end
	end)

	hook.Add("PlayerLoadedCharacter", "ixGlowstickCarry", function(client)
		QueueCarrierRefresh(client)
	end)
end

if (CLIENT) then
	function ITEM:PaintOver(item, w, h)
		if (IsGlowstickLit(item)) then
			surface.SetDrawColor(255, 255, 255, 255)
			surface.DrawRect(w - 14, h - 14, 8, 8)
		end
	end

	local MAX_LIGHTS = 12
	local SCAN_INTERVAL = 1
	local LIGHT_RANGE_SQR = 4096 * 4096
	local WORLD_INDEX = 0x10000
	local PLAYER_INDEX = 0x20000

	local activeLights = {}
	local nextScan = 0

	local function ApplyLight(index, position, viewDist, intensity)
		local dlight = DynamicLight(index, false)

		if (!dlight) then
			return
		end

		dlight.pos = position
		dlight.r = 255
		dlight.g = 255
		dlight.b = 255
		dlight.brightness = math.max(0.1, glowstickBrightness * intensity)
		dlight.decay = 1000
		dlight.size = math.max(0, (glowstickRange - (viewDist / 8)) * intensity)
		dlight.dietime = CurTime() + 1
	end

	-- Once a second: pick the nearest lit glowsticks (world items + carriers).
	local function ScanLights(localPlayer)
		local origin = localPlayer:GetPos()
		local candidates = {}

		for _, entity in ipairs(ents.FindByClass("ix_item")) do
			if (entity:IsDormant()) then
				continue
			end

			local data = entity:GetNetVar("data")

			if (!data or !data.activated or IntensityFromStop(data.stopIn) <= 0) then
				continue
			end

			local itemTable = entity:GetItemTable()

			if (!itemTable or itemTable.uniqueID != "glowstick") then
				continue
			end

			local distSqr = origin:DistToSqr(entity:GetPos())

			if (distSqr <= LIGHT_RANGE_SQR) then
				candidates[#candidates + 1] = {entity = entity, stopIn = data.stopIn, distSqr = distSqr, world = true}
			end
		end

		for _, client in player.Iterator() do
			local stopIn = client:GetNetVar("ixGlowstickStopIn")

			if (!stopIn or stopIn <= CurTime() or (client != localPlayer and client:IsDormant())) then
				continue
			end

			local distSqr = origin:DistToSqr(client:GetPos())

			if (distSqr <= LIGHT_RANGE_SQR) then
				candidates[#candidates + 1] = {entity = client, stopIn = stopIn, distSqr = distSqr}
			end
		end

		if (#candidates > MAX_LIGHTS) then
			table.sort(candidates, function(a, b) return a.distSqr < b.distSqr end)

			for i = #candidates, MAX_LIGHTS + 1, -1 do
				candidates[i] = nil
			end
		end

		activeLights = candidates
	end

	hook.Add("Think", "GlowstickLights", function()
		local localPlayer = LocalPlayer()

		if (!IsValid(localPlayer)) then
			return
		end

		if (CurTime() >= nextScan) then
			nextScan = CurTime() + SCAN_INTERVAL
			ScanLights(localPlayer)
		end

		if (#activeLights == 0) then
			return
		end

		local origin = localPlayer:GetPos()

		-- Only position updates per frame, for at most MAX_LIGHTS entries.
		for _, light in ipairs(activeLights) do
			local entity = light.entity

			if (!IsValid(entity)) then
				continue
			end

			local intensity = IntensityFromStop(light.stopIn)

			if (intensity <= 0) then
				continue
			end

			local position = entity:GetPos() + (light.world and Vector(0, 0, 2) or Vector(0, 0, 36))
			local index = (light.world and WORLD_INDEX or PLAYER_INDEX) + entity:EntIndex()

			ApplyLight(index, position, origin:Distance(position), intensity)
		end
	end)

	local function ShowsCarryingLitGlowstick(client)
		local stopIn = IsValid(client) and client:GetNetVar("ixGlowstickStopIn")

		return stopIn and stopIn > CurTime()
	end

	-- Schema:PopulateCharacterInfo returns true, which skips hook.Add callbacks on
	-- PopulateCharacterInfo; the schema re-broadcasts this one for extra look-at rows.
	hook.Remove("PopulateCharacterInfo", "ixGlowstickChemlightTooltip")
	hook.Add("PopulateCharacterLookInfo", "ixGlowstickChemlightTooltip", function(client, character, tooltip)
		if (!IsValid(tooltip) or !ShowsCarryingLitGlowstick(client)) then
			return
		end

		local panel = tooltip:AddRowAfter("name", "chemlight")
		panel:SetBackgroundColor(Color(120, 195, 255, 255))
		panel:SetText("This person is carrying a lit chemlight.")
		panel:SizeToContents()
	end)
end

ITEM.functions.Activate = {
	name = "Activate",
	tip = "activateTip",
	icon = "icon16/tick.png",
	OnRun = function(item)
		item:SetData("activated", true)
		item:SetData("stopIn", CurTime() + glowstickLife)
		QueueCarrierRefresh(item.player)

		return false
	end,
	OnCanRun = function(item)
		return !IsValid(item.entity) and IsValid(item.player) and !IsGlowstickLit(item) and item:GetData("usedup", false) != true
	end
}
