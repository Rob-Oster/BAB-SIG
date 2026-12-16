local VENDOR_EDIT_MESSAGE = "ixvendoredit"
local VENDOR_TRADE_MESSAGE = "ixvendortrade"

-- Stored on vendor.items[uniqueID] as a string key (alongside Helix VENDOR_* indices).
local VENDOR_FLUID = "fluid"
local VOLUME_EPS = 0.0005

---------------------------------------------------------------------------
-- Shared fluid helpers
---------------------------------------------------------------------------

function ix.currency.GetVendorPrice(entity, uniqueID, selling)
	if (!IsValid(entity)) then
		return 0
	end

	local price = ix.item.list[uniqueID] and entity.items[uniqueID] and
		entity.items[uniqueID][VENDOR_PRICE] or ix.item.list[uniqueID].price or 0

	if (selling) then
		price = ix.currency.NormalizeAmount(price * (entity.scale or 0.5))
	else
		price = ix.currency.NormalizeAmount(price)
	end

	return price
end

local function NormalizeSubstanceID(value)
	if (value == nil) then
		return nil
	end

	local out = string.Trim(tostring(value))

	if (out == "") then
		return nil
	end

	return string.lower(out)
end

local function RoundVolume(liters)
	return math.floor((tonumber(liters) or 0) * 1000 + 0.5) / 1000
end

local function ItemDef(uniqueID)
	return ix.item.list[uniqueID]
end

local function IsFluidUniqueID(uniqueID)
	local def = ItemDef(uniqueID)

	return def and ix.thermo and ix.thermo.IsThermoContainer and ix.thermo.IsThermoContainer(def)
end

--- @return table|nil { substance = string|nil, volume = number, require = bool, configured = bool }
local function GetVendorFluidConfig(entity, uniqueID)
	if (!IsValid(entity) or !entity.items or !entity.items[uniqueID]) then
		return nil
	end

	local raw = entity.items[uniqueID][VENDOR_FLUID]

	if (!istable(raw)) then
		return nil
	end

	-- Ignore placeholder / legacy empty tables that never configured fluid.
	if (raw.substance == nil and raw.volume == nil and raw.require ~= true) then
		return nil
	end

	local substance = NormalizeSubstanceID(raw.substance)
	local volume = tonumber(raw.volume)
	local capacity = 0
	local def = ItemDef(uniqueID)

	if (def and ix.thermo and ix.thermo.GetCapacityLiters) then
		capacity = ix.thermo.GetCapacityLiters(def)
	else
		capacity = tonumber(def and def.fluidCapacity) or 0
	end

	if (volume == nil) then
		volume = substance and capacity or 0
	end

	volume = math.Clamp(RoundVolume(volume), 0, math.max(capacity, 0))

	if (volume <= 0) then
		substance = nil
	end

	return {
		substance = substance,
		volume = volume,
		require = raw.require == true,
		configured = true,
		capacity = capacity,
	}
end

--- Default contents when the vendor has no fluid override (restores full defaults).
local function BuildDefaultPurchaseFluid(uniqueID)
	if (ix.thermo and ix.thermo.BuildDefaultFullSpawnData) then
		return ix.thermo.BuildDefaultFullSpawnData(uniqueID)
	end

	local def = ItemDef(uniqueID)

	if (!def or !IsFluidUniqueID(uniqueID)) then
		return nil
	end

	local capacity = 0

	if (ix.thermo and ix.thermo.GetCapacityLiters) then
		capacity = ix.thermo.GetCapacityLiters(def)
	else
		capacity = tonumber(def.fluidCapacity) or 0
	end

	if (capacity <= 0) then
		return nil
	end

	return {
		currentlyStored = nil,
		currentVolume = 0,
	}
end

--- Spawn data when the player buys from the vendor.
function ix.currency.BuildVendorPurchaseSpawnData(entity, uniqueID)
	if (!IsFluidUniqueID(uniqueID)) then
		return nil
	end

	local def = ItemDef(uniqueID)
	local capacity = 0

	if (def and ix.thermo and ix.thermo.GetCapacityLiters) then
		capacity = ix.thermo.GetCapacityLiters(def)
	else
		capacity = tonumber(def and def.fluidCapacity) or 0
	end

	local cfg = GetVendorFluidConfig(entity, uniqueID)

	if (!cfg) then
		return BuildDefaultPurchaseFluid(uniqueID)
	end

	local data = {}

	if (!cfg.substance or cfg.volume <= 0) then
		-- Configured override with no substance means "sell empty containers".
		data.currentlyStored = nil
		data.currentVolume = 0
		return data
	end

	if (ix.thermo.GetSubstance and !ix.thermo.GetSubstance(cfg.substance)) then
		return BuildDefaultPurchaseFluid(uniqueID)
	end

	if (ix.thermo.ItemCanStoreSubstance and !ix.thermo.ItemCanStoreSubstance(def, cfg.substance)) then
		return BuildDefaultPurchaseFluid(uniqueID)
	end

	data.currentlyStored = cfg.substance
	data.currentVolume = math.Clamp(cfg.volume, 0, capacity)

	return data
