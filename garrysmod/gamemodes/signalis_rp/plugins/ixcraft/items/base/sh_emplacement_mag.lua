ITEM.name = "Emplacement Magazine"
ITEM.description = "Feed device for an emplacement weapon."
ITEM.model = "models/Items/BoxSRounds.mdl"
ITEM.width = 2
ITEM.height = 2
ITEM.category = "Emplacement"
ITEM.capacity = 75
ITEM.allowedAmmo = {}
ITEM.weight = 1.5

--- Normalize list tables that came back from net/pon with string keys (so # returns 0).
local function normalizeRoundsList(list)
	if (!istable(list)) then
		return {}
	end

	local out = {}

	for i = 1, 512 do
		local v = list[i]

		if (v == nil) then
			v = list[tostring(i)]
		end

		if (v == nil) then
			break
		end

		out[i] = v
	end

	if (#out > 0) then
		return out
	end

	-- Sparse / unordered fallback.
	local keys = {}

	for k, v in pairs(list) do
		local i = tonumber(k)

		if (i and (isstring(v) or isnumber(v))) then
			keys[#keys + 1] = i
		end
	end

	table.sort(keys)

	for _, i in ipairs(keys) do
		out[#out + 1] = list[i] or list[tostring(i)]
	end

	return out
end

function ITEM:GetRoundsList()
	-- Never SetData empty from a read — that wiped counts on world-entity tooltips.
	local list = normalizeRoundsList(self:GetData("roundsList", nil))

	-- Keep a compact roundCount in sync so world entity NetVars show the right tooltip.
	if (SERVER and #list > 0) then
		local raw = self:GetData("roundCount", nil)
		local stored = (raw != nil) and tonumber(raw) or nil

		if (stored != #list) then
			self:SetData("roundCount", #list)
		end
	end

	return list
end

function ITEM:SetRoundsList(list)
	list = normalizeRoundsList(list)
	self:SetData("roundsList", list)
	self:SetData("roundCount", #list)
end

function ITEM:GetRoundCount()
	-- GMod tonumber(nil) errors with "value expected" — never pass nil.
	local raw = self:GetData("roundCount", nil)

	if (raw != nil) then
		local stored = tonumber(raw)

		if (stored != nil) then
			return math.max(0, math.floor(stored))
		end
	end

	return #self:GetRoundsList()
end

function ITEM:GetDescription()
	local count = self:GetRoundCount()
	local cap = tonumber(self.capacity) or 0
	local base = tostring(self.description or "Emplacement magazine.")

	return string.format("%s\nLoaded: %d / %d", base, count, cap)
end

function ITEM:GetWeight()
	local base = tonumber(self.weight) or 0
	local list = self:GetRoundsList()
	local extra = 0

	for _, ammoType in ipairs(list) do
		local w

		if (ix.itemforge and ix.itemforge.GetAmmoBulletWeight) then
			local raw = ix.itemforge.GetAmmoBulletWeight(nil, ammoType)
			w = (raw != nil) and tonumber(raw) or nil
		elseif (ix.itemforge and ix.itemforge.GetBulletWeight) then
			local raw = ix.itemforge.GetBulletWeight(ammoType)
			w = (raw != nil) and tonumber(raw) or nil
		end

		extra = extra + (w or 0.01)
	end

	return base + extra
end

--- Ensure world entities have a grab-able physics object (gred meshes often lack one / are too heavy for hands).
function ITEM:OnEntityCreated(entity)
	if (!IsValid(entity)) then
		return
	end

	if (ix.emplacement and ix.emplacement.EnsureItemGrabPhysics) then
		ix.emplacement.EnsureItemGrabPhysics(entity, self)

		timer.Simple(0, function()
			if (IsValid(entity)) then
				ix.emplacement.EnsureItemGrabPhysics(entity, self)
			end
		end)

		return
	end

	local function ensurePhys()
		local phys = entity:GetPhysicsObject()

		if (IsValid(phys)) then
			phys:Wake()
			phys:EnableMotion(true)
			return true
		end

		entity:PhysicsInit(SOLID_VPHYSICS)
		phys = entity:GetPhysicsObject()

		if (IsValid(phys)) then
			phys:Wake()
			phys:EnableMotion(true)
			return true
		end

		local mins, maxs = entity:GetModelBounds()

		if (!mins or !maxs or mins:DistToSqr(maxs) < 1) then
			mins = Vector(-10, -6, -4)
			maxs = Vector(10, 6, 4)
		end

		entity:PhysicsInitBox(mins, maxs)
		entity:SetCollisionBounds(mins, maxs)
		phys = entity:GetPhysicsObject()

		if (IsValid(phys)) then
			phys:Wake()
			phys:EnableMotion(true)
			return true
		end

		return false
	end

	ensurePhys()

	timer.Simple(0, function()
		if (IsValid(entity)) then
			ensurePhys()
		end
	end)
end

local function getAllowedAmmoMap(item)
	local allowed = item.allowedAmmo

	if (istable(allowed)) then
		local out = {}

		for k, v in pairs(allowed) do
			if (isnumber(k) and isstring(v)) then
				out[string.lower(v)] = true
			elseif (isstring(k) and v) then
				out[string.lower(k)] = true
			end
		end

		return out
	end

	return {}
end

local function getItemRoundCount(invItem, def)
	if (ix.itemforge and ix.itemforge.GetItemRoundCount) then
		return tonumber(ix.itemforge.GetItemRoundCount(invItem, def)) or 0
	end

	return tonumber(invItem:GetData("rounds", def and (def.ammoAmount or 1) or 1)) or 0
end

local function findAmmoStacks(client, allowed)
	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()
	local found = {}

	if (!inventory or !ix.itemforge) then
		return found
	end

	for _, invItem in pairs(inventory:GetItems()) do
		local def = ix.item.list[invItem.uniqueID]

		if (!def) then
			continue
		end

		local ammoType
		local isCan = false

		if (ix.itemforge.IsAmmoContainerDef and ix.itemforge.IsAmmoContainerDef(def)) then
			isCan = true
			ammoType = ix.itemforge.GetStoredAmmoType and ix.itemforge.GetStoredAmmoType(invItem, def)
		elseif (ix.itemforge.IsAmmoItemDef and ix.itemforge.IsAmmoItemDef(def)) then
			ammoType = ix.itemforge.GetAmmoType(def)
		else
			continue
		end

		if (!ammoType or !allowed[ammoType]) then
			continue
		end

		local rounds = getItemRoundCount(invItem, def)

		if (rounds <= 0) then
			continue
		end

		found[#found + 1] = {
			item = invItem,
			ammoType = ammoType,
			rounds = rounds,
			isCan = isCan,
			label = (ix.itemforge.GetAmmoTypeDisplayLabel and ix.itemforge.GetAmmoTypeDisplayLabel(ammoType)) or ammoType,
		}
	end

	-- Prefer ammo cans (bulk) before loose packs when loading.
	table.sort(found, function(a, b)
		if (a.isCan != b.isCan) then
			return a.isCan and !b.isCan
		end

		return (a.rounds or 0) > (b.rounds or 0)
	end)

	return found
end

local function consumeOneRound(stack)
	local item = stack.item

	if (!item) then
		return false
	end

	local def = ix.item.list[item.uniqueID]
	local rounds = getItemRoundCount(item, def)

	if (rounds <= 1) then
		if (stack.isCan or (def and ix.itemforge and ix.itemforge.IsAmmoContainerDef and ix.itemforge.IsAmmoContainerDef(def))) then
			if (ix.itemforge.ShouldKeepEmptyAmmoContainer and ix.itemforge.ShouldKeepEmptyAmmoContainer(def)) then
				item:SetData("rounds", 0)
				item:SetData("storedAmmoType", nil)
			else
				item:Remove()
			end
		elseif (def and ix.itemforge and ix.itemforge.ShouldKeepEmptyAmmoItem and ix.itemforge.ShouldKeepEmptyAmmoItem(def)) then
			item:SetData("rounds", 0)
		else
			item:Remove()
		end
	else
		item:SetData("rounds", rounds - 1)
	end

	return true
end

--- Deposit one round into an ammo can (preferred) or loose ammo pack.
local function depositOneRound(client, ammoType)
	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()

	if (!inventory or !ix.itemforge) then
		return false
	end

	ammoType = ix.itemforge.NormalizeAmmoType and ix.itemforge.NormalizeAmmoType(ammoType) or string.lower(tostring(ammoType or ""))

	if (ammoType == "") then
		return false
	end

	local partialCan, emptyCan

	for _, invItem in pairs(inventory:GetItems()) do
		local def = ix.item.list[invItem.uniqueID]

		if (!def or !ix.itemforge.IsAmmoContainerDef or !ix.itemforge.IsAmmoContainerDef(def)) then
			continue
		end

		local cap = ix.itemforge.GetAmmoContainerCapacity(def) or 0
		local rounds = getItemRoundCount(invItem, def)

		if (rounds >= cap) then
			continue
		end

		local stored = ix.itemforge.GetStoredAmmoType and ix.itemforge.GetStoredAmmoType(invItem, def)

		if (stored == ammoType) then
			partialCan = invItem
			break
		elseif (!stored and rounds <= 0 and !emptyCan) then
			emptyCan = invItem
		end
	end

	local can = partialCan or emptyCan

	if (can) then
		local def = ix.item.list[can.uniqueID]
		local rounds = getItemRoundCount(can, def)
		can:SetData("rounds", rounds + 1)
		can:SetData("storedAmmoType", ammoType)

		return true
	end

	if (ix.itemforge.IsAmmoItemDef and ix.itemforge.AddStackableToInventory) then
		local singleID

		for uniqueID, def in pairs(ix.item.list) do
			if (ix.itemforge.IsAmmoItemDef(def) and ix.itemforge.GetAmmoType(def) == ammoType) then
				local limit = tonumber(def.ammoAmount or def.stacklimit) or 1

				if (limit == 1) then
					singleID = uniqueID
					break
				end

				if (!singleID) then
					singleID = uniqueID
				end
			end
		end

		if (singleID) then
			local added = ix.itemforge.AddStackableToInventory(inventory, singleID, 1, {
				rounds = 1,
				_ixforgePreserveCount = true,
			})

			if ((tonumber(added) or 0) >= 1) then
				return true
			end
		end
	end

	return false
end

local LOAD_MOVE_CANCEL_DIST = 24

local function startRoundLoad(client, itemID, ammoType, label)
	local function loadOne()
		if (!IsValid(client)) then
			return
		end

		local inst = ix.item.instances[itemID]

		if (!inst) then
			client:Notify("Magazine is gone.")
			return
		end

		if (client.ixEmpMagLoadOrigin and client:GetPos():DistToSqr(client.ixEmpMagLoadOrigin) > (LOAD_MOVE_CANCEL_DIST * LOAD_MOVE_CANCEL_DIST)) then
			client:SetAction(false)
			client.ixEmpMagLoadOrigin = nil
			client:Notify("Loading cancelled.")
			return
		end

		local capacity = tonumber(inst.capacity) or 0
		local list = inst:GetRoundsList()

		if (#list >= capacity) then
			client.ixEmpMagLoadOrigin = nil
			client:Notify("Magazine full.")
			return
		end

		local stacks = findAmmoStacks(client, {[ammoType] = true})

		if (#stacks <= 0) then
			client.ixEmpMagLoadOrigin = nil
			client:Notify(string.format("Loaded %d rounds. No more %s.", #list, label or ammoType))
			return
		end

		local character = client:GetCharacter()
		local perRound = ix.emplacement.GetMagLoadTimePerRound(character)
		local count = #list
		local actionText = string.format("Loading round %d/%d...", count + 1, capacity)

		client:SetAction(actionText, perRound, function()
			if (!IsValid(client)) then
				return
			end

			local live = ix.item.instances[itemID]

			if (!live) then
				return
			end

			if (client.ixEmpMagLoadOrigin and client:GetPos():DistToSqr(client.ixEmpMagLoadOrigin) > (LOAD_MOVE_CANCEL_DIST * LOAD_MOVE_CANCEL_DIST)) then
				client.ixEmpMagLoadOrigin = nil
				client:Notify("Loading cancelled.")
				return
			end

			local again = findAmmoStacks(client, {[ammoType] = true})

			if (#again <= 0) then
				client.ixEmpMagLoadOrigin = nil
				client:Notify(string.format("Loaded %d rounds.", live:GetRoundCount()))
				return
			end

			local roundsList = live:GetRoundsList()
			local cap = tonumber(live.capacity) or 0

			if (#roundsList >= cap) then
				client.ixEmpMagLoadOrigin = nil
				client:Notify("Magazine full.")
				return
			end

			if (!consumeOneRound(again[1])) then
				client.ixEmpMagLoadOrigin = nil
				client:Notify("Could not take round from inventory.")
				return
			end

			roundsList[#roundsList + 1] = ammoType
			live:SetRoundsList(roundsList)

			loadOne()
		end)
	end

	client.ixEmpMagLoadOrigin = client:GetPos()
	loadOne()
end

local function startRoundUnload(client, itemID)
	local function unloadOne()
		if (!IsValid(client)) then
			return
		end

		local inst = ix.item.instances[itemID]

		if (!inst) then
			client:Notify("Magazine is gone.")
			return
		end

		if (client.ixEmpMagUnloadOrigin and client:GetPos():DistToSqr(client.ixEmpMagUnloadOrigin) > (LOAD_MOVE_CANCEL_DIST * LOAD_MOVE_CANCEL_DIST)) then
			client:SetAction(false)
			client.ixEmpMagUnloadOrigin = nil
			client:Notify("Unloading cancelled.")
			return
		end

		local list = inst:GetRoundsList()

		if (#list <= 0) then
			client.ixEmpMagUnloadOrigin = nil
			client:Notify("Magazine empty.")
			return
		end

		local character = client:GetCharacter()
		local perRound = ix.emplacement.GetMagLoadTimePerRound(character)
		local actionText = string.format("Unloading round %d...", #list)

		client:SetAction(actionText, perRound, function()
			if (!IsValid(client)) then
				return
			end

			local live = ix.item.instances[itemID]

			if (!live) then
				return
			end

			if (client.ixEmpMagUnloadOrigin and client:GetPos():DistToSqr(client.ixEmpMagUnloadOrigin) > (LOAD_MOVE_CANCEL_DIST * LOAD_MOVE_CANCEL_DIST)) then
				client.ixEmpMagUnloadOrigin = nil
				client:Notify("Unloading cancelled.")
				return
			end

			local roundsList = live:GetRoundsList()

			if (#roundsList <= 0) then
				client.ixEmpMagUnloadOrigin = nil
				client:Notify("Magazine empty.")
				return
			end

			local ammoType = roundsList[#roundsList]

			if (!depositOneRound(client, ammoType)) then
				client.ixEmpMagUnloadOrigin = nil
				client:Notify("No space for unloaded rounds.")
				return
			end

			table.remove(roundsList)
			live:SetRoundsList(roundsList)

			if (#roundsList <= 0) then
				client.ixEmpMagUnloadOrigin = nil
				client:Notify("Magazine empty.")
				return
			end

			unloadOne()
		end)
	end

	client.ixEmpMagUnloadOrigin = client:GetPos()
	unloadOne()
end

ITEM.functions.LoadMagazine = {
	name = "Load Magazine",
	tip = "Load rounds from ammo packs or ammo cans.",
	icon = "icon16/add.png",
	OnCanRun = function(item)
		return IsValid(item.player) and item:GetRoundCount() < (tonumber(item.capacity) or 0)
	end,
	OnRun = function(item)
		local client = item.player

		if (!IsValid(client)) then
			return false
		end

		local allowed = getAllowedAmmoMap(item)
		local stacks = findAmmoStacks(client, allowed)

		if (#stacks <= 0) then
			client:Notify("You have no compatible ammunition.")
			return false
		end

		local choices = {}
		local byType = {}

		for _, stack in ipairs(stacks) do
			byType[stack.ammoType] = byType[stack.ammoType] or {label = stack.label, ammoType = stack.ammoType}
		end

		for _, info in pairs(byType) do
			choices[#choices + 1] = info.label
			choices[info.label] = info
		end

		table.sort(choices)

		client:RequestString("Load Magazine", "Select ammunition type:", function(text)
			if (!IsValid(client) or !item or !item.GetID) then
				return
			end

			local inst = ix.item.instances[item:GetID()]

			if (!inst) then
				return
			end

			local info = choices[text]

			if (!info) then
				for _, label in ipairs(choices) do
					if (string.lower(label) == string.lower(text or "")) then
						info = choices[label]
						break
					end
				end
			end

			if (!info) then
				client:Notify("Unknown ammunition type.")
				return
			end

			startRoundLoad(client, inst:GetID(), info.ammoType, info.label)
		end, choices[1] or "")

		return false
	end,
}

ITEM.functions.UnloadMagazine = {
	name = "Unload Magazine",
	tip = "Unload rounds into ammo cans or packs (LIFO).",
	icon = "icon16/delete.png",
	OnCanRun = function(item)
		return IsValid(item.player) and item:GetRoundCount() > 0
	end,
	OnRun = function(item)
		local client = item.player

		if (!IsValid(client)) then
			return false
		end

		startRoundUnload(client, item:GetID())

		return false
	end,
}
