-- Pack / unpack helpers for schema ammo items (ITEM.ammoPack = loose|box|carton).
-- Size tags and capacities live here; the items themselves are real schema files under
-- schema/items/ammo/sh_<ammoType>.lua, sh_<ammoType>_box.lua, sh_<ammoType>_carton.lua.
ix.itemforge = ix.itemforge or {}

ix.itemforge.AMMO_PACK_UNPACK_TIME = 5
ix.itemforge.AMMO_PACK_BOX_MULT = 5
ix.itemforge.AMMO_PACK_CARTON_MULT = 5 -- cartons hold this many boxes
ix.itemforge.AMMO_PACK_BOX_WEIGHT_MULT = 0.9 -- 10% lighter than loose total
ix.itemforge.AMMO_PACK_CARTON_WEIGHT_MULT = 0.8 -- 20% lighter than loose total

-- Loose stack size per size tag (box/carton derived from multipliers above).
-- canMult: ammo-can/crate capacity multiplier vs ITEM.ammoCapacity for that size.
ix.itemforge.AMMO_SIZES = {
	small = {loose = 30, canMult = 1.5},
	medium = {loose = 20, canMult = 1},
	large = {loose = 8, canMult = 0.5},
	lightcannon = {loose = 4, canMult = 0.1},
	mediumcannon = {loose = 2, canMult = 0.03},
	largecannon = {loose = 1, canMult = 0.01},
}

-- Caliber → size tag.
ix.itemforge.AMMO_TYPE_SIZES = {
	["8x22mm"] = "small",
	["665x35mm"] = "small",
	["10x20mm"] = "medium",
	["762x51mm"] = "medium",
	["12x41mmsr"] = "large",
	["16x80mm"] = "large",
	["16x80mmapfsds"] = "large",
	["16x80mmheiap"] = "large",
	["16x80mmslug"] = "large",
	["185x70mmflechette"] = "large",
	["185x70mmbuckshot"] = "large",
	["185x70mmslug"] = "large",
	["185x70mmsabotslug"] = "large",
	["185x70mmdragonsbreath"] = "large",
	["185x70mmexplosiveslug"] = "large",
	["185x70mmhollowpointslug"] = "large",
	["265x80mml"] = "lightcannon",
	["265x100mmhe"] = "lightcannon",
	["ammostun"] = "mediumcannon",
	["ammolaser"] = "largecannon",
	["44x537mmheat"] = "largecannon",
	-- legacy aliases
	["ammo8mm"] = "small",
	["ammo10mm"] = "medium",
	["ammo12mm"] = "large",
	["ammo762mm"] = "medium",
	["ammo762x51mm"] = "medium",
	["ammoflare"] = "lightcannon",
	["flechette12g"] = "large",
	["nitro16mm"] = "large",
}

local function normalizePack(pack)
	pack = tostring(pack or "loose"):lower()
	if pack == "box" or pack == "carton" or pack == "loose" then
		return pack
	end
	return "loose"
end

function ix.itemforge.IsDeprecatedAmmoItem(itemTable)
	if not istable(itemTable) then return false end
	if itemTable.ammoDeprecated == true then return true end
	local cat = tostring(itemTable.category or "")
	return cat:upper() == "DEPRECATED"
end

function ix.itemforge.GetAmmoPackTier(itemTable)
	if not istable(itemTable) then return "loose" end
	return normalizePack(rawget(itemTable, "ammoPack") or itemTable.ammoPack)
end

function ix.itemforge.IsAmmoSealedPack(itemTable)
	local pack = ix.itemforge.GetAmmoPackTier(itemTable)
	return pack == "box" or pack == "carton"
end

function ix.itemforge.IsAmmoLooseItem(itemTable)
	if not ix.itemforge.IsAmmoItemDef(itemTable) then return false end
	if ix.itemforge.IsDeprecatedAmmoItem(itemTable) then return false end
	return ix.itemforge.GetAmmoPackTier(itemTable) == "loose"
end