end

local BuildPurchaseSpawnData = ix.currency.BuildVendorPurchaseSpawnData

local function GetInstanceFluid(item)
	if (!item or !ix.thermo) then
		return nil, 0
	end

	local volume = RoundVolume(ix.thermo.GetCurrentVolume and ix.thermo.GetCurrentVolume(item) or 0)
	local substance = nil

	if (volume > VOLUME_EPS) then
		substance = NormalizeSubstanceID(ix.thermo.GetStoredSubstanceID and ix.thermo.GetStoredSubstanceID(item))
	end

	return substance, volume
end

local function FluidFingerprint(substance, volume)
	if (!substance or volume <= VOLUME_EPS) then
		return "empty"
	end

	return string.format("%s|%.3f", substance, RoundVolume(volume))
end

local function FormatFluidLabel(substance, volume, capacity)
	if (!substance or volume <= VOLUME_EPS) then
		return "Empty"
	end

	local name = substance

	if (ix.thermo and ix.thermo.GetSubstance) then
		local sub = ix.thermo.GetSubstance(substance)

		if (sub and sub.name) then
			name = sub.name
		end
	end

	local volText

	if (ix.thermo and ix.thermo.FormatVolume) then
		volText = ix.thermo.FormatVolume(volume)
	else
		volText = string.format("%.2f L", volume)
	end

	if (capacity and capacity > 0 and volume + VOLUME_EPS >= capacity) then
		return string.format("%s (full, %s)", name, volText)
	end

	return string.format("%s (%s)", name, volText)
end

local function ItemMatchesVendorRequire(item, entity, uniqueID)
	local cfg = GetVendorFluidConfig(entity, uniqueID)

	if (!cfg or !cfg.require) then
		return true
	end

	local capacity = cfg.capacity or (tonumber(ItemDef(uniqueID).fluidCapacity) or 0)
	local substance, volume = GetInstanceFluid(item)

	if (volume + VOLUME_EPS < capacity) then
		return false
	end

	local want = cfg.substance

	if (!want) then
		want = NormalizeSubstanceID(ItemDef(uniqueID).currentlyStored or ItemDef(uniqueID).defaultSubstance)
	end

	if (!want) then
		return substance != nil
	end

	return substance == want
end

local function MakeFluidTooltipProxy(uniqueID, data)
	local def = ItemDef(uniqueID)

	if (!def) then
		return nil
	end

	local proxy = {
		uniqueID = uniqueID,
		data = istable(data) and data or {},
	}

	setmetatable(proxy, {
		__index = def,
	})

	function proxy:GetData(key, default)
		if (self.data[key] != nil) then
			return self.data[key]
		end

		return default
	end

	function proxy:GetName()
		if (def.GetName) then
			return def:GetName()
		end

		return L(def.name)
	end

	function proxy:GetModel()
		if (def.GetModel) then
			return def:GetModel()
		end

		return def.model
	end

	function proxy:GetSkin()
		if (def.GetSkin) then
			return def:GetSkin()
		end

		return def.skin or 0
	end

	return proxy
end

---------------------------------------------------------------------------
-- Entity money methods
---------------------------------------------------------------------------

local function ApplyVendorMoneyMethods(entity)
	if (!IsValid(entity) or entity:GetClass() != "ix_vendor") then
		return
	end

	function entity:GetPrice(uniqueID, selling)
		return ix.currency.GetVendorPrice(self, uniqueID, selling)
	end

	function entity:HasMoney(amount)
		if (!self.money) then
			return true
		end

		return ix.currency.ToUnits(self.money) >= ix.currency.ToUnits(amount)
	end

	function entity:GiveMoney(value)
		if (!self.money) then
			return
		end

		self:SetMoney(ix.currency.NormalizeAmount(self:GetMoney() + value))
	end

	function entity:TakeMoney(value)
		if (!self.money) then
			return
		end

		self:GiveMoney(-value)
	end
end

local function OverrideVendorEntity()
	local stored = scripted_ents.GetStored("ix_vendor")

	if (!stored or !stored.t) then
		return false
	end

	local ENT = stored.t

	function ENT:GetPrice(uniqueID, selling)
		return ix.currency.GetVendorPrice(self, uniqueID, selling)
	end

	function ENT:HasMoney(amount)
		if (!self.money) then
			return true
		end

		return ix.currency.ToUnits(self.money) >= ix.currency.ToUnits(amount)
	end

	function ENT:GiveMoney(value)
		if (!self.money) then
			return
		end

		self:SetMoney(ix.currency.NormalizeAmount(self:GetMoney() + value))
	end

	function ENT:TakeMoney(value)
		if (!self.money) then
			return
		end

		self:GiveMoney(-value)
	end

	return true
end

