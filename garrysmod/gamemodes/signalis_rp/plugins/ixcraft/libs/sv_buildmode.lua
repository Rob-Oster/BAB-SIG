if (SERVER) then
	local PLUGIN = PLUGIN

	ix.buildmode = ix.buildmode or {}
	ix.buildmode.sessions = ix.buildmode.sessions or {} -- [steamid64] = recipeID

	util.AddNetworkString("ixBuildModeStart")
	util.AddNetworkString("ixBuildModeEnter")
	util.AddNetworkString("ixBuildModeCancel")
	util.AddNetworkString("ixBuildModePlace")
	util.AddNetworkString("ixBuildModeForceExit")
	util.AddNetworkString("ixBuildSiteAction")

	if (!PLUGIN._buildLogReady and ix.log and ix.log.AddType) then
		ix.log.AddType("buildmode", function(client, msg)
			local who = "SYS"

			if (IsValid(client)) then
				local char = client:GetCharacter()
				who = (char and char:GetName() or client:Name())
			end

			return string.format("[Build] %s | %s", who, tostring(msg or ""))
		end, FLAG_BUILD)

		PLUGIN._buildLogReady = true
	end

	local function buildLog(client, msg)
		if (!ix.log or !ix.log.Add or !msg or msg == "") then
			return
		end

		ix.log.Add(client, "buildmode", msg)
	end

	local function recipeLogName(recipe)
		if (!istable(recipe)) then
			return "?"
		end

		return tostring(recipe.name or recipe.uniqueID or "?")
	end

	local function itemLogName(uniqueID)
		local itemTable = ix.item and ix.item.Get and ix.item.Get(uniqueID)

		if (itemTable and itemTable.name) then
			return tostring(itemTable.name)
		end

		return tostring(uniqueID or "?")
	end

	local function buildProgressTimerName(site)
		return "ixBuildProgress_" .. (IsValid(site) and site:EntIndex() or "0")
	end

	local function clearBuildProgressTimer(site)
		timer.Remove(buildProgressTimerName(site))
	end

	local function startBuildProgress(site, duration)
		if (!IsValid(site)) then
			return
		end

		clearBuildProgressTimer(site)
		site:SetBuildProgress(0)

		duration = math.max(tonumber(duration) or 0, 0)

		if (duration <= 0) then
			site:SetBuildProgress(1)
			return
		end

		local startTime = CurTime()
		local timerName = buildProgressTimerName(site)

		timer.Create(timerName, 0.05, 0, function()
			if (!IsValid(site)) then
				timer.Remove(timerName)
				return
			end

			local progress = math.Clamp((CurTime() - startTime) / duration, 0, 1)
			site:SetBuildProgress(progress)

			if (progress >= 1) then
				timer.Remove(timerName)
			end
		end)
	end

	local function stopBuildProgress(site)
		if (!IsValid(site)) then
			return
		end

		clearBuildProgressTimer(site)
		site:SetBuildProgress(0)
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

	local function playFinishSounds(client, recipe, craftTime)
		if (!IsValid(client) or !istable(recipe) or !PLUGIN.craft.PlayCraftingSoundRadius) then
			return nil
		end

		local startPick = pickRecipeSound(recipe, "craftingSoundStart")

		if (startPick) then
			PLUGIN.craft.PlayCraftingSoundRadius(client, startPick)
		end

		local loopPick = pickRecipeSound(recipe, "craftingSoundLoop")

		if (loopPick and craftTime > 0) then
			local loopName = "ixBuildFinishLoop_" .. client:SteamID64() .. "_" .. CurTime()
			local interval = math.Clamp(tonumber(recipe.craftingSoundLoopInterval) or 0.75, 0.12, 6)

			timer.Create(loopName, interval, 0, function()
				if (!IsValid(client)) then
					timer.Remove(loopName)
					return
				end

				PLUGIN.craft.PlayCraftingSoundRadius(client, loopPick)
			end)

			timer.Simple(craftTime + 0.1, function()
				timer.Remove(loopName)
			end)

			return loopName
		end
	end

	local function abortFinish(client, site, pollTimerName, loopTimerName, reason)
		if (pollTimerName) then
			timer.Remove(pollTimerName)
		end

		if (loopTimerName) then
			timer.Remove(loopTimerName)
		end

		-- Must pass false: bare SetAction() only clears the client bar and leaves ixAct* running.
		if (IsValid(client)) then
			client:SetAction(false)

			if (reason and reason != "") then
				client:Notify(reason)
			end
		end

		if (IsValid(site)) then
			site:SetFinishing(false)
			stopBuildProgress(site)
		end
	end

	hook.Add("ShouldCollide", "ixBuildSiteNoCollide", function(entA, entB)
		if (!IsValid(entA) or !IsValid(entB)) then
			return
		end

		local aSite = entA:GetClass() == "ix_build_site"
		local bSite = entB:GetClass() == "ix_build_site"

		if (!aSite and !bSite) then
			return
		end

		if (entA:IsWorld() or entB:IsWorld()) then
			return
		end

		return false
	end)

	hook.Add("EntityFireBullets", "ixBuildSiteBulletPass", function(_, bulletData)
		if (!istable(bulletData)) then
			return
		end

		local sites = ents.FindByClass("ix_build_site")

		if (#sites == 0) then
			return
		end

		local filter = bulletData.Filter

		if (IsValid(filter)) then
			filter = {filter}
		elseif (!istable(filter)) then
			filter = {}
		else
			-- copy so we do not mutate shared tables
			filter = table.Copy(filter)
		end

		for _, site in ipairs(sites) do
			if (IsValid(site)) then
				filter[#filter + 1] = site
			end
		end

		bulletData.Filter = filter

		return true
	end)

	function ix.buildmode.ClearSession(client)
		if (IsValid(client)) then
			ix.buildmode.sessions[client:SteamID64()] = nil
		end
	end

	--- Called from ixcraft when a build recipe is clicked.
	function ix.buildmode.StartBuildMode(client, recipeTable)
		if (!IsValid(client) or !istable(recipeTable) or !recipeTable.isBuild) then
			return false
		end

		if (recipeTable:OnCanSee(client) == false) then
			client:Notify("You cannot start this build.")
			return false
		end

		if (client:GetCharacter() == nil) then
			return false
		end

		-- Soft material check: warn but still allow placement (PZ-style haul later).
		local canCraft, failString, c, d, e, f = recipeTable:OnCanCraft(client)

		if (!canCraft and failString) then
			-- Still enter build mode; player can place then gather. Soft hint only.
			local msg = failString

			if (isstring(msg) and msg:sub(1, 1) == "@") then
				msg = L(msg:sub(2), client, c, d, e, f)
			end

			if (isstring(msg) and msg != "") then
				client:Notify("Note: " .. msg)
			end
		end

		ix.buildmode.sessions[client:SteamID64()] = recipeTable.uniqueID

		if (!client:HasWeapon("ix_hands")) then
			client:Give("ix_hands")
		end

		client:SelectWeapon("ix_hands")

		net.Start("ixBuildModeStart")
			net.WriteString(recipeTable.uniqueID)
		net.Send(client)

		buildLog(client, string.format("entered build mode for '%s' (%s)", recipeLogName(recipeTable), tostring(recipeTable.uniqueID)))

		return true
	end

	net.Receive("ixBuildModeEnter", function(_, client)
		local recipeID = net.ReadString()
		local recipe = ix.buildmode.GetRecipe(recipeID)

		if (!IsValid(client) or !recipe) then
			return
		end

		ix.buildmode.sessions[client:SteamID64()] = recipeID

		if (!client:HasWeapon("ix_hands")) then
			client:Give("ix_hands")
		end

		client:SelectWeapon("ix_hands")
	end)

	net.Receive("ixBuildModeCancel", function(_, client)
		ix.buildmode.ClearSession(client)
	end)

	net.Receive("ixBuildModePlace", function(_, client)
		if (!IsValid(client)) then
			return
		end

		local recipeID = net.ReadString()
		local pos = net.ReadVector()
		local ang = net.ReadAngle()
		local freeze = net.ReadBool()
		local bodygroup = net.ReadUInt(2)

		local sessionID = ix.buildmode.sessions[client:SteamID64()]

		if (sessionID != recipeID) then
			client:Notify("You are not in build mode for that recipe.")
			return
		end

		local recipe = ix.buildmode.GetRecipe(recipeID)

		if (!recipe) then
			client:Notify("Invalid build recipe.")
			ix.buildmode.ClearSession(client)
			return
		end

		if (!client:Alive() or client:GetCharacter() == nil) then
			ix.buildmode.ClearSession(client)
			return
		end

		if (client:GetPos():DistToSqr(pos) > (ix.buildmode.PLACE_DISTANCE + 64) ^ 2) then
			client:Notify("That build location is too far away.")
			return
		end

		-- Admin ore nodes: no blueprint site, spawn finished mineable immediately.
		if (ix.ore and ix.ore.IsOreRecipe and ix.ore.IsOreRecipe(recipe) and ix.ore.PlaceInstant) then
			ix.buildmode.ClearSession(client)

			net.Start("ixBuildModeForceExit")
			net.Send(client)

			ix.ore.PlaceInstant(client, recipe, pos, ang, freeze, bodygroup)
			return
		end

		local site = ents.Create("ix_build_site")

		if (!IsValid(site)) then
			client:Notify("Failed to create build site.")
			return
		end

		site:SetPos(pos)
		site:SetAngles(ang)
		site:SetRecipeID(recipeID)
		site:SetBuilderSteamID(client:SteamID64())
		site:SetWantFreeze(freeze)
		site:Spawn()
		site:Activate()
		site:SetupFromRecipe(recipe)

		ix.buildmode.ClearSession(client)

		net.Start("ixBuildModeForceExit")
		net.Send(client)

		buildLog(client, string.format(
			"placed '%s' blueprint at %.0f %.0f %.0f (freeze=%s)",
			recipeLogName(recipe),
			pos.x, pos.y, pos.z,
			freeze and "yes" or "no"
		))

		client:Notify("Build site placed. Press E on it to add materials or cancel.")
	end)

	--- Deposit as many requirement units as the player can toward the site.
	function ix.buildmode.AddMaterials(client, site)
		if (!IsValid(client) or !IsValid(site)) then
			return
		end

		local recipe = ix.buildmode.GetRecipe(site:GetRecipeID())
		local craft = ix.buildmode.GetCraft()

		if (!recipe or !craft) then
			return
		end

		local actionRange = ix.buildmode.ENTITY_ACTION_RANGE or 256

		if (site:GetPos():DistToSqr(client:GetPos()) > actionRange * actionRange) then
			return
		end

		if (site:IsReadyToFinish()) then
			client:Notify("All materials are already in place.")
			return
		end

		-- Admin Construction Rig: fill every requirement without consuming inventory.
		if (ix.buildmode.PlayerHasAdminBuildTool(client)) then
			local deposited = {}
			local requirements = recipe.requirements or {}

			for uniqueID, need in pairs(requirements) do
				need = tonumber(need) or 0

				if (need > 0) then
					deposited[uniqueID] = need
				end
			end

			site:SetDepositedTable(deposited)

			buildLog(client, string.format(
				"admin-filled materials on '%s' blueprint (no consume)",
				recipeLogName(recipe)
			))

			client:Notify("Admin rig: all materials filled. Equip hands and left-click to finish.")
			return
		end

		local character = client:GetCharacter()
		local inventory = character and character:GetInventory()

		if (!inventory) then
			return
		end

		local deposited = site:GetDepositedTable()
		local requirements = recipe.requirements or {}
		local any = false
		local addedParts = {}

		for uniqueID, need in pairs(requirements) do
			need = tonumber(need) or 0
			local have = tonumber(deposited[uniqueID]) or 0
			local remaining = need - have

			if (remaining <= 0) then
				continue
			end

			local available = craft.GetItemRequirementCount(inventory, uniqueID)

			if (available <= 0) then
				continue
			end

			local take = math.min(remaining, available)

			if (take <= 0) then
				continue
			end

			if (craft.RemoveItemUnitsFromInventory(inventory, uniqueID, take, client)) then
				deposited[uniqueID] = have + take
				any = true
				addedParts[#addedParts + 1] = string.format("%dx %s (%s)", take, itemLogName(uniqueID), tostring(uniqueID))
			end
		end

		if (!any) then
			client:Notify("You have no matching materials to add.")
			return
		end

		site:SetDepositedTable(deposited)

		buildLog(client, string.format(
			"added materials to '%s' blueprint: %s",
			recipeLogName(recipe),
			table.concat(addedParts, ", ")
		))

		if (site:IsReadyToFinish()) then
			client:Notify("All materials added. Equip hands and left-click the blueprint to construct.")
		else
			client:Notify("Materials added to the build site.")
		end
	end

	function ix.buildmode.CancelSite(client, site)
		if (!IsValid(client) or !IsValid(site)) then
			return
		end

		local actionRange = ix.buildmode.ENTITY_ACTION_RANGE or 256

		if (site:GetPos():DistToSqr(client:GetPos()) > actionRange * actionRange) then
			return
		end

		if (site:HasAnyMaterials()) then
			client:Notify("You cannot cancel a build that already has materials.")
			return
		end

		site:Remove()
		client:Notify("Build cancelled.")
	end

	function ix.buildmode.OnSiteRemoved(site)
		if (IsValid(site)) then
			stopBuildProgress(site)
		end
	end

	local function playConstructHitSound(site, recipe)
		if (!IsValid(site)) then
			return
		end

		local soundPath = pickRecipeSound(recipe, "craftingSoundLoop")
			or pickRecipeSound(recipe, "craftingSoundStart")
			or ("physics/wood/wood_crate_impact_hard" .. math.random(2, 3) .. ".wav")

		-- World-centered so nearby helpers can hear each other work.
		site:EmitSound(soundPath, 60, 100, 0.5, CHAN_AUTO)
	end

	local function playConstructRegressSound(site)
		if (!IsValid(site)) then
			return
		end

		-- Distinct from build ticks: tearing unfinished work back apart.
		local soundPath = "physics/wood/wood_plank_break" .. math.random(1, 4) .. ".wav"
		site:EmitSound(soundPath, 60, 95, 0.5, CHAN_AUTO)
	end

	local function notifyConstructThrottled(client, key, message, interval)
		if (!IsValid(client) or !message or message == "") then
			return
		end

		client.ixBuildConstructNotifyAt = client.ixBuildConstructNotifyAt or {}
		interval = tonumber(interval) or 2.5

		if ((client.ixBuildConstructNotifyAt[key] or 0) > CurTime()) then
			return
		end

		client.ixBuildConstructNotifyAt[key] = CurTime() + interval
		client:Notify(message)
	end

	--- Shared gate used by hands construction.
	--- Success: true, recipe, hitPoints
	--- Failure: false, reasonMessage|nil
	function ix.buildmode.CanContributeConstruction(client, site)
		if (!IsValid(client) or !IsValid(site)) then
			return false
		end

		local range = ix.buildmode.ENTITY_ACTION_RANGE or 256

		if (site:GetPos():DistToSqr(client:GetPos()) > range * range) then
			return false
		end

		local recipe = ix.buildmode.GetRecipe(site:GetRecipeID())
		local craft = ix.buildmode.GetCraft()

		if (!recipe or !craft) then
			return false
		end

		local adminTool = ix.buildmode.PlayerHasAdminBuildTool(client)

		if (!site:IsReadyToFinish() and !adminTool) then
			return false, "This build still needs materials."
		end

		local character = client:GetCharacter()

		if (!character) then
			return false
		end

		-- Admin rig: one-hit finish (fill materials first in ContributeConstruction).
		if (adminTool) then
			local required = tonumber(site:GetConstructionRequired()) or 0

			if (required <= 0) then
				required = ix.buildmode.GetRequiredConstructionPoints(recipe)
			end

			local points = tonumber(site:GetConstructionPoints()) or 0
			local remaining = math.max(1, required - points)

			return true, recipe, remaining
		end

		local hitPoints = ix.buildmode.GetConstructionHitPoints(character)

		if (hitPoints <= 0) then
			return false, "You need Construction skill to build."
		end

		local stationType = recipe.craftingStationType

		if (isstring(stationType) and stationType != "" and craft.IsNearStationType) then
			local rangeSqr = 150 * 150
			local nearPlayer = craft.IsNearStationType(client, stationType, rangeSqr)
			local nearSite = craft.IsNearStationTypePos and craft.IsNearStationTypePos(site:GetPos(), stationType, rangeSqr)

			if (!nearPlayer and !nearSite) then
				return false, "You need to construct this near the required station."
			end
		end

		if (recipe.GetCanCraftFailureLines) then
			local lines = recipe:GetCanCraftFailureLines(client)
			local requirements = recipe.requirements or {}

			for _, line in ipairs(lines or {}) do
				local lower = string.lower(tostring(line))
				local isReq = false

				for uid, _ in pairs(requirements) do
					local itemTable = ix.item.Get(uid)
					local name = itemTable and itemTable.name or uid

					if (lower:find(string.lower(tostring(name)), 1, true) or lower:find(string.lower(uid), 1, true)) then
						isReq = true
						break
					end
				end

				-- Materials are already on the site; ignore ingredient lines. Keep tool / other blockers.
				if (!isReq and !lower:find("station", 1, true) and !lower:find("near a", 1, true) and !lower:find("near the", 1, true)) then
					return false, tostring(line)
				end
			end
		end

		return true, recipe, hitPoints
	end

	--- Add construction points from a hands hit. Multiple players can contribute.
	--- @return boolean handled (true = this was a construction attempt)
	function ix.buildmode.ContributeConstruction(client, site)
		local adminTool = ix.buildmode.PlayerHasAdminBuildTool(client)

		-- Admin LMB on incomplete sites: phantom-fill materials, then finish.
		if (adminTool and IsValid(site) and !site:IsReadyToFinish()) then
			local recipe = ix.buildmode.GetRecipe(site:GetRecipeID())

			if (recipe) then
				local deposited = {}

				for uniqueID, need in pairs(recipe.requirements or {}) do
					need = tonumber(need) or 0

					if (need > 0) then
						deposited[uniqueID] = need
					end
				end

				site:SetDepositedTable(deposited)
			end
		end

		local can, recipeOrReason, hitPoints = ix.buildmode.CanContributeConstruction(client, site)

		if (!can) then
			if (IsValid(site) and site:IsReadyToFinish()) then
				if (IsValid(client) and isstring(recipeOrReason) and recipeOrReason != "") then
					notifyConstructThrottled(client, recipeOrReason, recipeOrReason, 2.5)
				end

				return true
			end

			return false
		end

		local recipe = recipeOrReason
		local required = tonumber(site:GetConstructionRequired()) or 0

		if (required <= 0) then
			required = ix.buildmode.GetRequiredConstructionPoints(recipe)
			site:SetConstructionRequired(required)
		end

		local points = tonumber(site:GetConstructionPoints()) or 0
		local wasZero = points <= 0

		points = points + hitPoints
		site:SetConstructionPoints(points)
		site:SetFinishing(true)
		site:SetBuildProgress(math.Clamp(points / required, 0, 1))

		playConstructHitSound(site, recipe)

		-- Progress is shown on the Helix entity tooltip (bar + Nx); avoid chat spam.
		if (wasZero and ix.log and ix.log.Add) then
			buildLog(client, string.format(
				"started constructing '%s' (+%d, need %.0f)%s",
				recipeLogName(recipe), hitPoints, required,
				adminTool and " [admin rig]" or ""
			))
		end

		if (points >= required) then
			clearBuildProgressTimer(site)
			site:SetBuildProgress(1)
			ix.buildmode.CompleteSite(client, site, recipe)
		end

		return true
	end

	--- Remove construction points (hands RMB). Same gates as contributing.
	function ix.buildmode.RegressConstruction(client, site)
		local can, recipeOrReason, hitPoints = ix.buildmode.CanContributeConstruction(client, site)

		if (!can) then
			if (IsValid(site) and site:IsReadyToFinish()) then
				if (IsValid(client) and isstring(recipeOrReason) and recipeOrReason != "") then
					notifyConstructThrottled(client, recipeOrReason, recipeOrReason, 2.5)
				end

				return true
			end

			return false
		end

		local recipe = recipeOrReason
		local required = tonumber(site:GetConstructionRequired()) or 0

		if (required <= 0) then
			required = ix.buildmode.GetRequiredConstructionPoints(recipe)
			site:SetConstructionRequired(required)
		end

		local points = tonumber(site:GetConstructionPoints()) or 0

		if (points <= 0) then
			notifyConstructThrottled(client, "no_construct_progress", "No construction progress to remove.", 2.5)
			return true
		end

		points = math.max(0, points - hitPoints)
		site:SetConstructionPoints(points)
		site:SetBuildProgress(math.Clamp(points / required, 0, 1))

		if (points <= 0) then
			site:SetFinishing(false)
			site:SetBuildProgress(0)
		end

		playConstructRegressSound(site)

		return true
	end

	-- Legacy name kept for any lingering callers; redirects to hands contribution.
	function ix.buildmode.FinishSite(client, site)
		if (IsValid(client)) then
			client:Notify("Equip your hands: LMB builds, RMB removes progress.")
		end

		if (IsValid(site) and IsValid(client)) then
			ix.buildmode.ContributeConstruction(client, site)
		end
	end

	local function handsHoldingObject(client)
		local weapon = client:GetActiveWeapon()

		if (!IsValid(weapon) or weapon:GetClass() != "ix_hands") then
			return true
		end

		return weapon.IsHoldingObject and weapon:IsHoldingObject()
	end

	--- Listen for hands LMB/RMB while aiming at a ready build site (no SWEP patch).
	hook.Add("PlayerTick", "ixBuildmodeConstructWork", function(client)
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

		local site = ix.buildmode.GetAimedBuildSite(client)

		if (!IsValid(site)) then
			return
		end

		local adminTool = ix.buildmode.PlayerHasAdminBuildTool(client)

		if (!site:IsReadyToFinish() and !adminTool) then
			return
		end

		local recipe = ix.buildmode.GetRecipe(site:GetRecipeID())
		local cooldown = ix.buildmode.GetConstructionHitCooldown
			and ix.buildmode.GetConstructionHitCooldown(client, recipe)
			or (ix.buildmode.CONSTRUCTION_HIT_COOLDOWN or 0.5)

		if ((client.ixBuildConstructNext or 0) > CurTime()) then
			return
		end

		client.ixBuildConstructNext = CurTime() + cooldown

		-- LMB progressive; if both held, prefer LMB.
		if (attack) then
			ix.buildmode.ContributeConstruction(client, site)
		else
			-- RMB only makes sense once materials are in and progress exists.
			if (site:IsReadyToFinish()) then
				ix.buildmode.RegressConstruction(client, site)
			end
		end
	end)

	function ix.buildmode.CompleteSite(client, site, recipe)
		if (!IsValid(site)) then
			return
		end

		recipe = recipe or ix.buildmode.GetRecipe(site:GetRecipeID())

		if (!recipe) then
			site:Remove()
			return
		end

		local pos = site:GetPos()
		local ang = site:GetAngles()
		local freeze = site:GetWantFreeze()
		local class = ix.buildmode.GetBuildClass(recipe)

		if (ix.emplacement and ix.emplacement.ResolveClass) then
			class = ix.emplacement.ResolveClass(class)
		end

		local model = ix.buildmode.GetBuildModel(recipe)
		local skin = ix.buildmode.GetBuildSkin(recipe)

		site:Remove()

		local ent = ents.Create(class)

		if (!IsValid(ent)) then
			if (IsValid(client)) then
				client:Notify("Failed to spawn finished build.")
			end

			return
		end

		ent:SetPos(pos)
		ent:SetAngles(ang)

		if (istable(recipe.build) and isfunction(recipe.build.setup)) then
			recipe.build.setup(ent, client, recipe)
		end

		-- Always apply recipe model when provided (required for ix_container when setup is also used).
		-- Emplacements (and other multi-part ents) set skipModel so gredwitch Initialize owns models.
		local skipModel = istable(recipe.build) and recipe.build.skipModel == true

		if (!skipModel and model and model != "") then
			ent:SetModel(model)
			ent:SetSkin(skin)
		end

		ent:Spawn()
		ent:Activate()

		if (class == "ix_container") then
			ix.buildmode.EnsureHelixContainerInventory(ent)
		elseif (class == "ix_mnhr_cargo_attachment") then
			timer.Simple(0, function()
				if (!IsValid(ent)) then
					return
				end

				local mnhr = ix.plugin.Get("mnhrsuitrack")

				if (mnhr) then
					if (mnhr.EnsureCargoEntityInventory) then
						mnhr:EnsureCargoEntityInventory(ent)
					end

					if (mnhr.SaveData) then
						mnhr:SaveData()
					end
				end
			end)
		elseif (class == "ix_mnhr_ammo_bearer") then
			timer.Simple(0, function()
				if (!IsValid(ent)) then
					return
				end

				local mnhr = ix.plugin.Get("mnhrsuitrack")

				if (mnhr) then
					if (mnhr.InitAmmoBearerEntityAmmo) then
						mnhr:InitAmmoBearerEntityAmmo(ent, 0, "")
					end

					if (mnhr.SaveData) then
						mnhr:SaveData()
					end
				end
			end)
		elseif (class == "ix_mnhr_tank_attachment" or class == "ix_mnhr_stationary_tank") then
			timer.Simple(0, function()
				if (!IsValid(ent)) then
					return
				end

				local mnhr = ix.plugin.Get("mnhrsuitrack")

				if (mnhr) then
					if (mnhr.InitTankEntityFluid) then
						mnhr:InitTankEntityFluid(ent, nil, 0, 1)
					end

					if (mnhr.SaveData) then
						mnhr:SaveData()
					end
				end
			end)
		elseif (class == "ix_mnhr_rack") then
			timer.Simple(0, function()
				if (!IsValid(ent)) then
					return
				end

				local mnhr = ix.plugin.Get("mnhrsuitrack")

				if (mnhr and mnhr.SaveData) then
					mnhr:SaveData()
				end
			end)
		end

		local snapPoints = ix.buildmode.GetRecipeSnapPoints(recipe)

		if (istable(snapPoints)) then
			ent.ixBuildSnapPoints = snapPoints
		end

		local phys = ent:GetPhysicsObject()

		if (IsValid(phys)) then
			-- Newly spawned props often start with motion disabled; Wake() alone does not unfreeze.
			phys:EnableMotion(freeze != true)

			if (!freeze) then
				phys:Wake()
			end
		end

		if (IsValid(ent) and ent:GetClass() == "ix_buildable") then
			ent.ixWantFreeze = freeze == true
		end

		if (IsValid(client)) then
			client:Notify("Construction complete.")
			buildLog(client, string.format(
				"finished construction of '%s' as %s at %.0f %.0f %.0f",
				recipeLogName(recipe),
				tostring(class),
				pos.x, pos.y, pos.z
			))
		end

		hook.Run("ixBuildCompleted", client, ent, recipe)
	end

	hook.Add("PlayerDisconnected", "ixBuildModeCleanup", function(client)
		ix.buildmode.ClearSession(client)
	end)
end
