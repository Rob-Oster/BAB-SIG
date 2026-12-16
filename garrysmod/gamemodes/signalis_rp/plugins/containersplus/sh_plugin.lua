local PLUGIN = PLUGIN

PLUGIN.name = "Containers Plus"
PLUGIN.author = "Haven"
PLUGIN.description = "Allows bags in containers but not in other bags. Custom message for bag-in-bag. Dropped bags open via E (transfer UI)."

ix.util.Include("libs/sh_locker.lua")
ix.util.Include("definitions/sh_hard_case_b.lua")
ix.util.Include("libs/sv_locker.lua", "server")
ix.util.Include("libs/cl_locker.lua", "client")

ix.config.Add("allowContainerPickup", false, "Allow picking up ix_container and ix_contplus_container with hands. Lockers use deployed handles instead.", nil, {
	category = "Containers"
})

hook.Add("CanPlayerHoldObject", "ContainersPlus", function(client, entity)
	if not IsValid(entity) then return end
	local cls = entity:GetClass()

	if cls == "ix_contplus_locker" then
		if ix.contplus.CanLockerBeHeld(entity) then
			return true
		end
		return false
	end

	if not ix.config.Get("allowContainerPickup", false) then return end
	if cls == "ix_container" or cls == "ix_contplus_container" then
		return true
	end
end)

-- Block only when the destination inventory belongs to an item (bag). Allow when it belongs to an ix_container.
-- Only the server can reliably tell (storageInfo.entity or container entity ID); client never blocks for this.
local function destinationIsBagInventory(inventory)
	if not inventory then return false end
	if (CLIENT) then return false end
	local invID = (inventory.GetID and inventory:GetID()) or inventory.id
	if not invID or invID == 0 then return false end

	local info = inventory.storageInfo
	if (info and IsValid(info.entity) and info.entity.GetClass) then
		local cls = info.entity:GetClass()
		if (cls == "ix_container" or cls == "ix_contplus_container" or cls == "ix_contplus_locker") then
			return false
		end
	end
	for _, class in ipairs({"ix_container", "ix_contplus_container", "ix_contplus_locker"}) do
		for _, ent in pairs(ents.FindByClass(class)) do
			if IsValid(ent) and ent.GetID and ent:GetID() == invID then
				return false
			end
		end
	end

	local instances = ix.item.instances
	if not instances then return false end
	for _, item in pairs(instances) do
		if item and item.GetData and item:GetData("id") == invID then
			return true
		end
	end
	return false
end

local function destinationAllowsBags(inventory)
	if not inventory then return true end
	-- Character/main inventory (id 0) always allows bags (e.g. moving bag back from container).
	local id = inventory.GetID and inventory:GetID() or inventory.id
	if id == 0 then return true end
	if not inventory.vars then return true end
	if inventory.vars.isContainer then return true end
	if inventory.vars.isBag == true and type(inventory.vars.isBag) == "boolean" then return true end
	return false
end

local function getContainerFromLook(client)
	if not IsValid(client) or not client:GetCharacter() then return nil end
	local trace = util.TraceLine({
		start = client:GetShootPos(),
		endpos = client:GetShootPos() + client:GetAimVector() * 200,
		filter = client
	})
	local ent = trace.Entity
	local class = IsValid(ent) and ent:GetClass()
	if class == "ix_container" or class == "ix_contplus_container" or class == "ix_contplus_locker" then
		return ent
	end
	return nil
end

local function getContcreateTracePos(client)
	if not IsValid(client) or not client:GetCharacter() then return nil, nil end
	local trace = util.TraceLine({
		start = client:GetShootPos(),
		endpos = client:GetShootPos() + client:GetAimVector() * 200,
		filter = client
	})
	if trace.Hit then
		return trace.HitPos, trace.HitNormal
	end
	return nil, nil
end