local function RelayVendorEdit(key, data, vendorHandler, ...)
	local readString = net.ReadString
	local readType = net.ReadType
	local consumed = false

	net.ReadString = function()
		if (consumed) then
			return readString()
		end

		consumed = true

		return key
	end

	net.ReadType = function()
		return data
	end

	local ok, err = pcall(vendorHandler, ...)

	net.ReadString = readString
	net.ReadType = readType

	if (!ok) then
		ErrorNoHalt("[Signalis] Vendor edit relay failed:\n" .. tostring(err) .. "\n")
	end
end

---------------------------------------------------------------------------
-- SERVER
---------------------------------------------------------------------------

if (SERVER) then
	local function UpdateEditReceivers(receivers, key, value)
		net.Start("ixVendorEdit")
			net.WriteString(key)
			net.WriteType(value)
		net.Send(receivers)
	end

	local function FinishVendorEdit(client, entity, key, data)
		local vendorPlugin = ix.plugin.list["vendor"]

		if (vendorPlugin) then
			vendorPlugin:SaveData()
		end

		local receivers = {}

		for _, v in ipairs(entity.receivers) do
			if (CAMI.PlayerHasAccess(v, "Helix - Manage Vendors", nil)) then
				receivers[#receivers + 1] = v
			end
		end

		net.Start("ixVendorEditFinish")
			net.WriteString(key)
			net.WriteType(data)
		net.Send(receivers)
	end

	local function ApplyVendorPriceEdit(client, key, data)
		if (!CAMI.PlayerHasAccess(client, "Helix - Manage Vendors", nil)) then
			return
		end

		local entity = client.ixVendor

		if (!IsValid(entity) or !istable(data)) then
			return
		end

		local uniqueID = data[1]

		entity.items[uniqueID] = entity.items[uniqueID] or {}
		entity.items[uniqueID][VENDOR_PRICE] = data[2]

		UpdateEditReceivers(entity.receivers, key, data)
		FinishVendorEdit(client, entity, key, uniqueID)
	end

	local function ApplyVendorMoneyEdit(client, key, data)
		if (!CAMI.PlayerHasAccess(client, "Helix - Manage Vendors", nil)) then
			return
		end

		local entity = client.ixVendor

		if (!IsValid(entity)) then
			return
		end

		ApplyVendorMoneyMethods(entity)
		entity:SetMoney(ix.currency.NormalizeAmount(math.abs(tonumber(data) or 0)))
		FinishVendorEdit(client, entity, key, entity:GetMoney())
	end

	local function ApplyVendorFluidEdit(client, key, data)
		if (!CAMI.PlayerHasAccess(client, "Helix - Manage Vendors", nil)) then
			return
		end

		local entity = client.ixVendor

		if (!IsValid(entity) or !istable(data)) then
			return
		end

		local uniqueID = data[1]
		local fluid = data[2]

		if (!IsFluidUniqueID(uniqueID)) then
			return
		end

		entity.items[uniqueID] = entity.items[uniqueID] or {}

		if (fluid == nil) then
			entity.items[uniqueID][VENDOR_FLUID] = nil
		elseif (istable(fluid)) then
			local def = ItemDef(uniqueID)
			local capacity = 0

			if (def and ix.thermo and ix.thermo.GetCapacityLiters) then
				capacity = ix.thermo.GetCapacityLiters(def)
			else
				capacity = tonumber(def and def.fluidCapacity) or 0
			end

			local substance = NormalizeSubstanceID(fluid.substance)

			if (substance and ix.thermo.GetSubstance and !ix.thermo.GetSubstance(substance)) then
				client:Notify("Unknown fluid '" .. tostring(fluid.substance) .. "'.")
				return
			end

			if (substance and ix.thermo.ItemCanStoreSubstance and !ix.thermo.ItemCanStoreSubstance(def, substance)) then
				client:Notify("That container cannot store '" .. substance .. "'.")
				return
			end

			local volume = tonumber(fluid.volume)

			if (volume == nil) then
				volume = substance and capacity or 0
			end

			volume = math.Clamp(RoundVolume(volume), 0, capacity)

			if (volume <= 0) then
				substance = nil
			end

			entity.items[uniqueID][VENDOR_FLUID] = {
				substance = substance,
				volume = volume,
				require = fluid.require == true,
			}
		else
			return
		end

		UpdateEditReceivers(entity.receivers, key, {uniqueID, entity.items[uniqueID][VENDOR_FLUID]})
		FinishVendorEdit(client, entity, key, uniqueID)
	end

	local function WrapVendorEditNet(onPrice, onMoney, onFluid)
		if (ix.currency._vendorEditNetWrapped) then
			return true
		end

		local vendorHandler = net.Receivers and net.Receivers[VENDOR_EDIT_MESSAGE]

		if (!vendorHandler) then
			return false
		end

		ix.currency._vendorEditNetWrapped = true

		net.Receive("ixVendorEdit", function(len, client)
			local key = net.ReadString()
			local data = net.ReadType()

			if (key == "price" and istable(data)) then
				data[2] = ix.currency.NormalizeAmount(tonumber(data[2]))

				if (onPrice) then
					onPrice(client, key, data)
					return
				end
			elseif (key == "money" and onMoney) then
				onMoney(client, key, data)
				return
			elseif (key == "fluid" and onFluid) then
				onFluid(client, key, data)
				return
			end

			RelayVendorEdit(key, data, vendorHandler, len, client)
		end)

		return true
	end

	local function PerformVendorTrade(client, entity, uniqueID, isSellingToVendor, instanceID)
		if (!entity.items[uniqueID]) then
			return client:NotifyLocalized("vendorNoTrade")
		end

		if (hook.Run("CanPlayerTradeWithVendor", client, entity, uniqueID, isSellingToVendor) == false) then
			return client:NotifyLocalized("vendorNoTrade")
		end

		local price = entity:GetPrice(uniqueID, isSellingToVendor)
		local character = client:GetCharacter()

		if (!character) then
			return
		end

		if (isSellingToVendor) then
			if (!entity:HasMoney(price)) then
				return client:NotifyLocalized("vendorNoMoney")
			end

			local stock, max = entity:GetStock(uniqueID)

			if (stock and stock >= max) then
				return client:NotifyLocalized("vendorMaxStock")
			end

			local found
			local name

			for _, v in pairs(character:GetInventory():GetItems()) do
				if (v.uniqueID != uniqueID or v:GetID() == 0 or !ix.item.instances[v:GetID()]) then
					continue
				end

				if (v:GetData("equip", false) == true) then
					continue
				end

				if (instanceID and instanceID != 0 and v:GetID() != instanceID) then
					continue
				end

				if (!ItemMatchesVendorRequire(v, entity, uniqueID)) then
					continue
				end

				found = v
				name = L(v.name, client)
				break
			end

			if (!found) then
				local cfg = GetVendorFluidConfig(entity, uniqueID)

				if (cfg and cfg.require) then
					return client:Notify("This vendor only buys full containers of the configured fluid.")
				end

				return
			end

			if (!found:Remove()) then
				character:GetInventory():Sync(client, true)
				return client:NotifyLocalized("tellAdmin", "trd!iid")
			end

			character:GiveMoney(price, price == 0)
			client:NotifyLocalized("businessSell", name, ix.currency.Get(price))
			entity:TakeMoney(price)
			entity:AddStock(uniqueID)

			ix.log.Add(client, "vendorSell", name, entity:GetDisplayName(), ix.currency.Get(price))
		else
			local stock = entity:GetStock(uniqueID)

			if (stock and stock < 1) then
				return client:NotifyLocalized("vendorNoStock")
			end

			if (!character:HasMoney(price)) then
				return client:NotifyLocalized("canNotAfford")
			end

			if (!entity:CanSellToPlayer(client, uniqueID)) then
				return
			end

			local name = L(ix.item.list[uniqueID].name, client)
			local spawnData = BuildPurchaseSpawnData(entity, uniqueID)

			character:TakeMoney(price, price == 0)
			client:NotifyLocalized("businessPurchase", name, ix.currency.Get(price))
			entity:GiveMoney(price)

			if (!character:GetInventory():Add(uniqueID, 1, spawnData)) then
				ix.item.Spawn(uniqueID, client, nil, nil, spawnData)
			else
				net.Start("ixVendorAddItem")
					net.WriteString(uniqueID)
				net.Send(client)
			end

			entity:TakeStock(uniqueID)

			ix.log.Add(client, "vendorBuy", name, entity:GetDisplayName(), ix.currency.Get(price))
		end

		local vendorPlugin = ix.plugin.list["vendor"]

		if (vendorPlugin and vendorPlugin.SaveData) then
			vendorPlugin:SaveData()
		end

		hook.Run("CharacterVendorTraded", client, entity, uniqueID, isSellingToVendor)
	end

	local function WrapVendorTradeNet()
		if (ix.currency._vendorTradeNetWrapped) then
			return true
		end

		if (!net.Receivers or !net.Receivers[VENDOR_TRADE_MESSAGE]) then
			return false
		end

		ix.currency._vendorTradeNetWrapped = true

		net.Receivers[VENDOR_TRADE_MESSAGE] = function(len, client)
			if ((client.ixVendorTry or 0) < CurTime()) then
				client.ixVendorTry = CurTime() + 0.33
			else
				return
			end

			local entity = client.ixVendor

			if (!IsValid(entity) or client:GetPos():Distance(entity:GetPos()) > 192) then
				return
			end

			if (!entity:CanAccess(client)) then
				return
			end

			ApplyVendorMoneyMethods(entity)

			local uniqueID = net.ReadString()
			local isSellingToVendor = net.ReadBool()
			local instanceID = 0

			-- Patched clients always write the instance id when selling to the vendor.
			if (isSellingToVendor) then
				instanceID = net.ReadUInt(32) or 0
			end

			local function runTrade()
				local meta = ix.meta and ix.meta.inventory
				local restoreAdd = meta and meta.Add
				local restoreSpawn = ix.item and ix.item.Spawn

				if (meta) then
					function meta:Add(addID, quantity, data, x, y, noReplication)
						if (!isnumber(addID)) then
							if (ix.itemforge and ix.itemforge.ResolveAmmoSpawnUniqueID) then
								addID = ix.itemforge.ResolveAmmoSpawnUniqueID(addID, data, {allowFullStack = true})
							end

							if (ix.itemforge and ix.itemforge.PrepareStackSpawnData) then
								data = ix.itemforge.PrepareStackSpawnData(addID, data, {allowFullStack = true})
							end

							if (IsFluidUniqueID(addID) and !isSellingToVendor) then
								local built = BuildPurchaseSpawnData(entity, addID)

								if (built) then
									data = built
								end
							end
						end

						return restoreAdd(self, addID, quantity, data, x, y, noReplication)
					end
				end

				if (ix.item and restoreSpawn) then
					function ix.item.Spawn(uniqueID, position, callback, angles, data)
						if (IsFluidUniqueID(uniqueID) and !isSellingToVendor) then
							local built = BuildPurchaseSpawnData(entity, uniqueID)

							if (built) then
								data = built
							end
						end

						return restoreSpawn(uniqueID, position, callback, angles, data)
					end
				end

				ix.currency._activeVendorEntity = entity

				local ok, err = pcall(PerformVendorTrade, client, entity, uniqueID, isSellingToVendor, instanceID)

				ix.currency._activeVendorEntity = nil

				if (meta and restoreAdd) then
					meta.Add = restoreAdd
				end

				if (ix.item and restoreSpawn) then
					ix.item.Spawn = restoreSpawn
				end

				if (!ok) then
					ErrorNoHalt("[Signalis] Vendor trade failed:\n" .. tostring(err) .. "\n")
				end
			end

			if (ix.thermo and ix.thermo.WithSpawnContext) then
				ix.thermo.WithSpawnContext("vendor", runTrade)
			else
				runTrade()
			end
		end

		return true
	end

	local function InstallVendorOverrides()
		local ok = true

		if (!OverrideVendorEntity()) then
			ok = false
		end

		if (!WrapVendorEditNet(ApplyVendorPriceEdit, ApplyVendorMoneyEdit, ApplyVendorFluidEdit)) then
			ok = false
		end

		if (!WrapVendorTradeNet()) then
			ok = false
		end

		return ok
	end

	hook.Add("InitializedPlugins", "SignalisVendorDecimalPrices", function()
		InstallVendorOverrides()
	end)

	timer.Create("SignalisVendorOverridesRetry", 0.5, 40, function()
		if (InstallVendorOverrides()) then
			timer.Remove("SignalisVendorOverridesRetry")
		end
	end)

	hook.Add("LoadData", "SignalisVendorDecimalPrices", function()
		for _, entity in ipairs(ents.FindByClass("ix_vendor")) do
			ApplyVendorMoneyMethods(entity)
		end
	end)
else
---------------------------------------------------------------------------
-- CLIENT
---------------------------------------------------------------------------

	local function FormatVendorPrice(price)
		if (!isnumber(price)) then
			return price
		end

		if (ix.currency.DENOMINATIONS[price]) then
			return ix.currency.DENOMINATIONS[price].title
		end

		if (price == 1) then
			return "1"
		end

		return ix.currency.Format(price)
	end

	local function UpdateClientFluid(entity, uniqueID, fluid)
		if (!IsValid(entity)) then
			return
		end

		entity.items[uniqueID] = entity.items[uniqueID] or {}
		entity.items[uniqueID][VENDOR_FLUID] = fluid
	end

	local function WrapVendorEditNet()
		if (ix.currency._vendorEditNetWrappedClient) then
			return true
		end

		local vendorHandler = net.Receivers and net.Receivers[VENDOR_EDIT_MESSAGE]

		if (!vendorHandler) then
			return false
		end

		ix.currency._vendorEditNetWrappedClient = true

		net.Receive("ixVendorEdit", function(len)
			local key = net.ReadString()
			local data = net.ReadType()

			if (key == "price" and istable(data)) then
				data[2] = ix.currency.NormalizeAmount(tonumber(data[2]))
			elseif (key == "fluid" and istable(data)) then
				local panel = ix.gui.vendor

				if (IsValid(panel) and IsValid(panel.entity)) then
					UpdateClientFluid(panel.entity, data[1], data[2])
				end

				return
			end

			RelayVendorEdit(key, data, vendorHandler, len)
		end)

		return true
	end

	local function PromptVendorFluid(editor, uniqueID, requireFlag)
		local entity = ix.gui.vendor and ix.gui.vendor.entity
		local def = ItemDef(uniqueID)

		if (!IsValid(entity) or !def) then
			return
		end

		local cfg = GetVendorFluidConfig(entity, uniqueID)
		local capacity = tonumber(def.fluidCapacity) or 0
		local defaultSub = (cfg and cfg.substance)
			or NormalizeSubstanceID(def.currentlyStored or def.defaultSubstance)
			or ""
		local defaultVol = (cfg and cfg.volume)
			or capacity

		Derma_StringRequest(
			"Vendor Fluid",
			"Substance id (blank = empty). Examples: milk, water, gasoline",
			defaultSub,
			function(substanceText)
				substanceText = string.Trim(substanceText or "")

				local function sendFluid(volume)
					editor:updateVendor("fluid", {
						uniqueID,
						{
							substance = substanceText != "" and substanceText or nil,
							volume = volume,
							require = requireFlag == true,
						},
					})
				end

				if (substanceText == "") then
					sendFluid(0)
					return
				end

				Derma_StringRequest(
					"Vendor Fluid Amount",
					string.format("Liters inside when sold (capacity %.3f L)", capacity),
					tostring(defaultVol),
					function(volumeText)
						sendFluid(tonumber(volumeText) or capacity)
					end
				)
			end
		)
	end

	local function FindOpenDermaMenu()
		for _, child in ipairs(vgui.GetWorldPanel():GetChildren()) do
			if (IsValid(child) and child:IsVisible() and child.ClassName == "DMenu") then
				return child
			end
		end
	end

	local function AppendFluidMenuOptions(editor, uniqueID, menu)
		if (!IsValid(menu) or !IsValid(editor) or !IsFluidUniqueID(uniqueID)) then
			return false
		end

		if (menu._signalisFluidMenuFor == uniqueID) then
			return true
		end

		menu._signalisFluidMenuFor = uniqueID

		local entity = ix.gui.vendor and ix.gui.vendor.entity
		local cfg = entity and GetVendorFluidConfig(entity, uniqueID)
		local requireOn = cfg and cfg.require == true
		local fluidMenu, fluidPanel = menu:AddSubMenu("Fluid")
		fluidPanel:SetImage("icon16/cup.png")

		local status

		if (cfg) then
			status = FormatFluidLabel(cfg.substance, cfg.volume, cfg.capacity)
		else
			local built = BuildDefaultPurchaseFluid(uniqueID)
			local sub = built and built.currentlyStored
			local vol = built and built.currentVolume or 0
			local capacity = 0

			if (ix.thermo and ix.thermo.GetCapacityLiters) then
				capacity = ix.thermo.GetCapacityLiters(uniqueID)
			else
				capacity = tonumber(ItemDef(uniqueID).fluidCapacity) or 0
			end

			status = "Default: " .. FormatFluidLabel(sub, vol, capacity)
		end

		fluidMenu:AddOption(status, function() end):SetImage("icon16/information.png")

		fluidMenu:AddOption("Set Fluid...", function()
			PromptVendorFluid(editor, uniqueID, requireOn)
		end):SetImage("icon16/pencil.png")

		fluidMenu:AddOption("Clear Fluid Override", function()
			editor:updateVendor("fluid", {uniqueID, nil})
		end):SetImage("icon16/cross.png")

		local requireOpt = fluidMenu:AddOption("Require Fluid (full)", function()
			local nextRequire = !requireOn
			local nextCfg = cfg and {
				substance = cfg.substance,
				volume = cfg.volume,
				require = nextRequire,
			} or {
				substance = NormalizeSubstanceID(ItemDef(uniqueID).currentlyStored or ItemDef(uniqueID).defaultSubstance),
				volume = (ix.thermo and ix.thermo.GetCapacityLiters and ix.thermo.GetCapacityLiters(uniqueID))
					or tonumber(ItemDef(uniqueID).fluidCapacity) or 0,
				require = nextRequire,
			}

			editor:updateVendor("fluid", {uniqueID, nextCfg})
		end)

		requireOpt:SetImage(requireOn and "icon16/tick.png" or "icon16/hourglass.png")

		return true
	end

	local function PatchVendorEditor()
		local PANEL = vgui.GetControlTable("ixVendorEditor")

		if (!PANEL) then
			return false
		end

		if (PANEL._signalisFluidPatched) then
			return true
		end

		PANEL._signalisFluidPatched = true
		local oldInit = PANEL.Init

		function PANEL:Init()
			oldInit(self)

			local oldRightClick = self.items.OnRowRightClick

			self.items.OnRowRightClick = function(this, index, line)
				oldRightClick(this, index, line)

				local uniqueID = line.item
				local editorRef = self

				if (!IsFluidUniqueID(uniqueID)) then
					return
				end

				timer.Simple(0, function()
					if (!IsValid(editorRef)) then
						return
					end

					AppendFluidMenuOptions(editorRef, uniqueID, FindOpenDermaMenu())
				end)
			end
		end

		return true
	end

	local function PatchVendorTradeUI()
		local VENDOR = vgui.GetControlTable("ixVendor")
		local ITEM = vgui.GetControlTable("ixVendorItem")

		if (!VENDOR or !ITEM) then
			return false
		end

		if (VENDOR._signalisFluidPatched) then
			return true
		end

		VENDOR._signalisFluidPatched = true

		local oldInit = VENDOR.Init

		function VENDOR:Init()
			oldInit(self)

			self.vendorSell.DoClick = function()
				if (IsValid(self.activeSell)) then
					net.Start("ixVendorTrade")
						net.WriteString(self.activeSell.item)
						net.WriteBool(false)
					net.SendToServer()
				end
			end

			self.vendorBuy.DoClick = function()
				if (IsValid(self.activeBuy)) then
					net.Start("ixVendorTrade")
						net.WriteString(self.activeBuy.item)
						net.WriteBool(true)
						net.WriteUInt(self.activeBuy.sellItemID or 0, 32)
					net.SendToServer()
				end
			end
		end

		function VENDOR:addItem(uniqueID, listID)
			local entity = self.entity
			local items = entity.items
			local data = items[uniqueID]

			if ((!listID or listID == "selling") and !IsValid(self.sellingList[uniqueID])
			and ix.item.list[uniqueID]) then
				if (data and data[VENDOR_MODE] and data[VENDOR_MODE] != VENDOR_BUYONLY) then
					local item = self.sellingItems:Add("ixVendorItem")
					item.isLocal = false
					item:Setup(uniqueID)

					self.sellingList[uniqueID] = item
					self.sellingItems:InvalidateLayout()
				end
			end

			if ((!listID or listID == "buying") and LocalPlayer():GetCharacter()
			and LocalPlayer():GetCharacter():GetInventory():HasItem(uniqueID)) then
				if (data and data[VENDOR_MODE] and data[VENDOR_MODE] != VENDOR_SELLONLY) then
					if (!IsFluidUniqueID(uniqueID)) then
						if (!IsValid(self.buyingList[uniqueID])) then
							local item = self.buyingItems:Add("ixVendorItem")
							item.isLocal = true
							item:Setup(uniqueID)

							self.buyingList[uniqueID] = item
							self.buyingItems:InvalidateLayout()
						end

						return
					end

					local groups = {}

					for _, invItem in pairs(LocalPlayer():GetCharacter():GetInventory():GetItems()) do
						if (invItem.uniqueID != uniqueID or invItem:GetData("equip", false)) then
							continue
						end

						local substance, volume = GetInstanceFluid(invItem)
						local fp = FluidFingerprint(substance, volume)

						groups[fp] = groups[fp] or {}
						groups[fp][#groups[fp] + 1] = invItem
					end

					for fp, group in pairs(groups) do
						local key = uniqueID .. "::" .. fp

						if (IsValid(self.buyingList[key])) then
							local panel = self.buyingList[key]
							panel.sellItemID = group[1]:GetID()
							panel.fluidCount = #group
							continue
						end

						local item = self.buyingItems:Add("ixVendorItem")
						item.isLocal = true
						item.sellItemID = group[1]:GetID()
						item.fluidFingerprint = fp
						item.fluidCount = #group
						item.buyListKey = key
						item:Setup(uniqueID, group[1], fp)

						self.buyingList[key] = item
						self.buyingItems:InvalidateLayout()
					end
				end
			end
		end

		function VENDOR:removeItem(uniqueID, listID)
			if (!listID or listID == "selling") then
				if (IsValid(self.sellingList[uniqueID])) then
					self.sellingList[uniqueID]:Remove()
					self.sellingItems:InvalidateLayout()
				end
			end

			if (!listID or listID == "buying") then
				if (IsValid(self.buyingList[uniqueID])) then
					self.buyingList[uniqueID]:Remove()
					self.buyingItems:InvalidateLayout()
				end

				-- Fluid-split sell rows.
				for key, panel in pairs(self.buyingList) do
					if (isstring(key) and string.StartWith(key, uniqueID .. "::") and IsValid(panel)) then
						panel:Remove()
						self.buyingList[key] = nil
					end
				end

				self.buyingItems:InvalidateLayout()
			end
		end

		function ITEM:Setup(uniqueID, instance, fingerprint)
			local item = ix.item.list[uniqueID]

			if (!item) then
				return
			end

			self.item = uniqueID
			self.icon:SetModel(item:GetModel(), item:GetSkin())

			local label = item:GetName()
			local proxy

			if (self.isLocal and instance) then
				local substance, volume = GetInstanceFluid(instance)

				proxy = instance
				self.sellItemID = instance:GetID()
				self.fluidFingerprint = fingerprint or FluidFingerprint(substance, volume)
			elseif (!self.isLocal and IsFluidUniqueID(uniqueID)) then
				local entity = ix.gui.vendor and ix.gui.vendor.entity
				local spawnData = BuildPurchaseSpawnData(entity, uniqueID)

				proxy = MakeFluidTooltipProxy(uniqueID, spawnData)
			end

			self.name:SetText(label)
			self.itemName = label

			self.click:SetHelixTooltip(function(tooltip)
				local tipItem = proxy or item

				ix.hud.PopulateItemTooltip(tooltip, tipItem)

				local entity = ix.gui.vendor and ix.gui.vendor.entity

				if (entity and entity.items[self.item] and entity.items[self.item][VENDOR_MAXSTOCK]) then
					local info = entity.items[self.item]
					local stock = tooltip:AddRowAfter("name", "stock")
					stock:SetText(string.format("Stock: %d/%d", info[VENDOR_STOCK], info[VENDOR_MAXSTOCK]))
					stock:SetBackgroundColor(derma.GetColor("Info", self))
					stock:SizeToContents()
				end

				if (entity and IsFluidUniqueID(self.item)) then
					local cfg = GetVendorFluidConfig(entity, self.item)

					if (cfg and cfg.require and self.isLocal) then
						local row = tooltip:AddRowAfter("name", "vendorFluidRequire")
						row:SetText("Vendor requires a full matching fluid container.")
						row:SetBackgroundColor(derma.GetColor("Warning", self))
						row:SizeToContents()
					end
				end
			end)
		end

		function ITEM:Think()
			if ((self.nextUpdate or 0) < CurTime()) then
				local entity = ix.gui.vendor and ix.gui.vendor.entity

				if (entity and self.isLocal) then
					local character = LocalPlayer():GetCharacter()
					local inv = character and character:GetInventory()

					if (!inv) then
						self:Remove()
						return
					end

					if (self.fluidFingerprint) then
						local match

						for _, invItem in pairs(inv:GetItems()) do
							if (invItem.uniqueID != self.item or invItem:GetData("equip", false)) then
								continue
							end

							local substance, volume = GetInstanceFluid(invItem)

							if (FluidFingerprint(substance, volume) == self.fluidFingerprint) then
								match = invItem
								break
							end
						end

						if (!match) then
							local vendor = ix.gui.vendor

							if (IsValid(vendor) and self.buyListKey) then
								vendor.buyingList[self.buyListKey] = nil
							end

							self:Remove()
						else
							self.sellItemID = match:GetID()
						end
					else
						local count = inv:GetItemCount(self.item)

						if (count == 0) then
							self:Remove()
						end
					end
				end

				self.nextUpdate = CurTime() + 0.1
			end
		end

		-- Refresh split sell rows when the vendor UI is open.
		hook.Add("Think", "SignalisVendorFluidSellRefresh", function()
			local panel = ix.gui.vendor

			if (!IsValid(panel) or !IsValid(panel.entity) or panel:GetReadOnly()) then
				return
			end

			if ((panel.nextFluidRefresh or 0) > CurTime()) then
				return
			end

			panel.nextFluidRefresh = CurTime() + 0.5

			local character = LocalPlayer():GetCharacter()

			if (!character) then
				return
			end

			for uniqueID, data in pairs(panel.entity.items or {}) do
				if (data and data[VENDOR_MODE] and data[VENDOR_MODE] != VENDOR_SELLONLY and IsFluidUniqueID(uniqueID)) then
					if (character:GetInventory():HasItem(uniqueID)) then
						panel:addItem(uniqueID, "buying")
					end
				end
			end
		end)

		return true
	end

	local function InstallVendorOverrides()
		local ok = true

		if (!OverrideVendorEntity()) then
			ok = false
		end

		if (!WrapVendorEditNet()) then
			ok = false
		end

		if (!PatchVendorEditor()) then
			ok = false
		end

		if (!PatchVendorTradeUI()) then
			ok = false
		end

		local finishHandler = net.Receivers and net.Receivers["ixvendoreditfinish"]

		if (finishHandler and !ix.currency._vendorEditFinishWrapped) then
			ix.currency._vendorEditFinishWrapped = true

			net.Receive("ixVendorEditFinish", function()
				local key = net.ReadString()
				local data = net.ReadType()

				if (key == "price") then
					local editor = ix.gui.vendorEditor
					local panel = ix.gui.vendor

					if (IsValid(editor) and IsValid(panel) and IsValid(panel.entity) and editor.lines[data]) then
						editor.lines[data]:SetValue(4, FormatVendorPrice(panel.entity:GetPrice(data)))
					end

					surface.PlaySound("buttons/button14.wav")
					return
				elseif (key == "money") then
					local editor = ix.gui.vendorEditor
					local panel = ix.gui.vendor

					if (IsValid(editor) and IsValid(panel) and IsValid(panel.entity)) then
						editor.money:SetText(tostring(panel.entity.money or ""))
					end

					surface.PlaySound("buttons/button14.wav")
					return
				elseif (key == "fluid") then
					surface.PlaySound("buttons/button14.wav")
					return
				end

				RelayVendorEdit(key, data, finishHandler)
			end)
		elseif (!finishHandler) then
			ok = false
		end

		return ok
	end

	hook.Add("InitializedPlugins", "SignalisVendorDecimalPrices", function()
		InstallVendorOverrides()
	end)

	timer.Create("SignalisVendorOverridesRetry", 0.5, 40, function()
		if (InstallVendorOverrides()) then
			timer.Remove("SignalisVendorOverridesRetry")
			PatchVendorEditor()
			PatchVendorTradeUI()
		end
	end)
end
