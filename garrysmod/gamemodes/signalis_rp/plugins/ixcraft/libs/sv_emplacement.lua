ix.emplacement = ix.emplacement or {}

local PLUGIN = PLUGIN

util.AddNetworkString("ixEmpOpenMenu")
util.AddNetworkString("ixEmpMenuSelect")

local BRASS_SEARCH_RADIUS = 160
local PERSIST_TIMER = "ixEmplacementPersist"

function ix.emplacement.QueueSave()
	timer.Create(PERSIST_TIMER, 0.75, 1, function()
		if (PLUGIN and PLUGIN.SaveData) then
			PLUGIN:SaveData()
		end
	end)
end

--- Freeze / unfreeze the gred hull (and turret phys if any). Placement freezes the hull, not the gun ent.
function ix.emplacement.SetHullFrozen(ent, frozen)
	if (!IsValid(ent)) then
		return
	end

	frozen = frozen != false

	local function apply(target)
		if (!IsValid(target)) then
			return
		end

		local phys = target:GetPhysicsObject()

		if (!IsValid(phys)) then
			return
		end

		phys:EnableMotion(!frozen)

		if (frozen) then
			phys:Sleep()
		else
			phys:Wake()
		end
	end

	apply(ent)

	if (ent.GetHull) then
		apply(ent:GetHull())
	end

	if (ent.GetYaw) then
		apply(ent:GetYaw())
	end
end

local function getStackCount(item)
	if (!item) then
		return 0
	end

	local def = ix.item.list[item.uniqueID]
	local key = (ix.itemforge and ix.itemforge.GetItemCountDataKey and ix.itemforge.GetItemCountDataKey(def))
		or "stack"

	return math.floor(tonumber(item:GetData(key, 1)) or 1)
end

local function getStackLimit(uniqueID)
	local def = ix.item.list[uniqueID]

	if (ix.itemforge and ix.itemforge.GetStackLimit) then
		return ix.itemforge.GetStackLimit(def)
	end

	return tonumber(def and def.stacklimit) or 1
end

local function setStackCount(item, count)
	if (!item or !item.SetData) then
		return
	end

	local def = ix.item.list[item.uniqueID]
	local key = (ix.itemforge and ix.itemforge.GetItemCountDataKey and ix.itemforge.GetItemCountDataKey(def))
		or "stack"
	local recv = ix.itemforge and ix.itemforge.GetInventoryReceiversForItem and ix.itemforge.GetInventoryReceiversForItem(item)

	item:SetData(key, math.max(0, math.floor(count)), recv)
end

--- Deposit one spent casing: inventory stack first, then nearest ground stack, else spawn stack=1.
function ix.emplacement.DepositBrass(client, casingUniqueID, origin)
	if (!IsValid(client) or !isstring(casingUniqueID) or !ix.item.list[casingUniqueID]) then
		return false
	end

	origin = origin or client:GetPos()

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()

	if (inventory and ix.itemforge and ix.itemforge.AddStackableToInventory) then
		local added = ix.itemforge.AddStackableToInventory(inventory, casingUniqueID, 1, {
			stack = 1,
			_ixforgePreserveCount = true,
		})

		if ((tonumber(added) or 0) >= 1) then
			return true
		end
	elseif (inventory) then
		local x = inventory:Add(casingUniqueID, 1, {stack = 1, _ixforgePreserveCount = true})

		if (x != false) then
			return true
		end
	end

	local limit = getStackLimit(casingUniqueID)
	local bestEnt, bestItem, bestDist

	for _, ent in ipairs(ents.FindInSphere(origin, BRASS_SEARCH_RADIUS)) do
		if (!IsValid(ent) or ent:GetClass() != "ix_item") then
			continue
		end

		local item = ix.item.instances[ent.ixItemID]

		if (!item or item.uniqueID != casingUniqueID) then
			continue
		end

		local count = getStackCount(item)

		if (count >= limit) then
			continue
		end

		local dist = ent:GetPos():DistToSqr(origin)

		if (!bestDist or dist < bestDist) then
			bestDist = dist
			bestEnt = ent
			bestItem = item
		end
	end

	if (bestItem) then
		setStackCount(bestItem, getStackCount(bestItem) + 1)

		if (IsValid(bestEnt) and bestEnt.SetNetVar) then
			bestEnt:SetNetVar("data", bestItem.data or {})
		end

		return true
	end

	local spawnPos = origin + Vector(0, 0, 8)

	ix.item.Spawn(casingUniqueID, spawnPos, nil, Angle(0, math.random(0, 360), 0), {
		stack = 1,
		_ixforgePreserveCount = true,
	})

	return true