-- Admin commands (shared so client sees them for autofill; OnRun runs server-side only)
ix.command.Add("ContRandomFill", {
	description = "@contplusCmdRandomFill",
	superAdminOnly = true,
	arguments = {
		ix.type.string,
		ix.type.number
	},
	OnRun = function(self, client, category, count)
		local container = getContainerFromLook(client)
		if not IsValid(container) then
			return "@contplusNotLookingAtContainer"
		end
		local inv = container:GetInventory()
		if not inv then
			return "@contplusNoInventory"
		end

		category = tostring(category):lower()
		local itemsInCategory = {}
		for uniqueID, item in pairs(ix.item.list) do
			if not item.isBag and item.category and tostring(item.category):lower() == category then
				itemsInCategory[#itemsInCategory + 1] = {uniqueID = uniqueID, width = item.width or 1, height = item.height or 1}
			end
		end
		if #itemsInCategory == 0 then
			return "@contplusNoItemsInCategory"
		end

		local placed = 0
		local maxAttempts = math.max(count, 100)
		for attempt = 1, maxAttempts do
			if placed >= count then break end
			local pick = itemsInCategory[math.random(1, #itemsInCategory)]
			local x, y = inv:FindEmptySlot(pick.width, pick.height, true)
			if x and y then
				local ok = inv:Add(pick.uniqueID, 1, nil, x, y)
				if ok ~= false then
					placed = placed + 1
				end
			else
				break
			end
		end
		client:NotifyLocalized("contplusRandomFillResult", placed, count)
	end
})

ix.command.Add("ContFill", {
	description = "@contplusCmdFill",
	superAdminOnly = true,
	arguments = {
		ix.type.string,
		ix.type.number
	},
	OnRun = function(self, client, itemArg, count)
		local container = getContainerFromLook(client)
		if not IsValid(container) then
			return "@contplusNotLookingAtContainer"
		end
		local inv = container:GetInventory()
		if not inv then
			return "@contplusNoInventory"
		end

		local uniqueID = tostring(itemArg):lower()
		if not ix.item.list[uniqueID] then
			for k, v in SortedPairs(ix.item.list) do
				if ix.util.StringMatches(v.name, uniqueID) then
					uniqueID = k
					break
				end
			end
		end
		if not ix.item.list[uniqueID] then
			return "@contplusInvalidItem"
		end

		local itemDef = ix.item.list[uniqueID]
		local w = itemDef.width or 1
		local h = itemDef.height or 1
		local placed = 0
		for i = 1, count do
			local x, y = inv:FindEmptySlot(w, h, true)
			if not x or not y then break end
			local ok = inv:Add(uniqueID, 1, nil, x, y)
			if ok ~= false then
				placed = placed + 1
			else
				break
			end
		end
		client:NotifyLocalized("contplusFillResult", placed, count)
	end
})

ix.command.Add("ContCreate", {
	description = "@contplusCmdCreate",
	superAdminOnly = true,
	arguments = {
		ix.type.string,
		ix.type.string,
		ix.type.string,
		ix.type.number,
		ix.type.number
	},
	OnRun = function(self, client, modelpath, name, description, width, height)
		local hitPos, hitNormal = getContcreateTracePos(client)
		if not hitPos then
			return "@contplusNoTraceHit"
		end

		modelpath = tostring(modelpath):lower()
		width = math.Clamp(tonumber(width) or 1, 1, 20)
		height = math.Clamp(tonumber(height) or 1, 1, 20)

		local invType = "contplus:dynamic:" .. width .. "x" .. height
		if not ix.item.inventoryTypes[invType] then
			ix.inventory.Register(invType, width, height)
		end

		local container = ents.Create("ix_contplus_container")
		container.ixContplusDef = {
			name = tostring(name),
			description = tostring(description),
			width = width,
			height = height,
			model = modelpath
		}
		container:SetPos(hitPos)
		container:SetAngles((hitNormal or Vector(0, 0, 1)):Angle())
		container:SetModel(modelpath)
		container:Spawn()

		ix.inventory.New(0, invType, function(inventory)
			inventory.vars.isBag = true
			inventory.vars.isContainer = true
			if IsValid(container) then
				container:SetInventory(inventory)
				PLUGIN:SaveContplusContainers()
			end
		end)

		client:NotifyLocalized("contplusCreated")
	end
})

if (SERVER) then
	util.AddNetworkString("ixContainersPlusOpenBag")

	--- Helix's ix.storage.Close() calls RemoveContext but never RemoveReceiver on the inventory.
	--- Receivers stay registered, so ix.storage.InUse() stays true and everyone gets "Someone else is using this!".
	local function stripStorageCallbacks(info)
		if (!info) then
			return
		end

		info.OnPlayerClose = nil
		info.OnPlayerOpen = nil
	end

	local function removeStorageReceiverSilently(client, inventory, bDontRemove)
		if (!inventory or !inventory.storageInfo) then
			return ix.storage.RemoveReceiver(client, inventory, bDontRemove)
		end

		stripStorageCallbacks(inventory.storageInfo)

		return ix.storage.RemoveReceiver(client, inventory, bDontRemove)
	end

	function PLUGIN:SafeStorageClose(inventory)
		if (!inventory or !ix.storage) then
			return
		end

		for k, _ in pairs(inventory.receivers or {}) do
			if (!IsValid(k)) then
				inventory.receivers[k] = nil
			end
		end

		local recvs = inventory.GetReceivers and inventory:GetReceivers() or {}

		if (inventory.storageInfo and #recvs > 0) then
			net.Start("ixStorageExpired")
				net.WriteUInt(inventory.storageInfo.id, 32)
			net.Send(recvs)
		end

		if (inventory.storageInfo) then
			-- OnPlayerClose closures capture the original activator entity; after disconnect,
			-- lua refresh, or equipment-pane bag panels nested in storage, that reference is
			-- often invalid even when current receivers are valid players.
			stripStorageCallbacks(inventory.storageInfo)

			for _, p in ipairs(recvs) do
				if (IsValid(p) and p:IsPlayer()) then
					removeStorageReceiverSilently(p, inventory, true)
				end
			end

			ix.storage.RemoveContext(inventory)
		end

		for k, _ in pairs(inventory.receivers or {}) do
			if (!IsValid(k)) then
				inventory.receivers[k] = nil
			end
		end

		for _, p in ipairs(inventory.GetReceivers and inventory:GetReceivers() or {}) do
			if (IsValid(p) and p:IsPlayer()) then
				inventory:RemoveReceiver(p)

				if (p.ixOpenStorage == inventory) then
					p.ixOpenStorage = nil
				end

				for _, bagItem in pairs(inventory:GetItems()) do
					if (bagItem.isBag and bagItem.GetInventory and bagItem:GetInventory()) then
						bagItem:GetInventory():RemoveReceiver(p)
					end
				end
			end
		end
	end

	function PLUGIN:PlayerDisconnected(client)
		local inv = client.ixOpenStorage

		if (inv and ix.storage and inv.storageInfo) then
			removeStorageReceiverSilently(client, inv, false)
		elseif (inv) then
			inv:RemoveReceiver(client)
			client.ixOpenStorage = nil
		end
	end

	--- Lua refresh / hot-reload keeps ix.item.inventories in memory with stale receivers. Clear them so bugged containers work again.
	function PLUGIN:ScrubStaleStorageInventoriesOnReload()
		if (!ix or !ix.item or !ix.item.inventories or !self.SafeStorageClose) then
			return
		end

		for _, inv in pairs(ix.item.inventories) do
			if (not istable(inv) or !inv.GetID) then
				continue
			end

			local id = inv:GetID()
			if (!id or id == 0) then
				continue
			end

			local vars = inv.vars
			local isContainerInv = vars and vars.isContainer == true
			local hadStorageInfo = inv.storageInfo != nil

			local hasValidReceiver = false
			for k, _ in pairs(inv.receivers or {}) do
				if (IsValid(k) and k:IsPlayer()) then
					hasValidReceiver = true
					break
				end
			end

			if (hadStorageInfo or (isContainerInv and hasValidReceiver)) then
				self:SafeStorageClose(inv)
			end
		end
	end

	net.Receive("ixContainersPlusOpenBag", function(_, client)
		print("[ContainersPlus] Server received ixContainersPlusOpenBag")
		local entity = net.ReadEntity()
		if not (IsValid(client) and client:IsPlayer() and client:GetCharacter()) then
			print("[ContainersPlus] Server early return: client invalid or no character")
			return
		end
		if not IsValid(entity) or entity:GetClass() ~= "ix_item" then
			print("[ContainersPlus] Server early return: entity invalid or not ix_item, class=", IsValid(entity) and entity:GetClass() or "invalid")
			return
		end

		local item = (entity.ixItemID and ix.item.instances and ix.item.instances[entity.ixItemID]) or nil
		if not (item and item.isBag) then
			if entity.GetItem and type(entity.GetItem) == "function" then
				local got = entity:GetItem()
				if got and got.isBag then item = got end
			end
		end
		if not (item and item.isBag) and ix.item.instances then
			-- Fallbacks for restored entities (e.g. bags on floor before restart) where ixItemID may be missing or stale.
			local function tryBagInvId(bagInvId)
				if bagInvId == nil or bagInvId == "" then return end
				local id = tonumber(bagInvId) or bagInvId
				for _, inst in pairs(ix.item.instances) do
					if inst and inst.isBag and inst.GetData and inst:GetData("id") == id then
						return inst
					end
				end
			end
			item = tryBagInvId(entity.GetData and entity:GetData("id"))
				or tryBagInvId(entity.ixInventoryID)
				or tryBagInvId(entity.ixBagID)
				or tryBagInvId(entity.id)
			if not (item and item.isBag) and entity.GetNWInt then
				local nw = entity:GetNWInt("ixInventoryID", -1)
				if nw >= 0 then item = tryBagInvId(nw) end
			end
			if not (item and item.isBag) and entity.GetNWString then
				item = tryBagInvId(entity:GetNWString("ixInventoryID", ""))
			end
			if not (item and item.isBag) then
				for _, inst in pairs(ix.item.instances) do
					if inst and inst.isBag and IsValid(inst.entity) and inst.entity == entity then
						item = inst
						break
					end
				end
			end
		end
		if not (item and item.isBag) then
			-- Debug: dump entity fields when we can't resolve the bag (e.g. restored floor bags).
			print("[ContainersPlus] Open failed: no item found for entity. Entity debug:")
			print("  entity.ixItemID = ", entity.ixItemID)
			print("  entity:GetData and entity:GetData('id') = ", entity.GetData and entity:GetData("id"))
			print("  entity.ixInventoryID = ", entity.ixInventoryID)
			print("  entity.ixBagID = ", entity.ixBagID)
			print("  entity.id = ", entity.id)
			if entity.GetNWInt then print("  entity:GetNWInt('ixInventoryID') = ", entity:GetNWInt("ixInventoryID", -999)) end
			if entity.GetNWString then print("  entity:GetNWString('ixInventoryID') = ", entity:GetNWString("ixInventoryID", "<nil>")) end
			if entity.GetItem and type(entity.GetItem) == "function" then
				local gi = entity:GetItem()
				print("  entity:GetItem() = ", gi, gi and gi.isBag and "(isBag)" or "")
			end
			local keys = {}
			for k in pairs(entity) do
				if type(k) == "string" and (k:sub(1, 2) == "ix" or k:sub(1, 2) == "m_" or k == "id" or k == "itemID") then
					keys[#keys + 1] = tostring(k) .. "=" .. tostring(entity[k])
				end
			end
			table.sort(keys)
			print("  entity keys (ix*, m_*, id, itemID): ", table.concat(keys, ", "))
			return
		end

		local distSq = entity:GetPos():DistToSqr(client:GetPos())
		if distSq > (96 * 96) then
			print("[ContainersPlus] Server early return: too far")
			return
		end

		item.player = client
		item.entity = entity
		local inventory = item:GetInventory()

		local scheduledOpen = false
		if not inventory and item.GetData then
			local bagId = item:GetData("id")
			if bagId and ix.item.inventories then
				inventory = ix.item.inventories[bagId] or ix.item.inventories[tostring(bagId)]
			end
			if not inventory and ix.inventory and bagId then
				local def = item.uniqueID and ix.item.list and ix.item.list[item.uniqueID]
				local w = (def and (def.invWidth or def.width)) or 2
				local h = (def and (def.invHeight or def.height)) or 2
				local function openBagWhenReady()
					if not (IsValid(client) and IsValid(entity)) then return end
					item.player = client
					item.entity = entity
					local inv = ix.item.inventories and (ix.item.inventories[bagId] or ix.item.inventories[tostring(bagId)])
					if not inv then inv = item:GetInventory() end
					if inv then
						if inv.vars then inv.vars.isBag = true end
						if inv.AddReceiver then inv:AddReceiver(client) end
						if inv.storageInfo then
							PLUGIN:SafeStorageClose(inv)
						end
						local name = item.GetName and item:GetName() or L(item.name or "Bag")
						ix.storage.Open(client, inv, { entity = entity, name = name, bMultipleUsers = true, searchTime = 0 })
					end
					item.player = nil
					item.entity = nil
				end
				if ix.inventory.Restore then
					local ok = pcall(function()
						ix.inventory.Restore({ [bagId] = { w, h } }, nil, nil, openBagWhenReady)
					end)
					if ok then
						inventory = ix.item.inventories and (ix.item.inventories[bagId] or ix.item.inventories[tostring(bagId)])
						if inventory and inventory.vars then inventory.vars.isBag = true end
						if not inventory then scheduledOpen = true end
					else
						scheduledOpen = true
						timer.Simple(0, openBagWhenReady)
					end
				else
					scheduledOpen = true
					timer.Simple(0, openBagWhenReady)
				end
			end
			if not inventory and not scheduledOpen then
				scheduledOpen = true
				timer.Simple(0, function()
					if not (IsValid(client) and IsValid(entity) and entity:GetClass() == "ix_item") then return end
					local bagId = item.GetData and item:GetData("id")
					item.player = client
					item.entity = entity
					local inv = item:GetInventory()
					if not inv and bagId and ix.item.inventories then
						inv = ix.item.inventories[bagId] or ix.item.inventories[tostring(bagId)]
					end
					if inv then
						if inv.vars then inv.vars.isBag = true end
						if inv.AddReceiver then inv:AddReceiver(client) end
						if inv.storageInfo then
							PLUGIN:SafeStorageClose(inv)
						end
						local name = item.GetName and item:GetName() or L(item.name or "Bag")
						ix.storage.Open(client, inv, { entity = entity, name = name, bMultipleUsers = true, searchTime = 0 })
					end
					item.player = nil
					item.entity = nil
				end)
			end
		elseif not inventory then
			print("[ContainersPlus] Server early return: no inventory (item has no GetData)")
		end
		if not inventory then
			item.player = nil
			item.entity = nil
			return
		end

		if inventory.AddReceiver then inventory:AddReceiver(client) end
		-- Clear any existing storage context so "Someone else is using this" doesn't block.
		-- Only call Close when storageInfo exists; otherwise we'd trigger a net message conflict.
		if inventory.storageInfo then
			PLUGIN:SafeStorageClose(inventory)
		end
		local name = item.GetName and item:GetName() or L(item.name or "Bag")
		ix.storage.Open(client, inventory, {
			entity = entity,
			name = name,
			bMultipleUsers = true,
			searchTime = 0,
		})
		item.player = nil
		item.entity = nil
	end)

	function PLUGIN:GetNormalizedSaveData()
		local raw = self:GetData() or {}
		if raw.contplus or raw.lockers then
			return raw.contplus or {}, raw.lockers or {}
		end
		if istable(raw) and #raw > 0 then
			return raw, {}
		end
		return {}, {}
	end

	function PLUGIN:WriteNormalizedSaveData(contplusList, lockerList)
		self:SetData({
			contplus = contplusList or {},
			lockers = lockerList or {},
		})
	end

	-- Persistence for ix_contplus_container
	function PLUGIN:SaveContplusContainers()
		local _, existingLockers = self:GetNormalizedSaveData()
		local data = {}
		for _, ent in ipairs(ents.FindByClass("ix_contplus_container")) do
			if IsValid(ent) then
				local inv = ent:GetInventory()
				if inv then
					local def = ent.ixContplusDef or {}
					local color = ent.GetColor and ent:GetColor() or Color(255, 255, 255)
					local alpha = color.a or 255
					local material = ent.GetMaterial and ent:GetMaterial() or ""
					local submaterial = {}
					if ent.GetSubMaterial then
						for i = 0, 31 do
							local sm = ent:GetSubMaterial(i)
							if sm and sm ~= "" then
								submaterial[i] = sm
							end
						end
					end
					local freeze = false
					local phys = ent:GetPhysicsObject()
					if IsValid(phys) then
						freeze = not phys:IsMoveable()
					end
					data[#data + 1] = {
						ent:GetPos(),
						ent:GetAngles(),
						inv:GetID(),
						ent:GetModel():lower(),
						def.name or "",
						def.description or "",
						def.width or 1,
						def.height or 1,
						ent.password,
						ent:GetDisplayName(),
						ent:GetMoney(),
						{color.r, color.g, color.b, alpha},
						material,
						submaterial,
						freeze
					}
				end
			end
		end
		self:WriteNormalizedSaveData(data, existingLockers)
	end

	function PLUGIN:SaveLockers()
		local existingContplus = select(1, self:GetNormalizedSaveData())
		local lockers = {}

		for _, ent in ipairs(ents.FindByClass("ix_contplus_locker")) do
			if not IsValid(ent) then continue end

			local def = ix.contplus.GetLockerDefForEntity(ent)
			if not def then continue end

			local color = ent.GetColor and ent:GetColor() or Color(255, 255, 255)
			local submaterial = {}
			if ent.GetSubMaterial then
				for i = 0, 31 do
					local sm = ent:GetSubMaterial(i)
					if sm and sm ~= "" then
						submaterial[i] = sm
					end
				end
			end

			local bodygroups = {}
			for i = 0, ent:GetNumBodyGroups() - 1 do
				bodygroups[i] = ent:GetBodygroup(i)
			end

			local freeze = false
			local phys = ent:GetPhysicsObject()
			if IsValid(phys) then
				freeze = not phys:IsMoveable()
			end

			lockers[#lockers + 1] = {
				ent:GetPos(),
				ent:GetAngles(),
				ent:GetID(),
				ent:GetModel():lower(),
				def.id,
				ent:GetLockerState(),
				bodygroups,
				ent.ixDrawerInvIDs or {},
				ent.ixCanisters or {},
				ent:GetSkin(),
				ent.ixLockerAssignee,
				ent.ixPickupToggles or {},
				ent.ixLockerFullNameOverride,
				ent.password,
				ent:GetLocked(),
				{color.r, color.g, color.b, color.a or 255},
				ent.GetMaterial and ent:GetMaterial() or "",
				submaterial,
				freeze,
				ent.ixLockerNamePrefix,
			}
		end

		self:WriteNormalizedSaveData(existingContplus, lockers)
	end

	ix.contplus.SaveLockers = function()
		if PLUGIN and PLUGIN.SaveLockers then
			PLUGIN:SaveLockers()
		end
	end

	function PLUGIN:SaveData()
		self:SaveContplusContainers()
		self:SaveLockers()
	end

	local LOCKER_ITEM_SAVE_TIMER = "ContainersPlusLockerItemSave"

	local function scheduleLockerSaveFromInventory(inv)
		if not inv or not inv.GetID or not inv.vars or inv.vars.isContainer ~= true then
			return
		end

		local invID = inv:GetID()
		if not invID or invID < 1 then
			return
		end

		for _, ent in ipairs(ents.FindByClass("ix_contplus_locker")) do
			if not IsValid(ent) or not ent.ixDrawerInvIDs then
				continue
			end

			for _, drawerInvID in pairs(ent.ixDrawerInvIDs) do
				if drawerInvID == invID then
					timer.Remove(LOCKER_ITEM_SAVE_TIMER)
					timer.Create(LOCKER_ITEM_SAVE_TIMER, 2, 1, function()
						if PLUGIN and PLUGIN.SaveLockers then
							PLUGIN:SaveLockers()
						end
					end)
					return
				end
			end
		end
	end

	local function persistLockerIfDrawerInventory(...)
		for i = 1, select("#", ...) do
			local arg = select(i, ...)
			if istable(arg) and arg.GetID and arg.GetItems then
				scheduleLockerSaveFromInventory(arg)
			end
		end
	end

	hook.Add("InventoryItemAdded", "ContainersPlusLockerPersist", persistLockerIfDrawerInventory)
	hook.Add("InventoryItemRemoved", "ContainersPlusLockerPersist", persistLockerIfDrawerInventory)

	function PLUGIN:LoadLockers(lockerList)
		if not istable(lockerList) then return end

		for _, v in ipairs(lockerList) do
			local pos, angles, invID, model, defId = v[1], v[2], v[3], v[4], v[5]
			local lockerState, bodygroups, drawerInvIDs = v[6], v[7], v[8]
			local canisters, skin, assignee = v[9], v[10], v[11]
			local pickupToggles, fullNameOverride = v[12], v[13]
			local password, locked = v[14], v[15]
			local colorData, material, submaterial, freeze = v[16], v[17], v[18], v[19]
			local namePrefix = v[20]

			invID = tonumber(invID)
			if not invID or invID < 1 then continue end

			local def = ix.contplus.GetLockerDef(defId or "hard_case_b")
			if not def then continue end

			local entity = ents.Create("ix_contplus_locker")
			entity.ixLockerDefId = def.id
			entity.ixLockerFromPersistence = true
			entity.ixLockerSetupDone = true
			entity.ixDrawerInvIDs = drawerInvIDs or {}
			entity.ixCanisters = canisters or {}
			entity.ixLockerAssignee = assignee
			entity.ixPickupToggles = pickupToggles or {}
			entity.ixLockerFullNameOverride = fullNameOverride
			if type(namePrefix) == "string" and string.Trim(namePrefix) ~= "" then
				entity.ixLockerNamePrefix = string.Trim(namePrefix)
			else
				entity.ixLockerNamePrefix = nil
			end
			entity.ixLockInvID = invID

			if password and password ~= "" then
				entity.password = password
				entity:SetLocked(locked == true)
				entity.Sessions = {}
				entity.PasswordAttempts = {}
			end

			entity:SetLockerState(tonumber(lockerState) or ix.contplus.LOCKER_STATE_UNLATCHED)
			entity:SetID(invID)
			entity:SetPos(pos)
			entity:SetAngles(angles)
			entity:SetModel(model or def.model)
			entity:Spawn()
			entity:SetSolid(SOLID_VPHYSICS)
			entity:PhysicsInit(SOLID_VPHYSICS)

			ix.inventory.Restore(invID, 1, 1, function(inventory)
				if inventory and IsValid(entity) then
					entity:SetInventory(inventory)
				end
			end)

			if istable(drawerInvIDs) then
				for drawerKey, drawerInvID in pairs(drawerInvIDs) do
					local drawerDef = def.drawers and def.drawers[drawerKey]
					if drawerDef and drawerInvID then
						local w, h = drawerDef.width or 4, drawerDef.height or 2
						ix.inventory.Restore(tonumber(drawerInvID), w, h, function(inventory)
							if inventory then
								inventory.vars.isBag = true
								inventory.vars.isContainer = true
								if IsValid(entity) then
									entity.ixDrawerInvIDs[drawerKey] = inventory:GetID()
									ix.contplus.ApplyDrawerBodygroup(entity, drawerKey, drawerDef)
								end
							end
						end)
					end
				end
			end

			if colorData and #colorData >= 4 then
				entity:SetColor(Color(colorData[1], colorData[2], colorData[3], colorData[4]))
			end
			if material and material ~= "" then
				entity:SetMaterial(material)
			end
			if submaterial and type(submaterial) == "table" then
				for idx, mat in pairs(submaterial) do
					entity:SetSubMaterial(tonumber(idx) or idx, mat)
				end
			end
			if skin then
				entity:SetSkin(tonumber(skin) or 0)
			end
			if freeze and IsValid(entity:GetPhysicsObject()) then
				entity:GetPhysicsObject():EnableMotion(false)
			end

			ix.contplus.RefreshLockerDisplayName(entity)
			entity:SetNWString("ixContplusDesc", def.description or "")
			entity:SetNWString("ixLockerDefId", def.id)
			timer.Simple(0.1, function()
				if IsValid(entity) then
					ix.contplus.ApplyAllLockerBodygroups(entity)
					ix.contplus.RefreshLockerLockNW(entity)
					ix.contplus.RefreshLockerPasswordNW(entity)
				end
			end)
		end

		timer.Simple(0, function()
			if not ix.shuttingDown then
				hook.Run("ContplusLockersPostLoad")
			end
		end)
	end

	function PLUGIN:LoadData()
		local contplusList, lockerList = self:GetNormalizedSaveData()
		if not istable(contplusList) then contplusList = {} end

		for _, v in ipairs(contplusList) do
			local pos, angles, invID, model, name, description, width, height = v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8]
			local password, displayName, money = v[9], v[10], v[11]
			local colorData, material, submaterial, freeze = v[12], v[13], v[14], v[15]

			invID = tonumber(invID)
			if not invID or invID < 1 then continue end

			width = width or 1
			height = height or 1
			local invType = "contplus:dynamic:" .. width .. "x" .. height
			if not ix.item.inventoryTypes[invType] then
				ix.inventory.Register(invType, width, height)
			end

			local entity = ents.Create("ix_contplus_container")
			entity.ixContplusDef = {
				name = name or "Container",
				description = description or "",
				width = width,
				height = height,
				model = model
			}
			entity:SetPos(pos)
			entity:SetAngles(angles)
			entity:Spawn()
			entity:SetModel(model)
			entity:SetSolid(SOLID_VPHYSICS)
			entity:PhysicsInit(SOLID_VPHYSICS)

			if password and password ~= "" then
				entity.password = password
				entity:SetLocked(true)
				entity.Sessions = {}
				entity.PasswordAttempts = {}
			end
			if displayName and displayName ~= "" then
				entity:SetDisplayName(displayName)
			end
			if money then
				entity:SetMoney(money)
			end

			ix.inventory.Restore(invID, width, height, function(inventory)
				inventory.vars.isBag = true
				inventory.vars.isContainer = true
				if IsValid(entity) then
					entity:SetInventory(inventory)
				end
			end)

			local phys = entity:GetPhysicsObject()
			if IsValid(phys) then
				phys:EnableMotion(true)
			end

			-- Apply color, alpha, material, submaterial, freeze
			if colorData and #colorData >= 4 then
				entity:SetColor(Color(colorData[1], colorData[2], colorData[3], colorData[4]))
			end
			if material and material ~= "" then
				entity:SetMaterial(material)
			end
			if submaterial and type(submaterial) == "table" then
				for idx, mat in pairs(submaterial) do
					entity:SetSubMaterial(tonumber(idx) or idx, mat)
				end
			end
			if freeze and IsValid(entity:GetPhysicsObject()) then
				entity:GetPhysicsObject():EnableMotion(false)
			end
		end

		self:LoadLockers(lockerList)
	end

	hook.Add("ContainerRemoved", "ContainersPlusContplus", function(entity, inventory)
		if IsValid(entity) and entity:GetClass() == "ix_contplus_container" then
			PLUGIN:SaveContplusContainers()
		end
		if IsValid(entity) and entity:GetClass() == "ix_contplus_locker" then
			PLUGIN:SaveLockers()
		end
	end)

	-- Re-apply every time this file loads (lua refresh); InitializedPlugins may not run again.
	if (ix.storage and ix.storage.Close) then
		ix.storage.Close = function(inventory)
			PLUGIN:SafeStorageClose(inventory)
		end
	end

	-- Helix copies container storageInfo (including OnPlayerClose) onto nested bag inventories.
	-- Equipment pane keeps those bag panels open inside ixStorageView, so after lua refresh the
	-- scrub hits bag invs whose close callback still references a stale activator entity.
	if (ix.storage and ix.storage.CreateContext) then
		local baseCreateContext = ix.storage.CreateContext

		function ix.storage.CreateContext(inventory, info)
			baseCreateContext(inventory, info)

			for _, item in pairs(inventory:GetItems()) do
				if (item.isBag and item.GetInventory) then
					local bagInv = item:GetInventory()

					if (bagInv and bagInv.storageInfo) then
						stripStorageCallbacks(bagInv.storageInfo)
					end
				end
			end
		end
	end

	timer.Simple(0.25, function()
		if (PLUGIN.ScrubStaleStorageInventoriesOnReload) then
			PLUGIN:ScrubStaleStorageInventoriesOnReload()
		end
	end)
end

if (SERVER) then
	-- World storage inventories are created with character_id 0. A non-zero id makes
	-- ix.char.Restore load them into that character and ix.char.Delete wipe their items.
	local WORLD_INVENTORY_PREFIXES = {"container:", "contplus:", "lootent:", "mnhrCargoAttachment:"}

	local function isWorldInventoryType(invType)
		if (!isstring(invType)) then
			return false
		end

		for _, prefix in ipairs(WORLD_INVENTORY_PREFIXES) do
			if (invType:sub(1, #prefix) == prefix) then
				return true
			end
		end

		return false
	end

	function PLUGIN:ShouldRestoreInventory(charID, invID, invType)
		if (isWorldInventoryType(invType)) then
			return false
		end
	end

	function PLUGIN:DatabaseConnected()
		-- SQLite (and slow MySQL) can fire DatabaseConnected before Helix creates ix_inventories.
		local attempts = 0

		local function tryClearWorldOwners()
			attempts = attempts + 1

			local adapter = ix.db and ix.db.config and ix.db.config.adapter or "sqlite"

			if (adapter == "sqlite") then
				local ok = sql.TableExists("ix_inventories")

				if (!ok) then
					if (attempts < 20) then
						timer.Simple(0.5, tryClearWorldOwners)
					end

					return
				end
			end

			for _, prefix in ipairs(WORLD_INVENTORY_PREFIXES) do
				local query = mysql:Update("ix_inventories")
					query:Update("character_id", 0)
					query:WhereLike("inventory_type", prefix, "%s%%")
					query:WhereNotEqual("character_id", 0)
				pcall(function()
					query:Execute()
				end)
			end
		end

		timer.Simple(0.5, tryClearWorldOwners)
	end
end

-- Base Helix GM:CanTransferItem blocks when inventory.vars.isBag is set (containers set this) and shows "nestedBags".
-- Defer full init so we run after gamemode and ix.item.list; GM replacement explicitly allows bag->inv and bag->container.
function PLUGIN:InitializedPlugins()
	timer.Simple(0, function()
		hook.Add("CanTransferItem", "ContainersPlus", function(itemObject, curInv, inventory)
		if (!itemObject or !itemObject.isBag or !inventory) then
			return
		end
		-- Destination is character/main inventory (id 0): allow (e.g. moving bag back from container).
		local destId = inventory.GetID and inventory:GetID() or inventory.id
		if (destId == 0) then
			return true
		end
		-- Allow bags into containers: return true so chain stops and base GM:CanTransferItem never runs.
		if (inventory.vars) then
			if (inventory.vars.isContainer) then
				return true
			end
			if (inventory.vars.isBag == true and type(inventory.vars.isBag) == "boolean") then
				return true
			end
			local vb = inventory.vars.isBag
			if (type(vb) == "string" and vb:sub(1, 10) == "container:") then
				return true
			end
		end
		-- Block bag-in-bag on server only
		if (curInv.id != inventory.id and SERVER and destinationIsBagInventory(inventory)) then
			local owner = itemObject:GetOwner()
			if (IsValid(owner)) then
				owner:NotifyLocalized("containersPlusNoBagInBag")
			end
			return false
		end
		if (curInv.id == inventory.id) then
			return true
		end
		return
	end)

	local gm = GAMEMODE or GM
	local baseCanTransferItem = gm.CanTransferItem

	function gm.CanTransferItem(self, itemObject, curInv, inventory)
		if (SERVER) then
			local client = itemObject and itemObject.GetOwner and itemObject:GetOwner() or nil
			if (IsValid(client) and curInv.GetReceivers) then
				local bAuthorized = false
				for _, v in ipairs(curInv:GetReceivers()) do
					if (client == v) then
						bAuthorized = true
						break
					end
				end
				if (!bAuthorized) then return false end
			end
		end

		-- Explicitly allow bag to main inv and bag to container so we don't rely on hook order.
		if (itemObject and itemObject.isBag and inventory) then
			local destId = inventory.GetID and inventory:GetID() or inventory.id
			if (destId == 0) then return true end
			if (inventory.vars) then
				if (inventory.vars.isContainer) then return true end
				if (inventory.vars.isBag == true and type(inventory.vars.isBag) == "boolean") then return true end
				local vb = inventory.vars.isBag
				if (type(vb) == "string" and vb:sub(1, 10) == "container:") then return true end
			end
		end

		if (!itemObject or !itemObject.isBag) then
			if baseCanTransferItem then
				return baseCanTransferItem(self or gm, itemObject, curInv, inventory)
			end
			return
		end

		if (inventory and inventory.vars) then
			if (inventory.vars.isContainer) then return end
			if (inventory.vars.isBag == true and type(inventory.vars.isBag) == "boolean") then return end
			local vb = inventory.vars.isBag
			if (type(vb) == "string" and vb:sub(1, 10) == "container:") then return end
		end

		local destIsBag = inventory and destinationIsBagInventory(inventory)
		if (SERVER and inventory and inventory.id != 0 and curInv.id != inventory.id and destIsBag) then
			local owner = itemObject:GetOwner()
			if (IsValid(owner)) then
				owner:NotifyLocalized("containersPlusNoBagInBag")
			end
			return false
		end

		if (inventory and inventory.id != 0 and curInv.id == inventory.id) then return end

		local bagInv = ix.item.inventories[itemObject:GetData("id")]
		if (bagInv) then
			for k, _ in bagInv:Iter() do
				if (k:GetData("equip") == true) then
					local owner = itemObject:GetOwner()
					if (owner and IsValid(owner)) then
						owner:NotifyLocalized("equippedBag")
					end
					return false
				end
			end
		end
		if baseCanTransferItem then
			return baseCanTransferItem(self or gm, itemObject, curInv, inventory)
		end
		return
	end

	-- Patch bag items: CanTransfer (block bag-in-bag only) + Open function for dropped bags
	for uniqueID, item in pairs(ix.item.list) do
		if not item.isBag then
			continue
		end

		local oldCanTransfer = item.CanTransfer
		item.CanTransfer = function(self, oldInventory, newInventory)
			local index = self:GetData("id")
			if (newInventory) then
				if (destinationIsBagInventory(newInventory)) then
					return false
				end
				if (destinationAllowsBags(newInventory)) then
					local index2 = newInventory:GetID()
					if (index == index2) then return false end
					local bagInv = self:GetInventory()
					if (bagInv) then
						for k, _ in bagInv:Iter() do
							if (k:GetData("id") == index2) then return false end
						end
					end
					return true
				end
				local index2 = newInventory:GetID()
				if (index == index2) then return false end
				local bagInv = self:GetInventory()
				if (bagInv) then
					for k, _ in bagInv:Iter() do
						if (k:GetData("id") == index2) then return false end
					end
				end
			end
			if (oldCanTransfer) then
				return oldCanTransfer(self, oldInventory, newInventory)
			end
			return not newInventory or newInventory:GetID() ~= oldInventory:GetID() or (newInventory.vars and newInventory.vars.isBag)
		end

		item.functions = item.functions or {}
		item.functions.Open = {
			name = "Open",
			icon = "icon16/briefcase.png",
			-- When item is in world, entity menu uses definition; bag inventory id comes from entity's replicated data
			OnCanRun = function(item)
				-- Prefer entity from menu panel (E on world bag); item.entity can be nil when menu is built from definition.
				local ent
				if (CLIENT) and ix.menu and IsValid(ix.menu.panel) and ix.menu.panel.GetEntity then
					ent = ix.menu.panel:GetEntity()
				end
				if not IsValid(ent) then
					ent = item.entity
				end
				if not IsValid(ent) or ent:GetClass() ~= "ix_item" then
					return false
				end
				local itemInstance = ent.ixItemID and ix.item.instances and ix.item.instances[ent.ixItemID]
				if itemInstance and itemInstance.isBag then
					local bagId = itemInstance:GetData("id")
					if bagId and ix.gui and IsValid(ix.gui["inv" .. tostring(bagId)]) then
						return false
					end
				end
				-- Allow Open when we have a valid ix_item (we only add Open to bag defs; server validates).
				return true
			end,
			-- Get entity from the open menu panel (item.entity is nilled after GetEntityMenu returns). Send our net so server opens storage.
			OnClick = function(item)
				if (CLIENT) then
					local ent = (ix.menu and IsValid(ix.menu.panel) and ix.menu.panel.GetEntity) and ix.menu.panel:GetEntity()
					if (IsValid(ent)) then
						net.Start("ixContainersPlusOpenBag")
							net.WriteEntity(ent)
						net.SendToServer()
					end
				end
				return false
			end,
			OnRun = function(item)
				if (SERVER) then
					local client = item.player
					local inventory = item:GetInventory()

					if (IsValid(client) and client:IsPlayer() and inventory) then
						local name = item.GetName and item:GetName() or L(item.name or "Bag")
						ix.storage.Open(client, inventory, {
							entity = item.entity,
							name = name,
							bMultipleUsers = true,
							searchTime = 0,
						})
					end
				end

				return false
			end,
		}
	end
	end)
end

local function bagAcceptsItemByContainerRules(bagItem, targetItem)
	if not bagItem or not targetItem then return false end
	local bagDef = ix.item.list[bagItem.uniqueID] or bagItem
	local targetDef = ix.item.list[targetItem.uniqueID] or targetItem
	if not bagDef then return false end

	local allowedItems = bagDef.AcceptableItems
	local allowedBases = bagDef.AcceptableBases

	if not istable(allowedItems) and not istable(allowedBases) then
		return true
	end

	if istable(allowedItems) and allowedItems[targetItem.uniqueID] then
		return true
	end

	local base = targetDef and targetDef.base
	if istable(allowedBases) and isstring(base) and allowedBases[base] then
		return true
	end

	return false
end

function PLUGIN:CanPlayerTakeItem(client, itemEntity)
	if (CLIENT) then return end
	if not (IsValid(client) and client:GetCharacter() and IsValid(itemEntity)) then return end
	if (itemEntity:GetClass() ~= "ix_item") then return end

	local itemTable = itemEntity.GetItemTable and itemEntity:GetItemTable()
	if not itemTable then return end
	if itemTable.isBag then return end

	local mainInv = client:GetCharacter():GetInventory()
	if not mainInv then return end

	local iw, ih = itemTable.width or 1, itemTable.height or 1
	local x, y = mainInv:FindEmptySlot(iw, ih, true)
	if x and y then
		return
	end

	local mainItems = mainInv:GetItems()
	if not istable(mainItems) then return end

	for _, bagItem in pairs(mainItems) do
		if not (bagItem and bagItem.isBag and bagItem.GetInventory) then
			continue
		end
		if not bagAcceptsItemByContainerRules(bagItem, itemTable) then
			continue
		end

		local bagInv = bagItem:GetInventory()
		if not bagInv then continue end
		-- Quiet pre-check (items, categories, bases) so refusing bags are skipped without notification spam;
		-- the loop then keeps going to the next bag.
		if bagInv.AcceptsItem and not bagInv:AcceptsItem(itemTable) then continue end
		-- Let Transfer choose the exact placement so we don't reject valid fits due
		-- to pre-check differences (e.g. rotated-size or plugin-specific slot logic).
		local moved = itemTable:Transfer(bagInv:GetID(), nil, nil, client)
		if moved then
			return false
		end
	end
end

-- onComplete(count) is optional; called when done (async if Restore was needed).
local function refreshBagSizes(onComplete)
	-- Restore() is server-only (Helix uses global `mysql`); shared plugin load runs timers on client too (e.g. lua refresh).
	if CLIENT then
		if onComplete then onComplete(0) end
		return
	end

	local list = ix.item.list
	local instances = ix.item.instances
	local inventories = ix.item.inventories
	if not list or not instances or not inventories then
		if onComplete then onComplete(0) end
		return
	end

	local toRestore = {}
	local toUpdate = {}
	for _, item in pairs(instances) do
		if not (item and item.isBag) then continue end
		local bagId = item.GetData and item:GetData("id")
		if not bagId then continue end
		local def = item.uniqueID and list[item.uniqueID]
		if not def then continue end
		local w = def.invWidth or def.width
		local h = def.invHeight or def.height
		if not w or not h then continue end

		local inv = inventories[bagId] or inventories[tostring(bagId)]
		if inv then
			table.insert(toUpdate, { inv = inv, w = w, h = h })
		else
			toRestore[bagId] = { w, h }
		end
	end

	local count = 0
	for _, u in ipairs(toUpdate) do
		u.inv.w = u.w
		u.inv.h = u.h
		if rawget(u.inv, "width") then u.inv.width = u.w end
		if rawget(u.inv, "height") then u.inv.height = u.h end
		count = count + 1
	end

	local function finish()
		if onComplete then onComplete(count) end
	end

	if next(toRestore) and ix.inventory.Restore and mysql then
		local done = false

		ix.inventory.Restore(toRestore, nil, nil, function()
			if done then return end
			done = true

			for bagId, wh in pairs(toRestore) do
				local inv = inventories[bagId] or inventories[tostring(bagId)]
				if inv then
					inv.w = wh[1]
					inv.h = wh[2]
					if rawget(inv, "width") then inv.width = wh[1] end
					if rawget(inv, "height") then inv.height = wh[2] end
					count = count + 1
				end
			end
			finish()
		end)
	else
		finish()
	end
end

concommand.Add("ix_refreshbags", function(ply)
	if CLIENT then return end
	if IsValid(ply) and not ply:IsSuperAdmin() then return end
	refreshBagSizes(function(count)
		if IsValid(ply) then
			ply:ChatPrint("[Containers Plus] Refreshed " .. tostring(count) .. " bag inventory size(s).")
		else
			print("[Containers Plus] Refreshed " .. tostring(count) .. " bag inventory size(s).")
		end
	end)
end)

-- Properties for ix_contplus_container (Set Password, Set Name)
properties.Add("contplus_setpassword", {
	MenuLabel = "Set Password",
	Order = 400,
	MenuIcon = "icon16/lock_edit.png",

	Filter = function(self, entity, client)
		local cls = entity:GetClass()
		if cls ~= "ix_contplus_container" and cls ~= "ix_contplus_locker" then return false end
		if cls == "ix_contplus_locker" and ix.contplus.LockerHasLocksystemLock and ix.contplus.LockerHasLocksystemLock(entity) then
			return false
		end
		if not gamemode.Call("CanProperty", client, "contplus_setpassword", entity) then return false end
		return true
	end,

	Action = function(self, entity)
		Derma_StringRequest(L("containerPasswordWrite"), "", "", function(text)
			self:MsgStart()
				net.WriteEntity(entity)
				net.WriteString(text)
			self:MsgEnd()
		end)
	end,

	Receive = function(self, length, client)
		local entity = net.ReadEntity()
		if not IsValid(entity) then return end
		if not self:Filter(entity, client) then return end

		local password = net.ReadString()
		if ix.contplus.ServerApplyContainerPlusPassword then
			ix.contplus.ServerApplyContainerPlusPassword(entity, password, client)
		end
	end
})

properties.Add("contplus_setname", {
	MenuLabel = "Set Name",
	Order = 400,
	MenuIcon = "icon16/tag_blue_edit.png",

	Filter = function(self, entity, client)
		local cls = entity:GetClass()
		if cls ~= "ix_contplus_container" and cls ~= "ix_contplus_locker" then return false end
		if not gamemode.Call("CanProperty", client, "contplus_setname", entity) then return false end
		return true
	end,

	Action = function(self, entity)
		Derma_StringRequest(L("containerNameWrite"), "", entity:GetDisplayName(), function(text)
			self:MsgStart()
				net.WriteEntity(entity)
				net.WriteString(text)
			self:MsgEnd()
		end)
	end,

	Receive = function(self, length, client)
		local entity = net.ReadEntity()
		if not IsValid(entity) then return end
		if not self:Filter(entity, client) then return end

		local name = net.ReadString()
		if name:len() ~= 0 then
			if entity:GetClass() == "ix_contplus_locker" then
				local prefixPart, assignTyped = ix.contplus.ParseLockerAdminNameInput(name)
				if not prefixPart or prefixPart == "" then
					client:Notify("Invalid locker name (empty prefix). Use text before ':' or a full title.")
					return
				end

				entity.ixLockerFullNameOverride = nil
				entity.ixLockerNamePrefix = prefixPart
				if assignTyped ~= nil then
					entity.ixLockerAssignee = assignTyped
				end

				ix.contplus.RefreshLockerDisplayName(entity)
			else
				entity:SetDisplayName(name)
			end
			client:NotifyLocalized("containerName", name)
		else
			if entity:GetClass() == "ix_contplus_locker" then
				entity.ixLockerFullNameOverride = nil
				entity.ixLockerNamePrefix = nil
				local def = ix.contplus.GetLockerDefForEntity(entity)
				entity.ixLockerAssignee = def and def.defaultSuffix or "Unassigned"
				ix.contplus.RefreshLockerDisplayName(entity)
			else
				local def = entity.ixContplusDef
				if def and def.name then
					entity:SetDisplayName(def.name)
				end
			end
			client:NotifyLocalized("containerNameRemove")
		end

		if SERVER and PLUGIN.SaveContplusContainers then
			PLUGIN:SaveContplusContainers()
		end
		if SERVER and PLUGIN.SaveLockers and entity:GetClass() == "ix_contplus_locker" then
			PLUGIN:SaveLockers()
		end
	end
})

-- Run on server start, restart, and lua refresh. Server only (see refreshBagSizes).
if SERVER then
	timer.Simple(0, function()
		refreshBagSizes(function() end)
	end)
	timer.Simple(60, function()
		refreshBagSizes(function() end)
	end)
end