function ix.itemforge.GetAmmoSizeTag(ammoTypeOrItem)
	local ammoType = ammoTypeOrItem
	if istable(ammoTypeOrItem) then
		local tagged = rawget(ammoTypeOrItem, "ammoSize") or ammoTypeOrItem.ammoSize
		if isstring(tagged) and tagged ~= "" then
			return string.lower(tagged)
		end
		ammoType = ix.itemforge.GetAmmoType(ammoTypeOrItem)
	end
	ammoType = ix.itemforge.NormalizeAmmoType(ammoType)
	if not ammoType then return nil end
	return ix.itemforge.AMMO_TYPE_SIZES[ammoType]
end

function ix.itemforge.GetAmmoSizeDef(sizeTag)
	sizeTag = string.lower(tostring(sizeTag or ""))
	return ix.itemforge.AMMO_SIZES[sizeTag]
end

function ix.itemforge.GetAmmoLooseStackLimit(ammoTypeOrItem)
	local sizeTag = ix.itemforge.GetAmmoSizeTag(ammoTypeOrItem)
	local sizeDef = ix.itemforge.GetAmmoSizeDef(sizeTag)
	if sizeDef and tonumber(sizeDef.loose) then
		return math.max(math.floor(tonumber(sizeDef.loose)), 1)
	end
	if istable(ammoTypeOrItem) then
		-- Never call GetAmmoStackLimit here: that function uses pack capacity helpers
		-- which call back into this one (stack overflow).
		local limit = tonumber(rawget(ammoTypeOrItem, "stacklimit"))
		if limit == nil then
			limit = tonumber(ammoTypeOrItem.stacklimit)
		end
		if not limit or limit < 1 then
			limit = tonumber(rawget(ammoTypeOrItem, "ammoAmount"))
			if limit == nil then
				limit = tonumber(ammoTypeOrItem.ammoAmount)
			end
		end
		limit = math.floor(tonumber(limit) or 1)
		if limit < 1 then limit = 1 end
		return limit
	end
	return 1
end

function ix.itemforge.GetAmmoBoxCapacity(ammoTypeOrItem)
	return ix.itemforge.GetAmmoLooseStackLimit(ammoTypeOrItem) * ix.itemforge.AMMO_PACK_BOX_MULT
end

function ix.itemforge.GetAmmoCartonCapacity(ammoTypeOrItem)
	return ix.itemforge.GetAmmoBoxCapacity(ammoTypeOrItem) * ix.itemforge.AMMO_PACK_CARTON_MULT
end

function ix.itemforge.GetAmmoPackCapacity(itemTable)
	local pack = ix.itemforge.GetAmmoPackTier(itemTable)
	if pack == "box" then
		return ix.itemforge.GetAmmoBoxCapacity(itemTable)
	end
	if pack == "carton" then
		return ix.itemforge.GetAmmoCartonCapacity(itemTable)
	end
	return ix.itemforge.GetAmmoLooseStackLimit(itemTable)
end

function ix.itemforge.GetAmmoPackWeightMultiplier(itemTable)
	local pack = ix.itemforge.GetAmmoPackTier(itemTable)
	if pack == "box" then
		return ix.itemforge.AMMO_PACK_BOX_WEIGHT_MULT
	end
	if pack == "carton" then
		return ix.itemforge.AMMO_PACK_CARTON_WEIGHT_MULT
	end
	return 1
end

function ix.itemforge.GetAmmoPackUniqueID(ammoType, pack)
	ammoType = ix.itemforge.NormalizeAmmoType(ammoType)
	if not ammoType then return nil end
	pack = normalizePack(pack)
	if pack == "loose" then
		return ammoType
	end
	return ammoType .. "_" .. pack
end

function ix.itemforge.GetAmmoPackItemDef(ammoType, pack)
	local uid = ix.itemforge.GetAmmoPackUniqueID(ammoType, pack)
	return uid and ix.item.list and ix.item.list[uid] or nil
end

function ix.itemforge.CountInventorySlotsNeededForAmmo(uniqueID, rounds)
	local def = ix.item.list and ix.item.list[uniqueID]
	if not def then return 0 end
	rounds = math.max(math.floor(tonumber(rounds) or 0), 0)
	if rounds <= 0 then return 0 end
	local limit = ix.itemforge.GetAmmoStackLimit(def)
	if limit < 1 then limit = 1 end
	return math.ceil(rounds / limit)