end

function ix.emplacement.CollectSaveData()
	local rows = {}

	for _, def in pairs(ix.emplacement.defs) do
		for _, ent in ipairs(ents.FindByClass(def.entClass)) do
			if (!IsValid(ent) or ent.ixEmpNoPersist) then
				continue
			end

			local phys = ent:GetPhysicsObject()
			local hull = ent.GetHull and ent:GetHull()
			local hullPhys = IsValid(hull) and hull:GetPhysicsObject() or nil
			local frozen = (IsValid(hullPhys) and !hullPhys:IsMotionEnabled())
				or (IsValid(phys) and !phys:IsMotionEnabled())

			rows[#rows + 1] = {
				class = def.entClass,
				pos = ent:GetPos(),
				ang = ent:GetAngles(),
				recipeID = ent.ixRecipeID or "",
				ammo = ent.GetAmmo and ent:GetAmmo() or 0,
				ammoType = ent.GetAmmoType and ent:GetAmmoType() or 1,
				magIn = ent.GetIxMagIn and ent:GetIxMagIn() or ent.MagIn == true,
				beltRounds = istable(ent.ixBeltRounds) and ent.ixBeltRounds or {},
				spentCasing = ent.ixSpentCasing == true,
				spentAmmoType = ent.ixSpentAmmoType,
				deconstructReturns = istable(ent.ixDeconstructReturns) and ent.ixDeconstructReturns or {},
				isFrozen = frozen,
				skin = ent:GetSkin(),
			}
		end
	end

	return rows
end

