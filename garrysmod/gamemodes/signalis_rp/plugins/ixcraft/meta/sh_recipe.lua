
local PLUGIN = PLUGIN
PLUGIN.meta = PLUGIN.meta or {}

local RECIPE = PLUGIN.meta.recipe or {}
RECIPE.__index = RECIPE
RECIPE.name = "undefined"
RECIPE.description = "undefined"
RECIPE.uniqueID = "undefined"
RECIPE.category = "Crafting"

--- Helix L(): server uses L(key, client, ...) for per-player language; client uses L(key, ...) only.
local function craftLang(client, phrase, ...)
	if (SERVER) then
		if (IsValid(client)) then
			return L(phrase, client, ...)
		end

		return L(phrase, ...)
	end

	return L(phrase, ...)
end

local function normalizeSubstanceId(s)
	if (!s) then
		return nil
	end

	s = string.lower(string.Trim(tostring(s)))

	if (s == "") then
		return nil
	end

	return s
end

local function parseThermoRequirement(entry)
	if (!istable(entry)) then
		return nil
	end

	local sid = normalizeSubstanceId(entry.substance or entry[1])

	if (!sid) then
		return nil
	end

	local vol = entry.volume
	local weight = entry.weight

	if (vol != nil and weight != nil) then
		return nil
	end

	vol = tonumber(vol)
	weight = tonumber(weight)

	if (vol == nil and weight == nil) then
		return nil
	end

	local minVol = tonumber(entry.minVolume)

	return { substance = sid, volume = vol, weight = weight, minVolume = minVol }
end

local function thermoRequirementLiters(entry, substance)
	if (entry.volume != nil) then
		return math.max(tonumber(entry.volume) or 0, 0)
	end

	local wpl = tonumber(substance.weightPerLiter) or 0

	if (wpl <= 0) then
		return nil
	end

	local liters = (tonumber(entry.weight) or 0) / wpl

	return math.floor(liters * 1000 + 1e-9) / 1000
end

local function thermoRequirementSelectLiters(parsed, substance, recipe)
	local consume = thermoRequirementLiters(parsed, substance)

	if (!consume or consume <= 0) then
		return nil
	end

	local minVol = tonumber(parsed.minVolume)

	if (minVol and minVol > 0 and recipe and recipe.UsesFluidProtocol and recipe:UsesFluidProtocol()) then
		return math.max(consume, minVol)
	end

	return consume
end

local function recipeItemCount(inventory, uniqueID, recipe)
	if (recipe and recipe.RequirementMustBeEmpty and recipe:RequirementMustBeEmpty(uniqueID)) then
		if (PLUGIN.craft and PLUGIN.craft.GetEmptyItemRequirementCount) then
			return PLUGIN.craft.GetEmptyItemRequirementCount(inventory, uniqueID)
		end

		return 0
	end

	if (PLUGIN.craft and PLUGIN.craft.GetItemRequirementCount) then
		return PLUGIN.craft.GetItemRequirementCount(inventory, uniqueID)
	end

	return inventory:GetItemCount(uniqueID)
end

--- requirementAlternatives option: keyed thermo `{ substance = "x", volume = ... }` or item `{ uid, count }`.
local function requirementAlternativeMatches(inventory, recipe, opt)
	local parsed = parseThermoRequirement(opt)

	if (parsed and ix.thermo and ix.thermo.GetSubstance(parsed.substance) and ix.thermo.GetInventorySubstanceVolume) then
		local substance = ix.thermo.GetSubstance(parsed.substance)
		local needLiters = thermoRequirementLiters(parsed, substance)

		if (!needLiters or needLiters <= 0) then
			return false
		end

		local have = ix.thermo.GetInventorySubstanceVolume(inventory, parsed.substance)

		return have + 1e-6 >= needLiters
	end

	if (istable(opt) and opt[1]) then
		local uid = opt[1]
		local amt = tonumber(opt[2]) or 1

		return recipeItemCount(inventory, uid, recipe) >= amt
	end

	return false
end

local function requirementAlternativeDescribeMissing(opt)
	local parsed = parseThermoRequirement(opt)

	if (parsed and ix.thermo and ix.thermo.GetSubstance(parsed.substance)) then
		local substance = ix.thermo.GetSubstance(parsed.substance)

		return substance and substance.name or parsed.substance
	end

	if (istable(opt) and opt[1]) then
		local uid = opt[1]
		local itemTable = ix.item.Get(uid)

		return itemTable and itemTable.name or uid
	end

	return "?"