end

-- Temporarily clear an item's footprint so FindEmptySlot can reuse that space (e.g. unpack-in-place).
local function temporarilyFreeItemSlots(inventory, item)
	if not inventory or not item then
		return function() end
	end

	local gx = tonumber(item.gridX)
	local gy = tonumber(item.gridY)
	if not gx or not gy then
		return function() end
	end

	local w = math.max(math.floor(tonumber(item.width) or 1), 1)
	local h = math.max(math.floor(tonumber(item.height) or 1), 1)
	local saved = {}

	for x = gx, gx + w - 1 do
		for y = gy, gy + h - 1 do
			if inventory.slots and inventory.slots[x] then
				saved[#saved + 1] = {x = x, y = y, prev = inventory.slots[x][y]}
				inventory.slots[x][y] = nil
			end
		end
	end

	return function()
		for _, spot in ipairs(saved) do
			inventory.slots = inventory.slots or {}
			inventory.slots[spot.x] = inventory.slots[spot.x] or {}
			inventory.slots[spot.x][spot.y] = spot.prev
		end
	end
end

local function inventoryHasFreeSlots(inventory, width, height, count)
	if not inventory or not inventory.FindEmptySlot then
		return false
	end
	count = math.max(math.floor(tonumber(count) or 0), 0)
	if count <= 0 then return true end
	width = math.max(math.floor(tonumber(width) or 1), 1)
	height = math.max(math.floor(tonumber(height) or 1), 1)

	-- Probe by temporarily marking slots; Helix FindEmptySlot respects occupied grid.
	local reserved = {}
	for i = 1, count do
		local x, y = inventory:FindEmptySlot(width, height, false)
		if not x then
			for _, spot in ipairs(reserved) do
				if inventory.slots and inventory.slots[spot.x] then
					inventory.slots[spot.x][spot.y] = spot.prev
				end
			end
			return false
		end
		local prev = inventory.slots and inventory.slots[x] and inventory.slots[x][y]
		reserved[#reserved + 1] = {x = x, y = y, prev = prev}
		inventory.slots = inventory.slots or {}
		inventory.slots[x] = inventory.slots[x] or {}
		-- Occupy this slot for subsequent FindEmptySlot calls.
		inventory.slots[x][y] = inventory.slots[x][y] or 0
	end
	for _, spot in ipairs(reserved) do
		if inventory.slots and inventory.slots[spot.x] then
			inventory.slots[spot.x][spot.y] = spot.prev
		end
	end
	return true
end

-- freeItem: optional pack being unpacked; its cells count as free for the fit check.
function ix.itemforge.CanInventoryFitItems(inventory, uniqueID, count, freeItem)
	local def = ix.item.list and ix.item.list[uniqueID]
	if not inventory or not def then return false end
	count = math.max(math.floor(tonumber(count) or 0), 0)
	if count <= 0 then return true end

	local restore = temporarilyFreeItemSlots(inventory, freeItem)
	local ok = inventoryHasFreeSlots(inventory, def.width or 1, def.height or 1, count)
	restore()
	return ok
end

function ix.itemforge.CanInventoryFitAmmoStacks(inventory, uniqueID, rounds, freeItem)
	local def = ix.item.list and ix.item.list[uniqueID]
	if not inventory or not def then return false end
	rounds = math.max(math.floor(tonumber(rounds) or 0), 0)
	if rounds <= 0 then return true end

	-- Prefer filling existing partial stacks first.
	local limit = ix.itemforge.GetAmmoStackLimit(def)
	local remaining = rounds
	if inventory.GetItems then
		for _, it in pairs(inventory:GetItems()) do
			if remaining <= 0 then break end
			if it and it.uniqueID == uniqueID and it ~= freeItem then
				local n = ix.itemforge.GetItemRoundCount(it, def) or 0
				local space = math.max(limit - n, 0)
				if space > 0 then
					remaining = remaining - math.min(remaining, space)
				end
			end
		end
	end
	if remaining <= 0 then return true end

	local stacksNeeded = math.ceil(remaining / math.max(limit, 1))
	local restore = temporarilyFreeItemSlots(inventory, freeItem)
	local ok = inventoryHasFreeSlots(inventory, def.width or 1, def.height or 1, stacksNeeded)
	restore()
	return ok
end

function ix.itemforge.GetAmmoLooseModel(itemInst, itemTable)
	itemTable = itemTable or itemInst
	local rounds = ix.itemforge.GetItemRoundCount(itemInst, itemTable) or 0
	if rounds <= 1 and isstring(itemTable.singleModel) and itemTable.singleModel ~= "" then
		return itemTable.singleModel
	end
	if isstring(itemTable.stackModel) and itemTable.stackModel ~= "" then
		return itemTable.stackModel
	end
	return itemTable.model
end

-- Take rounds of a given ammo type from inventory loose piles. Returns taken amount.
function ix.itemforge.ConsumeLooseAmmoFromInventory(inventory, ammoType, amount)
	if not SERVER or not inventory then return 0 end
	ammoType = ix.itemforge.NormalizeAmmoType(ammoType)
	amount = math.max(math.floor(tonumber(amount) or 0), 0)
	if not ammoType or amount <= 0 then return 0 end

	local donors = {}
	for _, it in pairs(inventory:GetItems() or {}) do
		local def = it and it.uniqueID and ix.item.list[it.uniqueID]
		if def and ix.itemforge.IsAmmoLooseItem(def) and ix.itemforge.GetAmmoType(def) == ammoType then
			local rounds = ix.itemforge.GetItemRoundCount(it, def) or 0
			if rounds > 0 then
				donors[#donors + 1] = {item = it, def = def, rounds = rounds}
			end
		end
	end

	table.sort(donors, function(a, b)
		return a.rounds < b.rounds
	end)

	local taken = 0
	for _, donor in ipairs(donors) do
		if taken >= amount then break end
		local need = amount - taken
		local take = math.min(donor.rounds, need)
		if take <= 0 then continue end

		local left = donor.rounds - take
		local recv = ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(donor.item)
		if left <= 0 then
			donor.item:Remove()
		else
			donor.item:SetData("rounds", left, recv)
		end
		taken = taken + take
	end

	return taken
end

local function beginTimedPackAction(client, actionText, duration, onComplete)
	if not IsValid(client) then return false end
	duration = math.max(tonumber(duration) or ix.itemforge.AMMO_PACK_UNPACK_TIME, 0)
	if duration <= 0 then
		if onComplete then onComplete(client) end
		return true
	end

	client:SetAction(actionText, duration, function(ply)
		if not IsValid(ply) then return end
		if onComplete then onComplete(ply) end
	end)
	return true
end

function ix.itemforge.BeginUnpackAmmoPack(client, item)
	if not SERVER or not IsValid(client) or not item then return false end
	local def = ix.item.list[item.uniqueID]
	if not def or not ix.itemforge.IsAmmoSealedPack(def) then return false end

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()
	if not inventory then
		client:Notify("You need an inventory to unpack ammo.")
		return false
	end

	local ammoType = ix.itemforge.GetAmmoType(def)
	if not ammoType then
		client:Notify("That package has no ammo type.")
		return false
	end

	-- Prefer uniqueID suffix so we never mis-read inherited ammoPack from the base.
	local function resolvePackTier(itemTable, uniqueID)
		uniqueID = tostring(uniqueID or (itemTable and itemTable.uniqueID) or "")
		if string.Right(uniqueID, 7) == "_carton" then
			return "carton"
		end
		if string.Right(uniqueID, 4) == "_box" then
			return "box"
		end
		return ix.itemforge.GetAmmoPackTier(itemTable)
	end

	local packTier = resolvePackTier(def, item.uniqueID)
	local itemID = item:GetID()
	local packUID = item.uniqueID

	-- ONE STEP ONLY:
	-- carton → boxes
	-- box → loose
	if packTier == "carton" then
		local boxUID = ix.itemforge.GetAmmoPackUniqueID(ammoType, "box")
		local boxDef = boxUID and ix.item.list[boxUID]
		local needBoxes = math.max(math.floor(tonumber(ix.itemforge.AMMO_PACK_CARTON_MULT) or 5), 1)

		if not boxDef then
			client:Notify("No box item exists for this caliber.")
			return false
		end

		if not ix.itemforge.CanInventoryFitItems(inventory, boxUID, needBoxes, item) then
			client:Notify("Not enough inventory space to unpack into boxes.")
			return false
		end

		return beginTimedPackAction(client, "Unpacking carton...", ix.itemforge.AMMO_PACK_UNPACK_TIME, function(ply)
			if not IsValid(ply) then return end
			local live = ix.item.instances[itemID]
			if not live then
				ply:Notify("That package is gone.")
				return
			end

			local liveDef = ix.item.list[live.uniqueID]
			local char = ply:GetCharacter()
			local inv = char and char:GetInventory()
			if not inv or not liveDef then return end
			if resolvePackTier(liveDef, live.uniqueID) ~= "carton" then
				ply:Notify("That package is no longer a carton.")
				return
			end

			local liveAmmo = ix.itemforge.GetAmmoType(liveDef)
			local liveBoxUID = ix.itemforge.GetAmmoPackUniqueID(liveAmmo, "box")
			if not liveBoxUID or not ix.item.list[liveBoxUID] then
				ply:Notify("No box item exists for this caliber.")
				return
			end

			local liveBoxCap = ix.itemforge.GetAmmoBoxCapacity(liveAmmo)
			if not ix.itemforge.CanInventoryFitItems(inv, liveBoxUID, needBoxes, live) then
				ply:Notify("Not enough inventory space to unpack into boxes.")
				return
			end

			local packData = {
				rounds = ix.itemforge.GetAmmoPackCapacity(liveDef),
				_ixforgePreserveCount = true,
			}

			-- Helix Inventory:Add is async (DB Instance). Trust Add's return value only —
			-- do NOT poll GetItems() immediately or we false-fail and "rollback" a good unpack.
			live:Remove()

			local added = 0
			for _ = 1, needBoxes do
				local x = inv:Add(liveBoxUID, 1, {
					rounds = liveBoxCap,
					_ixforgePreserveCount = true,
				})
				if x == false then
					break
				end
				added = added + 1
			end

			if added < needBoxes then
				-- Best-effort restore. Reserved slots from successful Adds may block this.
				inv:Add(packUID, 1, packData)
				ply:Notify("Not enough inventory space to unpack into boxes.")
				return
			end

			ply:Notify("Unpacked into " .. tostring(needBoxes) .. " boxes.")
			ply:EmitSound("items/ammo_pickup.wav", 70)
		end)
	end

	-- Box → loose rounds only.
	if packTier ~= "box" then
		client:Notify("That package cannot be unpacked.")
		return false
	end

	local looseUID = ix.itemforge.GetAmmoPackUniqueID(ammoType, "loose")
	local looseDef = looseUID and ix.item.list[looseUID]
	if not looseDef then
		client:Notify("No loose ammo item exists for this caliber.")
		return false
	end

	local rounds = ix.itemforge.GetAmmoPackCapacity(def)
	if rounds <= 0 then
		rounds = ix.itemforge.GetItemRoundCount(item, def) or 0
	end
	if rounds <= 0 then
		client:Notify("That package is empty.")
		return false
	end

	if not ix.itemforge.CanInventoryFitAmmoStacks(inventory, looseUID, rounds, item) then
		client:Notify("Not enough inventory space to unpack.")
		return false
	end

	return beginTimedPackAction(client, "Unpacking box...", ix.itemforge.AMMO_PACK_UNPACK_TIME, function(ply)
		if not IsValid(ply) then return end
		local live = ix.item.instances[itemID]
		if not live then
			ply:Notify("That package is gone.")
			return
		end

		local liveDef = ix.item.list[live.uniqueID]
		local char = ply:GetCharacter()
		local inv = char and char:GetInventory()
		if not inv or not liveDef then return end
		if resolvePackTier(liveDef, live.uniqueID) ~= "box" then
			ply:Notify("That package is no longer a box.")
			return
		end

		local liveAmmo = ix.itemforge.GetAmmoType(liveDef)
		local liveLooseUID = ix.itemforge.GetAmmoPackUniqueID(liveAmmo, "loose")
		if not liveLooseUID then return end

		local liveRounds = ix.itemforge.GetAmmoPackCapacity(liveDef)
		if liveRounds <= 0 then
			liveRounds = ix.itemforge.GetItemRoundCount(live, liveDef) or 0
		end
		if liveRounds <= 0 then
			ply:Notify("That package is empty.")
			return
		end

		if not ix.itemforge.CanInventoryFitAmmoStacks(inv, liveLooseUID, liveRounds, live) then
			ply:Notify("Not enough inventory space to unpack.")
			return
		end

		local packData = {
			rounds = liveRounds,
			_ixforgePreserveCount = true,
		}

		-- Snapshot existing loose stacks so we can roll back a partial fill.
		local beforeRounds = {}
		local beforeIDs = {}
		for _, it in pairs(inv:GetItems() or {}) do
			if it and it.id then
				beforeIDs[it.id] = true
				if it.uniqueID == liveLooseUID then
					beforeRounds[it.id] = ix.itemforge.GetItemRoundCount(it, looseDef) or 0
				end
			end
		end

		live:Remove()

		local added = ix.itemforge.AddStackableToInventory(inv, liveLooseUID, liveRounds, {
			_ixforgePreserveCount = true,
		})

		-- AddStackable counts successful Inventory:Add returns (slot reservations), which is
		-- correct even though Helix Instance is async. Only roll back if Adds failed.
		if added < liveRounds then
			timer.Simple(0.25, function()
				if not IsValid(ply) then return end
				local char2 = ply:GetCharacter()
				local inv2 = char2 and char2:GetInventory()
				if not inv2 then return end

				for _, it in pairs(inv2:GetItems() or {}) do
					if it and it.uniqueID == liveLooseUID then
						if not beforeIDs[it.id] then
							it:Remove()
						elseif beforeRounds[it.id] ~= nil then
							local recv = ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(it)
							it:SetData("rounds", beforeRounds[it.id], recv)
						end
					end
				end
				inv2:Add(packUID, 1, packData)
			end)
			ply:Notify("Not enough inventory space to unpack.")
			return
		end

		ply:Notify("Unpacked " .. tostring(liveRounds) .. " rounds.")
		ply:EmitSound("items/ammo_pickup.wav", 70)
	end)
end

function ix.itemforge.BeginPackLooseAmmo(client, ammoType, targetPack)
	if not SERVER or not IsValid(client) then return false end
	ammoType = ix.itemforge.NormalizeAmmoType(ammoType)
	targetPack = normalizePack(targetPack)
	-- Loose rounds only pack into boxes. Cartons are packed from boxes.
	if targetPack ~= "box" then return false end

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()
	if not inventory or not ammoType then return false end

	local need = ix.itemforge.GetAmmoBoxCapacity(ammoType)

	local packUID = ix.itemforge.GetAmmoPackUniqueID(ammoType, targetPack)
	local packDef = packUID and ix.item.list[packUID]
	if not packDef then
		client:Notify("That packaging type does not exist.")
		return false
	end

	local available = 0
	for _, it in pairs(inventory:GetItems() or {}) do
		local def = it and ix.item.list[it.uniqueID]
		if def and ix.itemforge.IsAmmoLooseItem(def) and ix.itemforge.GetAmmoType(def) == ammoType then
			available = available + (ix.itemforge.GetItemRoundCount(it, def) or 0)
		end
	end
	if available < need then
		client:Notify("Need " .. tostring(need) .. " loose rounds to pack a box.")
		return false
	end

	if not inventoryHasFreeSlots(inventory, packDef.width or 1, packDef.height or 1, 1) then
		client:Notify("Not enough inventory space for the box.")
		return false
	end

	return beginTimedPackAction(client, "Packing box...", ix.itemforge.AMMO_PACK_UNPACK_TIME, function(ply)
		if not IsValid(ply) then return end
		local char = ply:GetCharacter()
		local inv = char and char:GetInventory()
		if not inv then return end

		local have = 0
		for _, it in pairs(inv:GetItems() or {}) do
			local def = it and ix.item.list[it.uniqueID]
			if def and ix.itemforge.IsAmmoLooseItem(def) and ix.itemforge.GetAmmoType(def) == ammoType then
				have = have + (ix.itemforge.GetItemRoundCount(it, def) or 0)
			end
		end
		if have < need then
			ply:Notify("Not enough loose rounds anymore.")
			return
		end

		local taken = ix.itemforge.ConsumeLooseAmmoFromInventory(inv, ammoType, need)
		if taken < need then
			ply:Notify("Packing failed.")
			return
		end

		local x = inv:Add(packUID, 1, {
			rounds = need,
			_ixforgePreserveCount = true,
		})
		if x == false then
			ix.itemforge.AddStackableToInventory(inv, ix.itemforge.GetAmmoPackUniqueID(ammoType, "loose"), taken, {
				_ixforgePreserveCount = true,
			})
			ply:Notify("No room for the packed ammo.")
			return
		end

		ply:Notify("Packed " .. tostring(need) .. " rounds into a box.")
		ply:EmitSound("items/ammo_pickup.wav", 70)
	end)
end

function ix.itemforge.BeginPackBoxesIntoCarton(client, ammoType)
	if not SERVER or not IsValid(client) then return false end
	ammoType = ix.itemforge.NormalizeAmmoType(ammoType)

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()
	if not inventory or not ammoType then return false end

	local needBoxes = ix.itemforge.AMMO_PACK_CARTON_MULT
	local boxUID = ix.itemforge.GetAmmoPackUniqueID(ammoType, "box")
	local cartonUID = ix.itemforge.GetAmmoPackUniqueID(ammoType, "carton")
	local cartonDef = cartonUID and ix.item.list[cartonUID]
	if not boxUID or not cartonDef then
		client:Notify("That packaging type does not exist.")
		return false
	end

	local boxes = {}
	for _, it in pairs(inventory:GetItems() or {}) do
		if it and it.uniqueID == boxUID then
			local def = ix.item.list[it.uniqueID]
			if def and ix.itemforge.IsAmmoSealedPack(def) then
				boxes[#boxes + 1] = it
			end
		end
	end
	if #boxes < needBoxes then
		client:Notify("Need " .. tostring(needBoxes) .. " boxes to pack a carton.")
		return false
	end

	if not inventoryHasFreeSlots(inventory, cartonDef.width or 1, cartonDef.height or 1, 1) then
		client:Notify("Not enough inventory space for the carton.")
		return false
	end

	local cartonCap = ix.itemforge.GetAmmoCartonCapacity(ammoType)

	return beginTimedPackAction(client, "Packing carton...", ix.itemforge.AMMO_PACK_UNPACK_TIME, function(ply)
		if not IsValid(ply) then return end
		local char = ply:GetCharacter()
		local inv = char and char:GetInventory()
		if not inv then return end

		local liveBoxes = {}
		for _, it in pairs(inv:GetItems() or {}) do
			if it and it.uniqueID == boxUID then
				liveBoxes[#liveBoxes + 1] = it
			end
		end
		if #liveBoxes < needBoxes then
			ply:Notify("Not enough boxes anymore.")
			return
		end

		for i = 1, needBoxes do
			liveBoxes[i]:Remove()
		end

		local x = inv:Add(cartonUID, 1, {
			rounds = cartonCap,
			_ixforgePreserveCount = true,
		})
		if x == false then
			-- Refund boxes if carton could not be created.
			for _ = 1, needBoxes do
				inv:Add(boxUID, 1, {
					rounds = ix.itemforge.GetAmmoBoxCapacity(ammoType),
					_ixforgePreserveCount = true,
				})
			end
			ply:Notify("No room for the carton.")
			return
		end

		ply:Notify("Packed " .. tostring(needBoxes) .. " boxes into a carton.")
		ply:EmitSound("items/ammo_pickup.wav", 70)
	end)
end