function ix.emplacement.LoadSaveData(rows)
	for _, def in pairs(ix.emplacement.defs) do
		for _, ent in ipairs(ents.FindByClass(def.entClass)) do
			if (IsValid(ent)) then
				ent.ixEmpNoPersist = true
				ent:Remove()
			end
		end
	end

	if (!istable(rows)) then
		return
	end

	for _, info in ipairs(rows) do
		local class = ix.emplacement.ResolveClass(info.class)

		if (!isstring(class) or !ix.emplacement.GetDefByEntClass(class)) then
			continue
		end

		local ent = ents.Create(class)

		if (!IsValid(ent)) then
			continue
		end

		ent.ixLoadingFromSave = true
		ent:SetPos(info.pos or vector_origin)
		ent:SetAngles(info.ang or angle_zero)
		ent:Spawn()
		ent:Activate()

		ent.ixRecipeID = tostring(info.recipeID or "")
		ent.ixDeconstructReturns = istable(info.deconstructReturns) and info.deconstructReturns or {}
		ent.ixBeltRounds = istable(info.beltRounds) and info.beltRounds or {}

		if (ent.SetIxMagIn) then
			ent:SetIxMagIn(info.magIn == true)
		else
			ent.MagIn = info.magIn == true
		end

		if ((tonumber(info.ammo) or 0) <= 0 and #(ent.ixBeltRounds) <= 0) then
			if (ent.SetIxMagIn) then
				ent:SetIxMagIn(false)
			else
				ent.MagIn = false
			end
		end

		if (info.skin != nil) then
			ent:SetSkin(tonumber(info.skin) or 0)
		end

		timer.Simple(0, function()
			if (!IsValid(ent)) then
				return
			end

			local ammo = tonumber(info.ammo) or 0

			if (ent.SetAmmo) then
				ent:SetAmmo(ammo)
			end

			if (ent.SetAmmoType) then
				ent:SetAmmoType(tonumber(info.ammoType) or 1)
			end

			ent.MagIn = info.magIn == true and ammo > 0

			if (ent.SetIxMagIn) then
				ent:SetIxMagIn(ent.MagIn)
			end

			-- Restore spent casing seated in breech (needs R to eject before reload).
			if (info.spentCasing and ammo <= 0 and ent.EmplacementType == "Cannon") then
				if (ent.SetIxSpentCasing) then
					ent:SetIxSpentCasing(true, tonumber(info.spentAmmoType) or tonumber(info.ammoType) or 1)
				else
					ent.ixSpentCasing = true
					ent.ixSpentAmmoType = tonumber(info.spentAmmoType) or tonumber(info.ammoType) or 1
				end

				if (ent.PlayAnim) then
					ent:PlayAnim(true)
				elseif (ent.SetIsReloading) then
					ent:SetIsReloading(true)
				end
			elseif (ent.SetIxSpentCasing) then
				ent:SetIxSpentCasing(false)
			else
				ent.ixSpentCasing = false
				ent.ixSpentAmmoType = nil
			end

			local magIn = ent.GetIxMagIn and ent:GetIxMagIn() or ent.MagIn == true
			local empty = ammo <= 0 and !magIn and !(info.spentCasing == true)

			if (empty and ent.EnsureReadyToLoad) then
				-- Fresh-empty after reboot: open feed/breech (otherwise needs a dummy R).
				ent:EnsureReadyToLoad()
			elseif (!empty and ent.SetIsReloading and !info.spentCasing) then
				ent:SetIsReloading(false)
			end

			local phys = ent:GetPhysicsObject()

			if (IsValid(phys) and info.isFrozen) then
				phys:EnableMotion(false)
			end

			if (info.isFrozen and ix.emplacement.SetHullFrozen) then
				ix.emplacement.SetHullFrozen(ent, true)
			end

			ent.ixLoadingFromSave = false
		end)
	end
end

function ix.emplacement.GiveReturns(client, returns)
	if (!IsValid(client) or !istable(returns)) then
		return
	end

	local character = client:GetCharacter()
	local inventory = character and character:GetInventory()

	if (!inventory) then
		return
	end

	for uniqueID, amount in pairs(returns) do
		amount = tonumber(amount) or 0

		if (amount <= 0 or !ix.item.list[uniqueID]) then
			continue
		end

		local def = ix.item.list[uniqueID]

		if (ix.itemforge and ix.itemforge.AddStackableToInventory and ix.itemforge.ItemDefIsStackable(def)) then
			local added = ix.itemforge.AddStackableToInventory(inventory, uniqueID, amount, nil)
			local left = math.max(0, amount - (tonumber(added) or 0))

			for _ = 1, left do
				ix.item.Spawn(uniqueID, client)
			end
		else
			for _ = 1, amount do
				if (inventory:Add(uniqueID) == false) then
					ix.item.Spawn(uniqueID, client)
				end
			end
		end
	end
end

function ix.emplacement.ReturnLoadedMagazine(client, ent)
	if (!IsValid(ent) or ent.EmplacementType != "MG") then
		return
	end

	if (!ent.MagIn or !istable(ent.ixBeltRounds) or #ent.ixBeltRounds <= 0) then
		return
	end

	local def = ix.emplacement.GetDefByEntClass(ent:GetClass())
	local magID = def and def.magItem

	if (!magID or !ix.item.list[magID]) then
		return
	end

	local character = IsValid(client) and client:GetCharacter()
	local inventory = character and character:GetInventory()
	local pos = ent:LocalToWorld(Vector(0, 20, 10))
	local data = {
		roundsList = table.Copy(ent.ixBeltRounds),
		roundCount = #ent.ixBeltRounds,
		_ixforgePreserveCount = true,
	}

	if (inventory and inventory:Add(magID, 1, data) == false) then
		ix.item.Spawn(magID, pos, nil, ent:GetAngles(), data)
	elseif (!inventory) then
		ix.item.Spawn(magID, pos, nil, ent:GetAngles(), data)
	end

	ent.ixBeltRounds = {}

	if (ent.SetIxMagIn) then
		ent:SetIxMagIn(false)
	else
		ent.MagIn = false
	end
end

-- GetRecipe / GetAimedEmplacement / GetInteractDistSqr live in sh_emplacement.lua.

function ix.emplacement.ClearDeconstructProgress(ent)
	if (!IsValid(ent)) then
		return
	end

	ent:SetDeconstructing(false)
	ent:SetDeconstructPoints(0)
	ent:SetDeconstructProgress(0)
end

function ix.emplacement.BeginDeconstruct(client, ent)
	if (!IsValid(client) or !ix.emplacement.IsEmplacement(ent)) then
		return
	end

	local range = (ix.buildable and ix.buildable.DECONSTRUCT_RANGE) or 256

	if (ix.emplacement.GetInteractDistSqr(client, ent) > range * range) then
		client:Notify("You are too far away.")
		return
	end

	if (ent:GetDeconstructing()) then
		client:Notify("Already marked for deconstruction. Hands LMB dismantles, RMB rebuilds.")
		return
	end

	if (IsValid(ent:GetShooter())) then
		client:Notify("Someone is manning this emplacement.")
		return
	end

	if (ent.IxIsLoaded and ent:IxIsLoaded()) then
		client:Notify("Unload the emplacement before deconstructing it.")
		return
	end

	local recipe = ix.emplacement.GetRecipe(ent)
	local tools = {"multi_purpose_toolkit"}

	if (recipe and ix.buildable and ix.buildable.GetDeconstructTools) then
		tools = ix.buildable.GetDeconstructTools(recipe)
	end

	local character = client:GetCharacter()

	if (ix.buildmode and ix.buildmode.WaivesEmplacementTools and ix.buildmode.WaivesEmplacementTools(character, recipe)) then
		tools = {}
	end

	if (ix.buildable and !ix.buildable.PlayerHasTools(client, tools)) then
		local label = (recipe and ix.buildable.DescribeDeconstructTools and ix.buildable.DescribeDeconstructTools(recipe))
			or "Multi-Purpose Toolkit"
		client:Notify("You need a " .. label .. " to deconstruct this.")
		return
	end

	if (ix.buildable and ix.buildable.GetDeconstructSkillRequirements and ix.buildable.PlayerMeetsSkillRequirements) then
		local skills = ix.buildable.GetDeconstructSkillRequirements(recipe)
		local ok, reason = ix.buildable.PlayerMeetsSkillRequirements(client, skills)

		if (!ok) then
			client:Notify(reason or "You lack the skills to deconstruct this.")
			return
		end
	end

	local required = (ix.buildable and ix.buildable.GetRequiredDeconstructPoints(recipe)) or 100

	ent:SetDeconstructRequired(required)
	ent:SetDeconstructPoints(0)
	ent:SetDeconstructProgress(0)
	ent:SetDeconstructing(true)

	client:Notify("Marked for deconstruction. Hands LMB dismantles, RMB rebuilds. Others with tools can help.")
end

function ix.emplacement.CancelDeconstructMode(client, ent)
	if (!IsValid(ent) or !ix.emplacement.IsEmplacement(ent)) then
		return
	end

	if (!ent:GetDeconstructing()) then
		return
	end

	local points = tonumber(ent:GetDeconstructPoints()) or 0

	if (points > 0) then
		if (IsValid(client)) then
			client:Notify("Use hands RMB to rebuild progress to zero, then cancel — or finish dismantling.")
		end

		return
	end

	ix.emplacement.ClearDeconstructProgress(ent)

	if (IsValid(client)) then
		client:Notify("Deconstruction cancelled.")
	end
end

function ix.emplacement.CanContributeDeconstruct(client, ent)
	if (!IsValid(client) or !ix.emplacement.IsEmplacement(ent)) then
		return false
	end

	if (!ent:GetDeconstructing()) then
		return false
	end

	local range = (ix.buildable and ix.buildable.DECONSTRUCT_RANGE) or 256

	if (ix.emplacement.GetInteractDistSqr(client, ent) > range * range) then
		return false
	end

	local recipe = ix.emplacement.GetRecipe(ent)
	local character = client:GetCharacter()

	if (!character) then
		return false
	end

	local hitPoints = 0

	if (ix.buildmode and ix.buildmode.GetConstructionHitPoints) then
		hitPoints = ix.buildmode.GetConstructionHitPoints(character)
	end

	if (hitPoints <= 0) then
		return false, "You need Construction skill to deconstruct."
	end

	local tools = {"multi_purpose_toolkit"}

	if (recipe and ix.buildable and ix.buildable.GetDeconstructTools) then
		tools = ix.buildable.GetDeconstructTools(recipe)
	end

	if (ix.buildmode and ix.buildmode.WaivesEmplacementTools and ix.buildmode.WaivesEmplacementTools(character, recipe)) then
		tools = {}
	end

	if (ix.buildable and !ix.buildable.PlayerHasTools(client, tools)) then
		local label = (recipe and ix.buildable.DescribeDeconstructTools and ix.buildable.DescribeDeconstructTools(recipe))
			or "Multi-Purpose Toolkit"
		return false, "You need a " .. label .. " to deconstruct this."
	end

	if (ix.buildable and ix.buildable.GetDeconstructSkillRequirements and ix.buildable.PlayerMeetsSkillRequirements) then
		local skills = ix.buildable.GetDeconstructSkillRequirements(recipe)
		local ok, reason = ix.buildable.PlayerMeetsSkillRequirements(client, skills)

		if (!ok) then
			return false, reason or "You lack the skills to deconstruct this."
		end
	end

	return true, recipe, hitPoints
end

function ix.emplacement.CompleteDeconstruct(client, ent, recipe)
	if (!IsValid(ent) or !ix.emplacement.IsEmplacement(ent)) then
		return
	end

	recipe = recipe or ix.emplacement.GetRecipe(ent)

	if (IsValid(ent:GetShooter())) then
		ent:LeaveTurret(ent:GetShooter())
	end

	ix.emplacement.ReturnLoadedMagazine(client, ent)

	local returns = istable(ent.ixDeconstructReturns) and ent.ixDeconstructReturns or {}

	if ((!returns or !next(returns)) and recipe and ix.buildable and ix.buildable.GetDeconstructReturns) then
		returns = ix.buildable.GetDeconstructReturns(recipe)
	end

	ix.emplacement.ClearDeconstructProgress(ent)
	ent:SetDeconstructProgress(1)
	ent.ixEmpNoPersist = true
	ent:Remove()

	if (IsValid(client)) then
		ix.emplacement.GiveReturns(client, returns)
		client:Notify("Deconstruction complete.")
	end

	ix.emplacement.QueueSave()
end

function ix.emplacement.ContributeDeconstruct(client, ent)
	if (!IsValid(ent) or !ent:GetDeconstructing()) then
		return false
	end

	local can, recipeOrReason, hitPoints = ix.emplacement.CanContributeDeconstruct(client, ent)

	if (!can) then
		if (IsValid(client) and isstring(recipeOrReason) and recipeOrReason != "") then
			client:Notify(recipeOrReason)
		end

		return true
	end

	local recipe = recipeOrReason
	local required = tonumber(ent:GetDeconstructRequired()) or 0

	if (required <= 0) then
		required = (ix.buildable and ix.buildable.GetRequiredDeconstructPoints(recipe)) or 100
		ent:SetDeconstructRequired(required)
	end

	local points = (tonumber(ent:GetDeconstructPoints()) or 0) + hitPoints

	ent:SetDeconstructPoints(points)
	ent:SetDeconstructProgress(math.Clamp(points / required, 0, 1))

	ent:EmitSound("physics/metal/metal_box_impact_bullet" .. math.random(1, 3) .. ".wav", 60, math.random(95, 105))

	if (points >= required) then
		ent:SetDeconstructProgress(1)
		ix.emplacement.CompleteDeconstruct(client, ent, recipe)
	end

	return true
end

function ix.emplacement.RegressDeconstruct(client, ent)
	if (!IsValid(ent) or !ent:GetDeconstructing()) then
		return false
	end

	local can, recipeOrReason, hitPoints = ix.emplacement.CanContributeDeconstruct(client, ent)

	if (!can) then
		if (IsValid(client) and isstring(recipeOrReason) and recipeOrReason != "") then
			client:Notify(recipeOrReason)
		end

		return true
	end

	local required = tonumber(ent:GetDeconstructRequired()) or 1
	local points = math.max(0, (tonumber(ent:GetDeconstructPoints()) or 0) - hitPoints)

	ent:SetDeconstructPoints(points)
	ent:SetDeconstructProgress(math.Clamp(points / math.max(required, 1), 0, 1))

	return true
end

--- @deprecated Instant pack — kept as alias to complete-style returns for any old callers.
function ix.emplacement.PackUp(client, ent)
	return ix.emplacement.BeginDeconstruct(client, ent)
end

function ix.emplacement.OpenMenuFor(client, ent)
	if (!IsValid(client) or !ix.emplacement.IsEmplacement(ent)) then
		return
	end

	net.Start("ixEmpOpenMenu")
		net.WriteEntity(ent)
	net.Send(client)
end

--- Menu option handler. Do NOT route through Entity:OnOptionSelected —
--- persistent_corpses replaces that meta and only looks at scripted_ents.GetStored(class).t,
--- which misses base-init methods on child SENTs that only have shared.lua (silent no-op).
function ix.emplacement.HandleMenuOption(client, ent, option)
	if (!IsValid(client) or !ix.emplacement.IsEmplacement(ent) or !isstring(option) or option == "") then
		return false
	end

	if (option == "Deconstruct") then
		if (ent.IxIsLoaded and ent:IxIsLoaded()) then
			client:Notify("Unload the emplacement before deconstructing it.")
			return true
		end

		ix.emplacement.BeginDeconstruct(client, ent)
		return true
	elseif (option == "Cancel Deconstruction") then
		ix.emplacement.CancelDeconstructMode(client, ent)
		return true
	elseif (option == "Deconstruct (Hands LMB / RMB)") then
		client:Notify("Hands LMB dismantles, RMB rebuilds progress. Higher Construction skill works faster.")
		return true
	end

	return false
end

local function callSentOnOptionSelected(ent, client, option, data)
	-- Walk ENT.Base so child SENTs (shared-only folders) still find base init methods.
	local className = ent:GetClass()

	while (isstring(className) and className != "") do
		local stored = scripted_ents.GetStored(className)
		local classTable = stored and stored.t or nil

		if (istable(classTable) and isfunction(classTable.OnOptionSelected)) then
			classTable.OnOptionSelected(ent, client, option, data)
			return true
		end

		className = istable(classTable) and classTable.Base or nil
	end

	return false
end

-- Helix's stock ixEntityMenuSelect hard-rejects past 96u (gun sits on a tall mount).
-- Replaces that receiver so emplacements use hull-aware range; other ents keep framework range.
net.Receive("ixEntityMenuSelect", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local entity = net.ReadEntity()
	local option = net.ReadString()
	local data = net.ReadType()

	if (!IsValid(entity) or !isstring(option) or option == "") then
		return
	end

	local emp = ix.emplacement.Resolve(entity)
	local range = (ix.buildable and ix.buildable.DECONSTRUCT_RANGE)
		or (ix.frameworkEdits and ix.frameworkEdits.ENTITY_MENU_INTERACT_RANGE)
		or 256

	if (IsValid(emp)) then
		if (ix.emplacement.GetInteractDistSqr(client, emp) > range * range) then
			client:Notify("You are too far away.")
			return
		end

		hook.Run("PlayerInteractEntity", client, emp, option, data)
		ix.emplacement.HandleMenuOption(client, emp, option)
		return
	end

	if (hook.Run("CanPlayerInteractEntity", client, entity, option, data) == false) then
		return
	end

	if (entity:GetPos():DistToSqr(client:GetPos()) > range * range) then
		return
	end

	hook.Run("PlayerInteractEntity", client, entity, option, data)

	local callbackName = "OnSelect" .. option:gsub("%s", "")

	if (entity[callbackName] and entity[callbackName] != entity.OnOptionSelected) then
		-- Prefer explicit OnSelectX on the instance/class over the broken Entity meta.
		local stored = scripted_ents.GetStored(entity:GetClass())
		local classTable = stored and stored.t or nil

		if (istable(classTable) and isfunction(classTable[callbackName])) then
			classTable[callbackName](entity, client, data)
			return
		end
	end

	if (!callSentOnOptionSelected(entity, client, option, data)) then
		-- Last resort: instance method (may hit persistent_corpses meta).
		if (isfunction(entity.OnOptionSelected)) then
			entity:OnOptionSelected(client, option, data)
		end
	end
end)

-- Legacy custom select net (kept for any stale clients still sending it).
net.Receive("ixEmpMenuSelect", function(_, client)
	if (!IsValid(client)) then
		return
	end

	local ent = net.ReadEntity()
	local option = net.ReadString()

	ent = ix.emplacement.Resolve(ent) or ent

	if (!IsValid(ent) or !ix.emplacement.IsEmplacement(ent) or !isstring(option) or option == "") then
		return
	end

	local range = (ix.buildable and ix.buildable.DECONSTRUCT_RANGE) or 256

	if (ix.emplacement.GetInteractDistSqr(client, ent) > range * range) then
		client:Notify("You are too far away.")
		return
	end

	ix.emplacement.HandleMenuOption(client, ent, option)
end)

local function handsHoldingObject(client)
	local weapon = client:GetActiveWeapon()

	if (!IsValid(weapon) or weapon:GetClass() != "ix_hands") then
		return true
	end

	return weapon.IsHoldingObject and weapon:IsHoldingObject()
end

hook.Add("PlayerTick", "ixEmplacementDeconstructWork", function(client)
	if (!IsValid(client) or !client:Alive()) then
		return
	end

	local attack = client:KeyDown(IN_ATTACK)
	local attack2 = client:KeyDown(IN_ATTACK2)

	if (!attack and !attack2) then
		return
	end

	if (handsHoldingObject(client)) then
		return
	end

	-- Prefer build sites / buildables when those systems want the hit.
	if (ix.buildmode and ix.buildmode.GetAimedBuildSite) then
		local site = ix.buildmode.GetAimedBuildSite(client)

		if (IsValid(site) and site.IsReadyToFinish and site:IsReadyToFinish()) then
			return
		end
	end

	if (ix.buildable and ix.buildable.GetAimedBuildable) then
		local buildable = ix.buildable.GetAimedBuildable(client)

		if (IsValid(buildable) and buildable.GetDeconstructing and buildable:GetDeconstructing()) then
			return
		end
	end

	local ent = ix.emplacement.GetAimedEmplacement(client)

	if (!IsValid(ent) or !ent:GetDeconstructing()) then
		return
	end

	local recipe = ix.emplacement.GetRecipe(ent)
	local cooldown = (ix.buildmode and ix.buildmode.GetDeconstructHitCooldown)
		and ix.buildmode.GetDeconstructHitCooldown(client, recipe)
		or 0.5

	if ((client.ixEmpDeconstructNext or 0) > CurTime()) then
		return
	end

	client.ixEmpDeconstructNext = CurTime() + cooldown

	if (attack) then
		ix.emplacement.ContributeDeconstruct(client, ent)
	else
		ix.emplacement.RegressDeconstruct(client, ent)
	end
end)

hook.Add("CanPlayerThrowPunch", "ixEmplacementDeconstructBlockPunch", function(client)
	local ent = ix.emplacement.GetAimedEmplacement(client)

	if (IsValid(ent) and ent:GetDeconstructing()) then
		return false
	end
end)

hook.Add("KeyRelease", "ixEmpTapMan", function(client, key)
	if (key != IN_USE) then
		return
	end

	timer.Remove("ixEmpHoldMenu" .. client:SteamID())

	local ent = client.ixEmpHoldTarget

	client.ixEmpHoldTarget = nil
	client.ixEmpHoldStart = nil

	if (client.ixEmpHoldOpenedMenu) then
		client.ixEmpHoldOpenedMenu = nil
		return
	end

	if (!IsValid(ent) or !ix.emplacement.IsEmplacement(ent)) then
		return
	end

	if (ent:GetDeconstructing()) then
		return
	end

	if (IsValid(ent:GetShooter())) then
		return
	end

	if (ent:GetPos():DistToSqr(client:GetPos()) > (120 * 120)) then
		return
	end

	if (ent.CanUse and !ent:CanUse(client)) then
		return
	end

	ent:GrabTurret(client)
end)

hook.Add("ixBuildCompleted", "ixEmplacementSetup", function(client, ent, recipe)
	if (!IsValid(ent) or !ix.emplacement.IsEmplacement(ent)) then
		return
	end

	ent.ixRecipeID = recipe and recipe.uniqueID or ""

	if (istable(recipe) and istable(recipe.build) and istable(recipe.build.deconstructReturns)) then
		ent.ixDeconstructReturns = table.Copy(recipe.build.deconstructReturns)
	else
		local def = ix.emplacement.GetDefByEntClass(ent:GetClass())

		if (def) then
			ent.ixDeconstructReturns = {
				[def.mountItem] = 1,
				[def.gunItem] = 1,
			}
		end
	end

	-- Empty + open for load (EnsureUnloaded → EnsureReadyToLoad).
	if (ent.EnsureUnloaded) then
		ent:EnsureUnloaded()
	else
		if (ent.SetIxMagIn) then
			ent:SetIxMagIn(false)
		else
			ent.MagIn = false
		end
		ent.ixBeltRounds = {}

		if (ent.SetAmmo) then
			ent:SetAmmo(0)
		end
	end

	-- Re-apply after gred timers settle; sounds exist by then for cannon PlayAnim.
	timer.Simple(0, function()
		if (IsValid(ent) and ent.EnsureUnloaded) then
			ent:EnsureUnloaded()
		end
	end)

	timer.Simple(0.1, function()
		if (IsValid(ent) and ent.EnsureReadyToLoad) then
			ent:EnsureReadyToLoad()
		end
	end)

	local phys = ent:GetPhysicsObject()

	if (IsValid(phys)) then
		phys:EnableMotion(false)
	end

	-- Freeze the hull prop (gred keeps physics on the hull, not the turret parent).
	if (ix.emplacement.SetHullFrozen) then
		timer.Simple(0, function()
			if (IsValid(ent)) then
				ix.emplacement.SetHullFrozen(ent, true)
			end
		end)

		timer.Simple(0.15, function()
			if (IsValid(ent)) then
				ix.emplacement.SetHullFrozen(ent, true)
			end
		end)
	end

	ix.emplacement.QueueSave()
end)

hook.Add("OnPhysgunFreeze", "ixEmplacementPersistFreeze", function(_, _, ent)
	if (ix.emplacement.IsEmplacement(ent)) then
		ix.emplacement.SetHullFrozen(ent, true)
		ix.emplacement.QueueSave()
	end
end)

hook.Add("PhysgunDrop", "ixEmplacementPersistDrop", function(_, ent)
	if (ix.emplacement.IsEmplacement(ent)) then
		ix.emplacement.QueueSave()
	end
end)
