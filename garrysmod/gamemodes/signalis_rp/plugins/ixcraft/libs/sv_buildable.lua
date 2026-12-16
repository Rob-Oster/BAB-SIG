if (SERVER) then
	local PLUGIN = PLUGIN

	ix.buildable = ix.buildable or {}

	local function queueSave()
		timer.Create("ixBuildablePersist", 0.75, 1, function()
			if (PLUGIN and PLUGIN.SaveData) then
				PLUGIN:SaveData()
			end
		end)
	end

	function ix.buildable.QueueSave()
		queueSave()
	end

	local function deconstructProgressTimerName(ent)
		return "ixBuildableDeconProgress_" .. (IsValid(ent) and ent:EntIndex() or "0")
	end

	function ix.buildable.ClearDeconstructProgress(ent)
		timer.Remove(deconstructProgressTimerName(ent))

		if (IsValid(ent)) then
			ent:SetDeconstructProgress(0)
			ent:SetDeconstructPoints(0)
			ent:SetDeconstructing(false)
		end
	end

	function ix.buildable.SerializeVisualState(entity)
		if (!IsValid(entity)) then
			return {}
		end

		local bodygroups = {}

		for _, group in ipairs(entity:GetBodyGroups() or {}) do
			bodygroups[tostring(group.id)] = entity:GetBodygroup(group.id)
		end

		local submaterials = {}
		local materials = entity:GetMaterials() or {}

		for i = 0, (#materials - 1) do
			local subMaterial = entity:GetSubMaterial(i)

			if (isstring(subMaterial) and subMaterial != "") then
				submaterials[tostring(i)] = subMaterial
			end
		end

		local clr = entity:GetColor() or color_white
		local phys = entity:GetPhysicsObject()

		return {
			model = entity:GetModel(),
			skin = entity:GetSkin() or 0,
			color = {
				r = clr.r or 255,
				g = clr.g or 255,
				b = clr.b or 255,
				a = clr.a or 255
			},
			material = entity:GetMaterial() or "",
			bodygroups = bodygroups,
			submaterials = submaterials,
			isFrozen = IsValid(phys) and !phys:IsMoveable() or false,
			collisionGroup = entity:GetCollisionGroup() or COLLISION_GROUP_NONE,
			solid = entity:GetSolid() or SOLID_VPHYSICS,
			moveType = entity:GetMoveType() or MOVETYPE_VPHYSICS,
			renderMode = entity:GetRenderMode() or RENDERMODE_NORMAL
		}
	end

	function ix.buildable.ApplyVisualState(entity, data)
		if (!IsValid(entity) or !istable(data)) then
			return
		end

		if (isstring(data.model) and data.model != "") then
			entity:SetModel(data.model)
		end

		if (data.solid != nil) then
			entity:SetSolid(tonumber(data.solid) or SOLID_VPHYSICS)
		end

		entity:PhysicsInit(SOLID_VPHYSICS)

		if (data.moveType != nil) then
			entity:SetMoveType(tonumber(data.moveType) or MOVETYPE_VPHYSICS)
		end

		if (data.collisionGroup != nil) then
			entity:SetCollisionGroup(tonumber(data.collisionGroup) or COLLISION_GROUP_NONE)
		end

		entity:SetSkin(tonumber(data.skin) or 0)
		entity:SetMaterial(isstring(data.material) and data.material or "")
		entity:SetRenderMode(tonumber(data.renderMode) or RENDERMODE_TRANSCOLOR)

		local clr = data.color or {}

		entity:SetColor(Color(
			tonumber(clr.r) or 255,
			tonumber(clr.g) or 255,
			tonumber(clr.b) or 255,
			tonumber(clr.a) or 255
		))

		local groups = istable(data.bodygroups) and data.bodygroups or {}

		for i = 0, (entity:GetNumBodyGroups() - 1) do
			local value = groups[tostring(i)] or groups[i]
			entity:SetBodygroup(i, tonumber(value) or 0)
		end

		local materials = entity:GetMaterials() or {}

		for i = 0, (#materials - 1) do
			entity:SetSubMaterial(i, "")
		end

		local submaterials = istable(data.submaterials) and data.submaterials or {}

		for index, material in pairs(submaterials) do
			local subIndex = tonumber(index)

			if (subIndex != nil and isstring(material) and material != "") then
				entity:SetSubMaterial(subIndex, material)
			end
		end

		local phys = entity:GetPhysicsObject()

		if (IsValid(phys)) then
			phys:EnableMotion(data.isFrozen != true)

			if (data.isFrozen == true) then
				phys:Sleep()
			else
				phys:Wake()
			end
		end
	end

	function ix.buildable.CollectSaveData()
		local rows = {}

		for _, ent in ipairs(ents.FindByClass(ix.buildable.CLASS)) do
			if (!IsValid(ent) or ent.ixBuildableNoPersist) then
				continue
			end

			local visual = ix.buildable.SerializeVisualState(ent)
			local returns = ent.ixDeconstructReturns

			if (!istable(returns)) then
				returns = {}
			end

			local reqs = ent.ixDeconstructRequirements

			if (!istable(reqs)) then
				reqs = {}
			end

			rows[#rows + 1] = {
				pos = ent:GetPos(),
				ang = ent:GetAngles(),
				recipeID = ent:GetRecipeID(),
				displayName = ent:GetDisplayName(),
				builderSteamID = ent:GetBuilderSteamID(),
				buildTime = ent:GetBuildTime(),
				deconstructReturns = returns,
				deconstructRequirements = reqs,
				model = visual.model,
				skin = visual.skin,
				color = visual.color,
				material = visual.material,
				bodygroups = visual.bodygroups,
				submaterials = visual.submaterials,
				isFrozen = visual.isFrozen,
				collisionGroup = visual.collisionGroup,
				solid = visual.solid,
				moveType = visual.moveType,
				renderMode = visual.renderMode
			}
		end

		return rows
	end

	function ix.buildable.LoadSaveData(rows)
		for _, ent in ipairs(ents.FindByClass(ix.buildable.CLASS)) do
			if (IsValid(ent)) then
				ent.ixBuildableNoPersist = true
				ent:Remove()
			end
		end

		if (!istable(rows)) then
			return
		end

		for _, info in ipairs(rows) do
			local ent = ents.Create(ix.buildable.CLASS)

			if (!IsValid(ent)) then
				continue
			end

			ent.ixLoadingFromSave = true
			ent:SetPos(info.pos or vector_origin)
			ent:SetAngles(info.ang or angle_zero)

			if (isstring(info.model) and info.model != "") then
				ent:SetModel(info.model)
			end

			ent:Spawn()
			ent:Activate()

			ent:SetRecipeID(tostring(info.recipeID or ""))
			ent:SetDisplayName(tostring(info.displayName or "Buildable"))
			ent:SetBuilderSteamID(tostring(info.builderSteamID or ""))
			ent:SetBuildTime(tonumber(info.buildTime) or 0)
			ent:SetDeconstructing(false)
			ent:SetDeconstructProgress(0)
			ent:SetDeconstructPoints(0)
			ent.ixDeconstructReturns = istable(info.deconstructReturns) and info.deconstructReturns or {}
			ent.ixDeconstructRequirements = istable(info.deconstructRequirements) and info.deconstructRequirements or {}

			local recipe = ix.buildable.GetRecipe(ent:GetRecipeID())
			ent:SetDeconstructRequired(ix.buildable.GetRequiredDeconstructPoints(recipe))

			ix.buildable.ApplyVisualState(ent, info)
			ent.ixLoadingFromSave = false
		end
	end

	local function giveReturns(client, returns)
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

			if (ix.itemforge and ix.itemforge.AddStackableToInventory and ix.itemforge.ItemDefIsStackable(ix.item.list[uniqueID])) then
				local added = ix.itemforge.AddStackableToInventory(inventory, uniqueID, amount, nil)
				local left = math.max(0, amount - (tonumber(added) or 0))

				for i = 1, left do
					ix.item.Spawn(uniqueID, client)
				end
			else
				for i = 1, amount do
					if (!inventory:Add(uniqueID)) then
						ix.item.Spawn(uniqueID, client)
					end
				end
			end
		end
	end

	local function formatReturnsLog(returns)
		local parts = {}

		for uniqueID, amount in pairs(returns or {}) do
			local itemTable = ix.item.Get(uniqueID)
			local name = itemTable and itemTable.name or uniqueID
			parts[#parts + 1] = string.format("%dx %s", tonumber(amount) or 0, name)
		end

		if (#parts == 0) then
			return "nothing"
		end

		return table.concat(parts, ", ")
	end

	local function recipeLogName(recipe)
		if (!istable(recipe)) then
			return "?"
		end

		return tostring(recipe.name or recipe.uniqueID or "?")
	end

	local function pickRecipeSound(recipeTable, field)
		local value = recipeTable and recipeTable[field]

		if (isstring(value) and value != "") then
			return value
		end

		if (istable(value) and #value > 0) then
			return value[math.random(#value)]
		end
	end

	local function playDeconstructHitSound(ent)
		if (!IsValid(ent)) then
			return
		end

		-- Distinct from construction wood ticks — scrap / metal tear-down.
		local soundPath = "physics/metal/metal_box_impact_hard" .. math.random(1, 3) .. ".wav"
		ent:EmitSound(soundPath, 60, 90, 0.5, CHAN_AUTO)
	end

	local function playDeconstructRebuildSound(ent, recipe)
		if (!IsValid(ent)) then
			return
		end

		-- Rebuild toward solid: closer to construction sound, different pitch.
		local soundPath = pickRecipeSound(recipe, "craftingSoundLoop")
			or pickRecipeSound(recipe, "craftingSoundStart")
			or ("physics/wood/wood_crate_impact_hard" .. math.random(2, 3) .. ".wav")

		ent:EmitSound(soundPath, 60, 110, 0.5, CHAN_AUTO)
	end

	local function notifyDeconstructThrottled(client, key, message, interval)
		if (!IsValid(client) or !message or message == "") then
			return
		end

		client.ixBuildDeconstructNotifyAt = client.ixBuildDeconstructNotifyAt or {}
		interval = tonumber(interval) or 2.5

		if ((client.ixBuildDeconstructNotifyAt[key] or 0) > CurTime()) then
			return
		end

		client.ixBuildDeconstructNotifyAt[key] = CurTime() + interval
		client:Notify(message)
	end

	function ix.buildable.CompleteDeconstruct(client, ent, recipe)
		if (!IsValid(ent) or ent:GetClass() != ix.buildable.CLASS) then
			return
		end

		recipe = recipe or ix.buildable.GetRecipe(ent:GetRecipeID())

		-- Ore deposits must finish via mining loot, not empty deconstruct returns.
		local isOre = (ix.ore and ix.ore.IsOreEntity and ix.ore.IsOreEntity(ent))
			or (ix.ore and ix.ore.IsOreRecipeID and ix.ore.IsOreRecipeID(ent:GetRecipeID()))

		if (isOre and ix.ore.FinishMining) then
			ix.ore.FinishMining(client, ent, recipe)
			return
		end

		local tools = ix.buildable.GetDeconstructTools(recipe)
		local reqs = istable(ent.ixDeconstructRequirements) and ent.ixDeconstructRequirements
			or ix.buildable.GetDeconstructRequirements(recipe)

		if (IsValid(client)) then
			if (!ix.buildable.PlayerHasTools(client, tools)) then
				client:Notify("You no longer have the required tool.")
				return
			end

			if (!ix.buildable.PlayerHasRequirements(client, reqs)) then
				client:Notify("You lack the materials needed to deconstruct this.")
				return
			end

			local inventory = client:GetCharacter() and client:GetCharacter():GetInventory()

			if (inventory and next(reqs) and PLUGIN.craft and PLUGIN.craft.RemoveItemUnitsFromInventory) then
				for uniqueID, need in pairs(reqs) do
					need = tonumber(need) or 0

					if (need > 0) then
						PLUGIN.craft.RemoveItemUnitsFromInventory(inventory, uniqueID, need, client)
					end
				end
			end
		end

		local returns = istable(ent.ixDeconstructReturns) and ent.ixDeconstructReturns
			or ix.buildable.GetDeconstructReturns(recipe)

		local name = ent:GetDisplayName() or "structure"
		local pos = ent:GetPos()

		ix.buildable.ClearDeconstructProgress(ent)
		ent:SetDeconstructProgress(1)
		ent.ixBuildableNoPersist = true
		ent:Remove()

		if (IsValid(client)) then
			giveReturns(client, returns)
			client:Notify("Deconstruction complete.")

			if (ix.log and ix.log.Add) then
				ix.log.Add(client, "buildmode", string.format(
					"deconstructed '%s' at %.0f %.0f %.0f — returned %s",
					name, pos.x, pos.y, pos.z, formatReturnsLog(returns)
				))
			end
		end

		queueSave()
	end

	--- Shared gate used by hands deconstruction.
	--- Success: true, recipe, hitPoints
	--- Failure: false, reasonMessage|nil
	function ix.buildable.CanContributeDeconstruct(client, ent)
		if (!IsValid(client) or !IsValid(ent) or ent:GetClass() != ix.buildable.CLASS) then
			return false
		end

		if (!ent:GetDeconstructing()) then
			return false
		end

		local range = ix.buildable.DECONSTRUCT_RANGE or 256

		if (ent:GetPos():DistToSqr(client:GetPos()) > range * range) then
			return false
		end

		local recipe = ix.buildable.GetRecipe(ent:GetRecipeID())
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

		local tools = ix.buildable.GetDeconstructTools(recipe)

		if (!ix.buildable.PlayerHasTools(client, tools)) then
			local label = ix.buildable.DescribeDeconstructTools(recipe) or "required tool"
			return false, "You need a " .. label .. " to deconstruct this."
		end

		local reqs = istable(ent.ixDeconstructRequirements) and ent.ixDeconstructRequirements
			or ix.buildable.GetDeconstructRequirements(recipe)

		if (!ix.buildable.PlayerHasRequirements(client, reqs)) then
			return false, "You lack the materials needed to deconstruct this."
		end

		return true, recipe, hitPoints
	end

	--- Add deconstruction points from a hands hit. Multiple players can contribute.
	--- @return boolean handled (true = this was a deconstruction attempt)
	function ix.buildable.ContributeDeconstruct(client, ent)
		if (!IsValid(ent) or !ent:GetDeconstructing()) then
			return false
		end

		local can, recipeOrReason, hitPoints = ix.buildable.CanContributeDeconstruct(client, ent)

		if (!can) then
			if (IsValid(client) and isstring(recipeOrReason) and recipeOrReason != "") then
				notifyDeconstructThrottled(client, recipeOrReason, recipeOrReason, 2.5)
			end

			return true
		end

		local recipe = recipeOrReason
		local required = tonumber(ent:GetDeconstructRequired()) or 0

		if (required <= 0) then
			required = ix.buildable.GetRequiredDeconstructPoints(recipe)
			ent:SetDeconstructRequired(required)
		end

		local points = tonumber(ent:GetDeconstructPoints()) or 0
		local wasZero = points <= 0

		points = points + hitPoints
		ent:SetDeconstructPoints(points)
		ent:SetDeconstructProgress(math.Clamp(points / required, 0, 1))

		playDeconstructHitSound(ent)

		if (wasZero and ix.log and ix.log.Add) then
			ix.log.Add(client, "buildmode", string.format(
				"began deconstructing '%s' (+%d, need %.0f)",
				recipeLogName(recipe), hitPoints, required
			))
		end

		if (points >= required) then
			ent:SetDeconstructProgress(1)
			ix.buildable.CompleteDeconstruct(client, ent, recipe)
		end

		return true
	end

	--- Rebuild toward solid (hands RMB while deconstructing). Removes deconstruct points.
	function ix.buildable.RegressDeconstruct(client, ent)
		if (!IsValid(ent) or !ent:GetDeconstructing()) then
			return false
		end

		local can, recipeOrReason, hitPoints = ix.buildable.CanContributeDeconstruct(client, ent)

		if (!can) then
			if (IsValid(client) and isstring(recipeOrReason) and recipeOrReason != "") then
				notifyDeconstructThrottled(client, recipeOrReason, recipeOrReason, 2.5)
			end

			return true
		end

		local recipe = recipeOrReason
		local required = tonumber(ent:GetDeconstructRequired()) or 0

		if (required <= 0) then
			required = ix.buildable.GetRequiredDeconstructPoints(recipe)
			ent:SetDeconstructRequired(required)
		end

		local points = tonumber(ent:GetDeconstructPoints()) or 0

		if (points <= 0) then
			notifyDeconstructThrottled(client, "no_decon_progress", "No deconstruction progress to rebuild.", 2.5)
			return true
		end

		points = math.max(0, points - hitPoints)
		ent:SetDeconstructPoints(points)
		ent:SetDeconstructProgress(math.Clamp(points / required, 0, 1))

		playDeconstructRebuildSound(ent, recipe)

		return true
	end

	--- E-menu entry: mark structure as in deconstruct mode (hands work after this).
	function ix.buildable.BeginDeconstruct(client, ent)
		if (!IsValid(client) or !IsValid(ent) or ent:GetClass() != ix.buildable.CLASS) then
			return
		end

		local range = ix.buildable.DECONSTRUCT_RANGE or 256

		if (ent:GetPos():DistToSqr(client:GetPos()) > range * range) then
			return
		end

		if (ent:GetDeconstructing()) then
			client:Notify("Already marked for deconstruction. Hands LMB dismantles, RMB rebuilds.")
			return
		end

		local recipe = ix.buildable.GetRecipe(ent:GetRecipeID())
		local tools = ix.buildable.GetDeconstructTools(recipe)

		if (!ix.buildable.PlayerHasTools(client, tools)) then
			local label = ix.buildable.DescribeDeconstructTools(recipe) or "required tool"
			client:Notify("You need a " .. label .. " to deconstruct this.")
			return
		end

		local required = ix.buildable.GetRequiredDeconstructPoints(recipe)
		ent:SetDeconstructRequired(required)
		ent:SetDeconstructPoints(0)
		ent:SetDeconstructProgress(0)
		ent:SetDeconstructing(true)

		client:Notify("Marked for deconstruction. Hands LMB dismantles, RMB rebuilds. Others with tools can help.")

		if (ix.log and ix.log.Add) then
			ix.log.Add(client, "buildmode", string.format(
				"marked '%s' for deconstruction (need %.0f)",
				recipeLogName(recipe), required
			))
		end
	end

	function ix.buildable.CancelDeconstructMode(client, ent)
		if (!IsValid(ent) or ent:GetClass() != ix.buildable.CLASS) then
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

		ix.buildable.ClearDeconstructProgress(ent)

		if (IsValid(client)) then
			client:Notify("Deconstruction cancelled.")
		end
	end

	function ix.buildable.AbortDeconstruct(client, ent, _, reason)
		if (IsValid(client)) then
			client:SetAction(false)

			if (reason and reason != "") then
				client:Notify(reason)
			end
		end

		if (IsValid(ent)) then
			ix.buildable.ClearDeconstructProgress(ent)
		end
	end

	local function handsHoldingObject(client)
		local weapon = client:GetActiveWeapon()

		if (!IsValid(weapon) or weapon:GetClass() != "ix_hands") then
			return true
		end

		return weapon.IsHoldingObject and weapon:IsHoldingObject()
	end

	--- Listen for hands LMB/RMB while aiming at a buildable in deconstruct mode.
	hook.Add("PlayerTick", "ixBuildableDeconstructWork", function(client)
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

		local cooldown = (ix.buildmode and ix.buildmode.GetDeconstructHitCooldown)
			and ix.buildmode.GetDeconstructHitCooldown(client)
			or ((ix.buildmode and ix.buildmode.CONSTRUCTION_HIT_COOLDOWN) or 0.5)

		if ((client.ixBuildConstructNext or 0) > CurTime()) then
			return
		end

		-- Prefer construction when aiming at a ready blueprint.
		if (ix.buildmode and ix.buildmode.GetAimedBuildSite) then
			local site = ix.buildmode.GetAimedBuildSite(client)

			if (IsValid(site) and site.IsReadyToFinish and site:IsReadyToFinish()) then
				return
			end
		end

		local ent = ix.buildable.GetAimedBuildable(client)

		if (!IsValid(ent) or !ent:GetDeconstructing()) then
			return
		end

		client.ixBuildConstructNext = CurTime() + cooldown

		if (attack) then
			ix.buildable.ContributeDeconstruct(client, ent)
		else
			ix.buildable.RegressDeconstruct(client, ent)
		end
	end)

	hook.Add("OnPhysgunFreeze", "ixBuildablePersistFreeze", function(_, _, ent, _)
		if (IsValid(ent) and ent:GetClass() == ix.buildable.CLASS) then
			queueSave()
		end
	end)

	hook.Add("PhysgunDrop", "ixBuildablePersistDrop", function(_, ent)
		if (IsValid(ent) and ent:GetClass() == ix.buildable.CLASS) then
			queueSave()
		end
	end)

	hook.Add("ixBuildCompleted", "ixBuildableSetup", function(client, ent, recipe)
		if (!IsValid(ent) or ent:GetClass() != ix.buildable.CLASS) then
			return
		end

		if (ent.SetupFromBuildRecipe) then
			local freeze = ent.ixWantFreeze

			if (freeze == nil) then
				local phys = ent:GetPhysicsObject()
				freeze = IsValid(phys) and !phys:IsMoveable() or true
			end

			ent:SetupFromBuildRecipe(recipe, client, freeze == true)
		end
	end)
end