end

function RECIPE:RequirementMustBeEmpty(uniqueID)
	if (self.requirementsMustBeEmpty == true) then
		return true
	end

	if (istable(self.requirementsMustBeEmpty)) then
		return self.requirementsMustBeEmpty[uniqueID] == true
	end

	return false
end

function RECIPE:GetThermoRequirementPreviewText()
	if (!self.thermoRequirements or #self.thermoRequirements == 0) then
		return ""
	end

	local parts = {}

	for _, entry in ipairs(self.thermoRequirements) do
		local parsed = parseThermoRequirement(entry)

		if (!parsed) then
			continue
		end

		local substance = ix.thermo and ix.thermo.GetSubstance and ix.thermo.GetSubstance(parsed.substance)
		local name = substance and substance.name or parsed.substance

		if (parsed.volume != nil) then
			local vol = tonumber(parsed.volume) or 0
			local minVol = tonumber(parsed.minVolume)
			local fmt = (ix.thermo and ix.thermo.FormatVolume) and ix.thermo.FormatVolume(vol) or string.format("%.2f L", vol)

			if (minVol and minVol > vol + 1e-6) then
				local minFmt = (ix.thermo and ix.thermo.FormatVolume) and ix.thermo.FormatVolume(minVol) or string.format("%.2f L", minVol)
				parts[#parts + 1] = string.format("min %s %s (uses %s)", minFmt, name, fmt)
			else
				parts[#parts + 1] = fmt.." "..name
			end
		elseif (parsed.weight != nil) then
			local w = tonumber(parsed.weight) or 0
			local needL = substance and thermoRequirementLiters(parsed, substance)
			local volFmt = (needL and ix.thermo and ix.thermo.FormatVolume) and ix.thermo.FormatVolume(needL) or "?"
			parts[#parts + 1] = string.format("%.2f kg %s (~%s fluid, 1 mL floor)", w, name, volFmt)
		end
	end

	return table.concat(parts, ", ")
end

function RECIPE:GetThermoResultPreviewText()
	if (!self.thermoResults or #self.thermoResults == 0) then
		return ""
	end

	local parts = {}

	for _, entry in ipairs(self.thermoResults) do
		local parsed = parseThermoRequirement(entry)

		if (!parsed) then
			continue
		end

		local substance = ix.thermo and ix.thermo.GetSubstance and ix.thermo.GetSubstance(parsed.substance)
		local name = substance and substance.name or parsed.substance

		if (parsed.volume != nil) then
			local vol = tonumber(parsed.volume) or 0
			local fmt = (ix.thermo and ix.thermo.FormatVolume) and ix.thermo.FormatVolume(vol) or string.format("%.2f L", vol)
			parts[#parts + 1] = fmt.." "..name
		elseif (parsed.weight != nil) then
			local w = tonumber(parsed.weight) or 0
			local needL = substance and thermoRequirementLiters(parsed, substance)
			local volFmt = (needL and ix.thermo and ix.thermo.FormatVolume) and ix.thermo.FormatVolume(needL) or "?"
			parts[#parts + 1] = string.format("%.2f kg %s (~%s fluid, 1 mL floor)", w, name, volFmt)
		end
	end

	return table.concat(parts, ", ")
end

function RECIPE:UsesFluidProtocol()
	if (!isstring(self.fluidRequirementText) or string.Trim(self.fluidRequirementText) == "") then
		return false
	end

	if (self.fluidFillOnly == true) then
		if (!isstring(self.fluidResultText) or string.Trim(self.fluidResultText) == "") then
			return false
		end

		return (self.thermoResults and #self.thermoResults > 0)
	end

	if (self.fluidSourceOnly == true) then
		return (self.thermoRequirements and #self.thermoRequirements > 0)
	end

	if (!(self.fillSourceWithProduct == true) and (!isstring(self.fluidResultText) or string.Trim(self.fluidResultText) == "")) then
		return false
	end

	return (self.thermoResults and #self.thermoResults > 0)
end

function RECIPE:GetName()
	return self.name
end

function RECIPE:GetDescription()
	return self.description
end

function RECIPE:GetSkin()
	return self.skin
end

function RECIPE:GetModel()
	return self.model
end

function RECIPE:PreHook(name, func)
	if (!self.preHooks) then
		self.preHooks = {}
	end

	self.preHooks[name] = func
end

function RECIPE:PostHook(name, func)
	if (!self.postHooks) then
		self.postHooks = {}
	end

	self.postHooks[name] = func
end

function RECIPE:OnCanSee(client)
	local character = client:GetCharacter()

	if (!character) then
		return false
	end

	if (self.preHooks and self.preHooks["OnCanSee"]) then
		local a, b, c, d, e, f = self.preHooks["OnCanSee"](self, client)

		if (a != nil) then
			return a, b, c, d, e, f
		end
	end

	if (self.flag and !character:HasFlags(self.flag)) then
		return false
	end

	if (self.postHooks and self.postHooks["OnCanSee"]) then
		local a, b, c, d, e, f = self.postHooks["OnCanSee"](self, client)

		if (a != nil) then
			return a, b, c, d, e, f
		end
	end

	return true
end

--- Human-readable, localized failure lines for tooltips and OnCanCraft (single source of truth).
--- @return table lines
--- @return any earlyA, earlyB, earlyC, earlyD, earlyE, earlyF When set, OnCanCraft must return these instead of merging lines.
function RECIPE:GetCanCraftFailureLines(client)
	local lines = {}
	local character = client:GetCharacter()

	if (!character) then
		return lines
	end

	local preHookMessages = {}

	if (self.preHooks and self.preHooks["OnCanCraft"]) then
		local a, b, c, d, e, f = self.preHooks["OnCanCraft"](self, client)

		if (a != nil) then
			if (a == false and isstring(b) and b != "") then
				local msg = b

				if (msg:sub(1, 1) == "@") then
					msg = craftLang(client, msg:sub(2), c, d, e, f)
				end

				preHookMessages[#preHookMessages + 1] = msg
			else
				return lines, a, b, c, d, e, f
			end
		end
	end

	local inventory = character:GetInventory()
	local bHasItems
	local missingItems = ""

	if (self.flag and !character:HasFlags(self.flag)) then
		lines[#lines + 1] = craftLang(client, "CraftMissingFlag", self.flag)

		return lines
	end

	for uniqueID, amount in pairs(self.requirements or {}) do
		local need = amount

		if (ix.haven and ix.haven.rpg and ix.haven.rpg.GetCraftRequirementAmount) then
			need = ix.haven.rpg.GetCraftRequirementAmount(character, self, amount)
		end

		local have = recipeItemCount(inventory, uniqueID, self)

		if (have < need) then
			local itemTable = ix.item.Get(uniqueID)
			bHasItems = false

			if (self:RequirementMustBeEmpty(uniqueID) and PLUGIN.craft and PLUGIN.craft.GetItemRequirementCount(inventory, uniqueID) >= need and have < need) then
				missingItems = missingItems..(itemTable and itemTable.name or uniqueID).." (must be empty), "
			else
				missingItems = missingItems..(itemTable and itemTable.name or uniqueID)..", "
			end
		end
	end

	for _, altGroup in ipairs(self.requirementAlternatives or {}) do
		local options = altGroup.options or altGroup
		local hasEnough = false
		local firstOptionForMissing = nil

		if (istable(options[1])) then
			-- New format: { { "uid", n }, ... } and/or { substance = "x", volume = liters } thermo options
			for _, opt in ipairs(options) do
				firstOptionForMissing = firstOptionForMissing or opt

				if (requirementAlternativeMatches(inventory, self, opt)) then
					hasEnough = true

					break
				end
			end
		else
			-- Old format: { options = { "a", "b" }, amount = 1 } - need 1 of any (stack units summed)
			local amount = altGroup.amount or 1
			local total = 0

			for _, uid in ipairs(options) do
				total = total + recipeItemCount(inventory, uid, self)
			end

			hasEnough = (total >= amount)
			firstOptionForMissing = { options[1], amount }
		end

		if (!hasEnough) then
			local opt = firstOptionForMissing or options[1]

			bHasItems = false
			missingItems = missingItems..requirementAlternativeDescribeMissing(opt)..", "
		end
	end

	if (missingItems != "") then
		missingItems = missingItems:sub(1, -3)
	end

	local bToolsOk = true
	local missingTool = ""

	for _, toolEntry in pairs(self.tools or {}) do
		local options = istable(toolEntry) and toolEntry or { toolEntry }
		local hasAny = false
		local firstOptionForMissing = nil
		if (istable(options[1])) then
			-- New format: { { "small_knife", 2 }, { "large_knife", 1 } } - need 2 small OR 1 large
			for _, opt in ipairs(options) do
				local uid = opt[1]
				local amt = opt[2] or 1
				if (recipeItemCount(inventory, uid) >= amt) then
					hasAny = true
					break
				end
				firstOptionForMissing = firstOptionForMissing or opt
			end
		else
			-- Old format: "repairkit" or { "a", "b" } - need 1 of (single item or any)
			for _, uniqueID in ipairs(options) do
				if (recipeItemCount(inventory, uniqueID) >= 1) then
					hasAny = true
					break
				end
			end
			firstOptionForMissing = { options[1], 1 }
		end
		if (!hasAny) then
			local opt = firstOptionForMissing or options[1]
			local uid = istable(opt) and opt[1] or opt
			local firstOption = ix.item.Get(uid)
			bToolsOk = false
			missingTool = firstOption and firstOption.name or tostring(uid)
			break
		end
	end

	local bThermoOk = true
	local missingThermo = ""
	local thermoPluginMissing = false

	if (self.thermoRequirements and #self.thermoRequirements > 0 and !(self.UsesFluidProtocol and self:UsesFluidProtocol())) then
		if (!(ix.thermo and ix.thermo.GetSubstance and ix.thermo.GetInventorySubstanceVolume)) then
			bThermoOk = false
			thermoPluginMissing = true
		else
			for _, entry in ipairs(self.thermoRequirements) do
				local parsed = parseThermoRequirement(entry)

				if (!parsed) then
					continue
				end

				local substance = ix.thermo.GetSubstance(parsed.substance)

				if (!substance) then
					bThermoOk = false
					missingThermo = missingThermo..parsed.substance..", "
					continue
				end

				local needLiters = thermoRequirementSelectLiters(parsed, substance, self)

				if (needLiters == nil or needLiters <= 0) then
					bThermoOk = false
					missingThermo = missingThermo..(substance.name or parsed.substance)..", "
					continue
				end

				if (ix.haven and ix.haven.rpg and ix.haven.rpg.GetCraftThermoAmount) then
					needLiters = ix.haven.rpg.GetCraftThermoAmount(character, self, needLiters)
				end

				local have = ix.thermo.GetInventorySubstanceVolume(inventory, parsed.substance)

				if (have + 1e-6 < needLiters) then
					bThermoOk = false
					missingThermo = missingThermo..(substance.name or parsed.substance)..", "
				end
			end

			if (missingThermo != "" and missingThermo:sub(-2) == ", ") then
				missingThermo = missingThermo:sub(1, -3)
			end
		end
	end

	if (bHasItems == false) then
		lines[#lines + 1] = craftLang(client, "CraftMissingItem", missingItems)
	end

	if (!bToolsOk) then
		local waiveTools = (ix.buildmode
			and ix.buildmode.WaivesEmplacementTools
			and ix.buildmode.WaivesEmplacementTools(character, self))
			or (ix.buildmode
				and ix.buildmode.WaivesConstructionTools
				and ix.buildmode.WaivesConstructionTools(client, self))

		if (!waiveTools) then
			lines[#lines + 1] = craftLang(client, "CraftMissingTool", missingTool)
		end
	end

	if (character and ix.haven and ix.haven.rpg and ix.haven.rpg.CanCraftRecipe) then
		local okCraft, errCraft = ix.haven.rpg.CanCraftRecipe(character, self)

		if (okCraft == false) then
			lines[#lines + 1] = errCraft or "You lack the required craft specialty."
		end
	end

	-- Legacy numeric subskill gates (pre-SF2e). Kept as soft messaging only when SF fields absent.
	if (istable(self.skillRequirements) and character and !self.sfCraftSpecialty and !self.sfCraftRank) then
		for skillID, needLevel in pairs(self.skillRequirements) do
			needLevel = math.max(math.floor(tonumber(needLevel) or 0), 0)

			if (needLevel <= 0) then
				continue
			end

			local haveLevel = 0

			if (ix.haven and ix.haven.rpg and ix.haven.rpg.GetSubskillDisplayTotal) then
				haveLevel = math.floor(tonumber(ix.haven.rpg.GetSubskillDisplayTotal(character, skillID)) or 0)
			elseif (character.GetSubskill) then
				haveLevel = math.max(0, math.floor(tonumber(character:GetSubskill(skillID, 0)) or 0))
			end

			if (haveLevel < needLevel) then
				local skillName = skillID
				local def = ix.haven and ix.haven.rpg and ix.haven.rpg.subskills and ix.haven.rpg.subskills.list[skillID]

				if (istable(def) and def.name) then
					skillName = def.name
				end

				lines[#lines + 1] = craftLang(client, "CraftMissingSkill", skillName, needLevel, haveLevel)
			end
		end
	end

	if (bThermoOk == false) then
		if (thermoPluginMissing) then
			lines[#lines + 1] = craftLang(client, "CraftThermoUnavailable")
		else
			lines[#lines + 1] = craftLang(client, "CraftMissingSubstance", missingThermo)
		end
	end

	-- Always run post-hooks (stations, proximity, etc.) even when items/tools are short so the tooltip can list
	-- every blocker at once instead of hiding station errors until ingredients are satisfied.
	if (self.postHooks and self.postHooks["OnCanCraft"]) then
		local a, b, c, d, e, f = self.postHooks["OnCanCraft"](self, client)

		if (a == false) then
			if (b != nil and b != "") then
				local msg = tostring(b)

				if (msg:sub(1, 1) == "@") then
					msg = craftLang(client, msg:sub(2), c, d, e, f)
				end

				lines[#lines + 1] = msg
			elseif (#lines == 0) then
				return lines, false, b, c, d, e, f
			end
		elseif (a != nil and a != true and #lines == 0) then
			return lines, a, b, c, d, e, f
		end
	end

	for _, msg in ipairs(preHookMessages) do
		lines[#lines + 1] = msg
	end

	return lines
end

function RECIPE:OnCanCraft(client)
	if (!client:GetCharacter()) then
		return false
	end

	-- SF2e / third-party gate (was registered but never fired before).
	local hookOk, hookErr = hook.Run("CanPlayerCraft", client, self)

	if (hookOk == false) then
		return false, hookErr
	end

	local lines, eA, eB, eC, eD, eE, eF = self:GetCanCraftFailureLines(client)

	if (eA != nil and #lines == 0) then
		return eA, eB, eC, eD, eE, eF
	end

	if (#lines > 0) then
		return false, table.concat(lines, "\n")
	end

	return true
end

if (SERVER) then
	-- Forge already stacks into existing slots via AddStackableToInventory; any remainder here is usually
	-- "inventory full". Default Helix crafting used inventory:Add(uniqueID) / Spawn(uniqueID, client) once per unit,
	-- which creates thousand stack-1 items. Grant in chunks up to stack limit instead.
	local function forgeGrantCraftRemainder(inventory, uniqueID, leftover, client, data)
		if (!inventory or leftover < 1) then
			return
		end

		local def = ix.item.list[uniqueID]
		local stackableForge = ix.itemforge and ix.itemforge.ItemDefIsStackable(def)

		if (!stackableForge) then
			for _ = 1, leftover do
				if (!inventory:Add(uniqueID, 1, data)) then
					ix.item.Spawn(uniqueID, client)
				end
			end

			return
		end

		local limit = ix.itemforge.GetStackLimit(def)
		local stackKey = ix.itemforge.GetItemCountDataKey and ix.itemforge.GetItemCountDataKey(def) or (ix.itemforge.STACK_DATA_KEY or "stack")
		local rem = leftover

		while (rem > 0) do
			local chunk = math.min(rem, limit)
			local newData = ix.itemforge.CopyItemData and ix.itemforge.CopyItemData(data) or {}
			newData[stackKey] = chunk

			local stdStackKey = ix.itemforge.STACK_DATA_KEY or "stack"

			if (stackKey != stdStackKey and newData[stdStackKey] == nil and not (ix.itemforge.IsAmmoItemDef and ix.itemforge.IsAmmoItemDef(def))) then
				newData[stdStackKey] = chunk
			end

			local spawnData = (ix.itemforge.PrepareStackSpawnData and ix.itemforge.PrepareStackSpawnData(uniqueID, newData)) or newData

			if (inventory:Add(uniqueID, 1, spawnData) == false) then
				ix.item.Spawn(uniqueID, client, nil, nil, spawnData)
			end

			rem = rem - chunk
		end
	end

	function RECIPE:OnCraft(client)
		local bCanCraft, failString, c, d, e, f = self:OnCanCraft(client)

		if (bCanCraft == false) then
			return false, failString, c, d, e, f
		end

		if (self.preHooks and self.preHooks["OnCraft"]) then
			local a, b, c, d, e, f = self.preHooks["OnCraft"](self, client)

			if (a != nil) then
				return a, b, c, d, e, f
			end
		end

		local character = client:GetCharacter()
		local inventory = character:GetInventory()
		local craft = PLUGIN.craft
		local rpg = ix.haven and ix.haven.rpg
		local craftDegree = 2
		local craftRoll, craftTotal, craftDC = 10, 10, 0

		if (rpg and rpg.ResolveCraftCheck) then
			craftDegree, craftRoll, craftTotal, craftDC = rpg.ResolveCraftCheck(character, self)
		end

		-- Critical failure: no product; each ingredient *unit* has a chance to be destroyed
		-- (5 wires = 5 rolls; stackables lose units via RemoveItemUnitsFromInventory, never a whole stack per roll).
		if (craftDegree <= 0 and craftDC > 0) then
			local lossChance = 0.5

			if (ix.config and ix.config.Get) then
				lossChance = math.Clamp(tonumber(ix.config.Get("craftCritFailLossChance", 0.5)) or 0.5, 0, 1)
			end

			local function rollUnitLosses(need)
				need = math.max(0, math.floor(tonumber(need) or 0))
				local lost = 0

				for _ = 1, need do
					if (math.Rand(0, 1) < lossChance) then
						lost = lost + 1
					end
				end

				return lost
			end

			local function destroyUnits(uniqueID, lost)
				if (lost < 1 or !uniqueID or !craft or !craft.RemoveItemUnitsFromInventory) then
					return
				end

				if (self:RequirementMustBeEmpty(uniqueID) and craft.RemoveEmptyItemUnitsFromInventory) then
					craft.RemoveEmptyItemUnitsFromInventory(inventory, uniqueID, lost, client)
				else
					craft.RemoveItemUnitsFromInventory(inventory, uniqueID, lost, client)
				end
			end

			if (self.requirements and craft and craft.RemoveItemUnitsFromInventory) then
				for uniqueID, amount in pairs(self.requirements) do
					if (istable(amount)) then
						continue
					end

					local need = tonumber(amount) or 0

					if (rpg and rpg.GetCraftRequirementAmount) then
						need = rpg.GetCraftRequirementAmount(character, self, need)
					end

					destroyUnits(uniqueID, rollUnitLosses(need))
				end
			end

			-- Beat Billet etc. use alternatives only — must roll those units too.
			if (self.requirementAlternatives and craft and craft.RemoveItemUnitsFromInventory) then
				for _, altGroup in ipairs(self.requirementAlternatives) do
					local options = altGroup.options or altGroup

					if (istable(options[1])) then
						local pickedUid, pickedAmt = nil, 0

						for _, opt in ipairs(options) do
							if (parseThermoRequirement(opt) != nil) then
								continue
							end

							if (istable(opt) and opt[1]) then
								local uid = opt[1]
								local amt = tonumber(opt[2]) or 1

								if (rpg and rpg.GetCraftRequirementAmount) then
									amt = rpg.GetCraftRequirementAmount(character, self, amt)
								end

								if (recipeItemCount(inventory, uid, self) >= amt) then
									pickedUid, pickedAmt = uid, amt
									break
								end
							end
						end

						if (pickedUid) then
							destroyUnits(pickedUid, rollUnitLosses(pickedAmt))
						end
					else
						local amount = tonumber(altGroup.amount) or 1
						local lost = rollUnitLosses(amount)

						if (lost > 0 and craft.RemoveUnitsFromAnyUniqueIDs) then
							craft.RemoveUnitsFromAnyUniqueIDs(inventory, options, lost, client)
						end
					end
				end
			end

			local degreeName = (rpg and rpg.DEGREE_NAMES and rpg.DEGREE_NAMES[0]) or "Critical Failure"

			return false, string.format("%s (rolled %d+%d=%d vs DC %d). Materials may have been ruined.",
				degreeName, craftRoll or 0, (craftTotal or 0) - (craftRoll or 0), craftTotal or 0, craftDC)
		end

		if (self.requirements) then
			for uniqueID, amount in pairs(self.requirements) do
				if (istable(amount)) then
					return false, "@CraftConsumeFail"
				end

				local need = tonumber(amount) or 0

				if (rpg and rpg.GetCraftRequirementAmount) then
					need = rpg.GetCraftRequirementAmount(character, self, need)
				end

				if (craft and craft.RemoveItemUnitsFromInventory) then
					local removedOk = false

					if (self:RequirementMustBeEmpty(uniqueID) and craft.RemoveEmptyItemUnitsFromInventory) then
						removedOk = craft.RemoveEmptyItemUnitsFromInventory(inventory, uniqueID, need, client)
					else
						removedOk = craft.RemoveItemUnitsFromInventory(inventory, uniqueID, need, client)
					end

					if (!removedOk) then
						return false, "@CraftConsumeFail"
					end
				else
					local removed = 0

					while (removed < need) do
						local found = false

						for _, itemTable in pairs(inventory:GetItems()) do
							if (itemTable.uniqueID == uniqueID) then
								itemTable:Remove()
								removed = removed + 1
								found = true
								break
							end
						end

						if (!found) then
							return false, "@CraftConsumeFail"
						end
					end
				end
			end
		end

		local fluidProtocolActive = (craft and craft.IsFluidProtocolActive and craft.IsFluidProtocolActive(client, self)) or false

		if (self.requirementAlternatives) then
			for _, altGroup in ipairs(self.requirementAlternatives) do
				local options = altGroup.options or altGroup
				local hasThermoOption = false

				if (istable(options[1])) then
					for _, opt in ipairs(options) do
						if (parseThermoRequirement(opt) != nil) then
							hasThermoOption = true
							break
						end
					end
				end

				if (fluidProtocolActive and hasThermoOption) then
					continue
				end

				if (istable(options[1])) then
					local picked = nil

					for _, opt in ipairs(options) do
						local parsed = parseThermoRequirement(opt)

						if (parsed and ix.thermo and ix.thermo.GetSubstance(parsed.substance)) then
							local liters = thermoRequirementLiters(parsed, ix.thermo.GetSubstance(parsed.substance))

							if (liters and liters > 0 and ix.thermo.GetInventorySubstanceVolume(inventory, parsed.substance) + 1e-6 >= liters) then
								picked = { kind = "thermo", substance = parsed.substance, liters = liters }
								break
							end
						elseif (istable(opt) and opt[1]) then
							local uid = opt[1]
							local amt = tonumber(opt[2]) or 1

							if (recipeItemCount(inventory, uid, self) >= amt) then
								picked = { kind = "item", uid = uid, amt = amt }
								break
							end
						end
					end

					if (!picked) then
						return false, "@CraftConsumeFail"
					end

					if (picked.kind == "thermo") then
						if (!fluidProtocolActive and !ix.thermo.ConsumeSubstanceVolumeFromInventory(inventory, picked.substance, picked.liters, nil)) then
							return false, "@CraftConsumeFail"
						end
					else
						local uid, amt = picked.uid, picked.amt

						if (craft and craft.RemoveItemUnitsFromInventory) then
							local removedOk = false

							if (self:RequirementMustBeEmpty(uid) and craft.RemoveEmptyItemUnitsFromInventory) then
								removedOk = craft.RemoveEmptyItemUnitsFromInventory(inventory, uid, amt, client)
							else
								removedOk = craft.RemoveItemUnitsFromInventory(inventory, uid, amt, client)
							end

							if (!removedOk) then
								return false, "@CraftConsumeFail"
							end
						else
							local removed = 0

							for _, itemTable in pairs(inventory:GetItems()) do
								if (removed >= amt) then break end
								if (itemTable.uniqueID == uid and (!self:RequirementMustBeEmpty(uid) or PLUGIN.craft.IsRequirementItemEmpty(itemTable))) then
									itemTable:Remove()
									removed = removed + 1
								end
							end
						end
					end
				else
					local amount = altGroup.amount or 1

					if (craft and craft.RemoveUnitsFromAnyUniqueIDs) then
						if (!craft.RemoveUnitsFromAnyUniqueIDs(inventory, options, amount, client)) then
							return false, "@CraftConsumeFail"
						end
					else
						local removed = 0

						for _, uniqueID in ipairs(options) do
							if (removed >= amount) then break end
							for _, itemTable in pairs(inventory:GetItems()) do
								if (removed >= amount) then break end
								if (itemTable.uniqueID == uniqueID) then
									itemTable:Remove()
									removed = removed + 1
									break
								end
							end
						end
					end
				end
			end
		end

		if (!fluidProtocolActive and self.thermoRequirements and #self.thermoRequirements > 0 and ix.thermo and ix.thermo.ConsumeSubstanceVolumeFromInventory) then
			for _, entry in ipairs(self.thermoRequirements) do
				local parsed = parseThermoRequirement(entry)

				if (!parsed) then
					continue
				end

				local substance = ix.thermo.GetSubstance(parsed.substance)

				if (!substance) then
					return false, "@CraftConsumeFail"
				end

				local liters = thermoRequirementLiters(parsed, substance)

				if (!liters or liters <= 0) then
					return false, "@CraftConsumeFail"
				end

				if (ix.haven and ix.haven.rpg and ix.haven.rpg.GetCraftThermoAmount) then
					liters = ix.haven.rpg.GetCraftThermoAmount(character, self, liters)
				end

				if (!ix.thermo.ConsumeSubstanceVolumeFromInventory(inventory, parsed.substance, liters, nil)) then
					return false, "@CraftConsumeFail"
				end
			end
		end

		if (fluidProtocolActive and craft and craft.ExecuteFluidProtocolPlan) then
			local okFluid, errFluid = craft.ExecuteFluidProtocolPlan(client, self, inventory)

			if (!okFluid) then
				return false, errFluid or "@CraftConsumeFail"
			end
		end

		local perfectionist = rpg and rpg.HasPerfectionist and rpg.HasPerfectionist(character)
		local resultQualityId = nil

		if (rpg and rpg.ResolveCraftResultQualityId and rpg.IsArtisanCraft and rpg.IsArtisanCraft(self)) then
			resultQualityId = rpg.ResolveCraftResultQualityId(character, self, craftDegree, nil)
		end

		local function applyResultQuality(item)
			if (!item) then return end

			if (resultQualityId != nil and item.SetData) then
				item:SetData("quality", resultQualityId)
			end

			if (perfectionist and rpg and rpg.ApplyPerfectionistItemBonus) then
				rpg.ApplyPerfectionistItemBonus(item)
			end
		end

		local function giveCraftResults()
			for uniqueID, amount in pairs(self.results or {}) do
				if (istable(amount)) then
					if (amount["min"] and amount["max"]) then
						amount = math.random(amount["min"], amount["max"])
					else
						amount = amount[math.random(1, #amount)]
					end
				end

				amount = tonumber(amount) or 0

				if (rpg and rpg.GetCraftResultAmount) then
					amount = rpg.GetCraftResultAmount(character, self, amount, craftDegree)
				end

				local spawnData = nil

				if (resultQualityId != nil) then
					spawnData = {quality = resultQualityId}
				end

				if (amount > 0 and ix.itemforge and ix.itemforge.AddStackableToInventory and ix.item.list[uniqueID] and ix.itemforge.ItemDefIsStackable(ix.item.list[uniqueID])) then
					local added = ix.itemforge.AddStackableToInventory(inventory, uniqueID, amount, spawnData)
					forgeGrantCraftRemainder(inventory, uniqueID, math.max(0, amount - added), client, spawnData)

					if (resultQualityId != nil or perfectionist) then
						for _, it in pairs(inventory:GetItems() or {}) do
							if (it.uniqueID == uniqueID) then
								applyResultQuality(it)
							end
						end
					end
				elseif (amount > 0 and ix.itemforge and ix.item.list[uniqueID] and ix.itemforge.ItemDefIsStackable(ix.item.list[uniqueID])) then
					forgeGrantCraftRemainder(inventory, uniqueID, amount, client, spawnData)
				else
					for i = 1, amount do
						local a, b = inventory:Add(uniqueID, 1, spawnData)
						local created = nil

						if (istable(a) and a.SetData) then
							created = a
						elseif (isnumber(a) and inventory.GetItemAt) then
							created = inventory:GetItemAt(a, b)
						end

						if (created) then
							applyResultQuality(created)
						elseif (a == false) then
							ix.item.Spawn(uniqueID, client, nil, nil, spawnData)
						end
					end
				end
			end
		end

		if (ix.thermo and ix.thermo.WithSpawnContext) then
			ix.thermo.WithSpawnContext("ixcraft", giveCraftResults)
		else
			giveCraftResults()
		end

		if (self.postHooks and self.postHooks["OnCraft"]) then
			local a, b, c, d, e, f = self.postHooks["OnCraft"](self, client)

			if (a != nil) then
				return a, b, c, d, e, f
			end
		end

		if (craftDC > 0 and rpg and rpg.DEGREE_NAMES) then
			local degreeName = rpg.DEGREE_NAMES[craftDegree] or "Success"
			return true, string.format("%s (rolled %d vs DC %d).", degreeName, craftTotal or 0, craftDC)
		end

		return true, "@CraftSuccess", self.GetName and self:GetName() or self.name
	end
end

PLUGIN.meta.recipe = RECIPE
