local PLUGIN = PLUGIN

if (!SERVER) then return end

util.AddNetworkString("ixCraftFluidProtocolOpenRequest")
util.AddNetworkString("ixCraftFluidProtocolOpen")
util.AddNetworkString("ixCraftFluidProtocolSubmit")

PLUGIN.craft.fluidProtocolSessions = PLUGIN.craft.fluidProtocolSessions or {}

local function normID(s)
	if (!s) then return nil end
	s = string.lower(string.Trim(tostring(s)))
	return (s != "") and s or nil
end

local function parseStarFactor(value)
	if (!isstring(value)) then return nil end
	local t = string.Trim(value)
	if (t == "") then return nil end
	if (t == "*") then return 1 end
	local a = t:match("^([%+%-]?%d*%.?%d+)%s*%*$")
	if (a) then return tonumber(a) end
	local b = t:match("^%*%s*([%+%-]?%d*%.?%d+)$")
	if (b) then return tonumber(b) end
	return nil
end

local function parseFluidEntry(entry)
	if (!istable(entry)) then return nil end
	local sid = normID(entry.substance or entry[1])
	if (!sid) then return nil end

	local out = {
		substance = sid,
		volumeRaw = entry.volume,
		weightRaw = entry.weight,
		minVolumeRaw = entry.minVolume,
		maxContainers = tonumber(entry.maxContainers),
		sourceGroup = entry.sourceGroup,
	}

	out.volumeNum = tonumber(out.volumeRaw)
	out.weightNum = tonumber(out.weightRaw)
	out.minVolumeNum = tonumber(out.minVolumeRaw)
	out.volumeFactor = parseStarFactor(out.volumeRaw)
	out.weightFactor = parseStarFactor(out.weightRaw)

	local hasVol = (out.volumeRaw != nil)
	local hasWeight = (out.weightRaw != nil)
	if (hasVol and hasWeight) then return nil end
	if (!hasVol and !hasWeight) then return nil end

	out.isWildcard = (out.volumeFactor != nil or out.weightFactor != nil)
	return out
end

local function entryToLiters(parsed, baseLiters)
	if (!parsed or !ix.thermo or !ix.thermo.GetSubstance) then return nil, nil end
	local substance = ix.thermo.GetSubstance(parsed.substance)
	if (!substance) then return nil, nil end

	if (parsed.volumeNum != nil) then
		return math.max(parsed.volumeNum, 0), substance
	end

	if (parsed.volumeFactor != nil) then
		if (baseLiters == nil) then return nil, substance end
		return math.max((tonumber(baseLiters) or 0) * parsed.volumeFactor, 0), substance
	end

	local wpl = tonumber(substance.weightPerLiter) or 0
	if (wpl <= 0) then return nil, substance end

	if (parsed.weightNum != nil) then
		return math.max(parsed.weightNum / wpl, 0), substance
	end

	if (parsed.weightFactor != nil) then
		if (baseLiters == nil) then return nil, substance end
		local kg = math.max((tonumber(baseLiters) or 0) * parsed.weightFactor, 0)
		return kg / wpl, substance
	end

	return nil, substance
end

local function fmtVol(l)
	if (ix.thermo and ix.thermo.FormatVolume) then return ix.thermo.FormatVolume(l) end
	return string.format("%.2f L", tonumber(l) or 0)
end

local function sourceNeedText(parsed, liters)
	if (parsed.isWildcard) then
		return tostring(parsed.volumeRaw or parsed.weightRaw)
	end

	local minL = parsed.minVolumeNum

	if (minL and minL > (liters or 0) + 1e-6) then
		return string.format("min %s (uses %s)", fmtVol(minL), fmtVol(liters))
	end

	return fmtVol(liters)
end

local function inValidContainerList(recipe, item)
	if (!item) then return false end
	local list = recipe and recipe.validContainers
	if (!istable(list) or table.IsEmpty(list)) then return true end
	for _, uid in ipairs(list) do
		if (item.uniqueID == uid) then return true end
	end
	return false
end

local function getInventoryItemByID(inventory, itemID)
	itemID = tonumber(itemID)
	if (!inventory or !itemID) then return nil end
	for _, item in pairs(inventory:GetItems()) do
		if (item.id == itemID) then return item end
	end
	return nil
end

local function itemStoredName(item)
	local sid = ix.thermo.GetStoredSubstanceID(item)
	if (!sid) then return "Empty" end
	local sub = ix.thermo.GetSubstance and ix.thermo.GetSubstance(sid)
	return (sub and sub.name) or sid
end

local function buildSourceCandidates(inventory, recipe, substanceID)
	local out = {}
	for _, item in pairs(inventory:GetItems()) do
		if (!ix.thermo.IsThermoContainer(item)) then continue end
		if (!inValidContainerList(recipe, item)) then continue end
		if (ix.thermo.GetStoredSubstanceID(item) != substanceID) then continue end
		local vol = ix.thermo.GetCurrentVolume(item)
		if (vol <= 1e-6) then continue end
		out[#out + 1] = {
			itemID = item.id,
			itemName = item.name or item.uniqueID or ("Item #" .. tostring(item.id)),
			storedName = itemStoredName(item),
			availableLiters = vol,
			availableText = fmtVol(vol),
		}
	end
	table.sort(out, function(a, b)
		if (a.availableLiters == b.availableLiters) then return a.itemID < b.itemID end
		return a.availableLiters > b.availableLiters
	end)
	return out
end

local function buildFillCandidates(inventory, recipe, substanceID)
	local out = {}
	for _, item in pairs(inventory:GetItems()) do
		if (!ix.thermo.IsThermoContainer(item)) then continue end
		if (!inValidContainerList(recipe, item)) then continue end
		if (!ix.thermo.ItemCanStoreSubstance(item, substanceID)) then continue end
		local cap = ix.thermo.GetCapacityLiters(item)
		local vol = ix.thermo.GetCurrentVolume(item)
		local storedID = ix.thermo.GetStoredSubstanceID(item)
		if (storedID and storedID != substanceID) then continue end
		local space = math.max(cap - vol, 0)
		if (space <= 1e-6) then continue end
		out[#out + 1] = {
			itemID = item.id,
			itemName = item.name or item.uniqueID or ("Item #" .. tostring(item.id)),
			storedName = itemStoredName(item),
			spaceLiters = space,
			spaceText = fmtVol(space),
		}
	end
	table.sort(out, function(a, b)
		if (a.spaceLiters == b.spaceLiters) then return a.itemID < b.itemID end
		return a.spaceLiters > b.spaceLiters
	end)
	return out
end

local function maxSum(cands, field, limit)
	local n = 0
	limit = tonumber(limit)
	local used = 0
	for _, c in ipairs(cands or {}) do
		if (limit and limit > 0 and used >= limit) then break end
		n = n + (tonumber(c[field]) or 0)
		used = used + 1
	end
	return n
end

local function pickOptionByID(group, optionID)
	optionID = tonumber(optionID) or 1
	for _, opt in ipairs(group.options or {}) do
		if ((tonumber(opt.optionID) or 1) == optionID) then return opt end
	end
	return group.options and group.options[1] or nil
end

local function sanitizeContainerIDs(raw, limit)
	local out, seen = {}, {}
	limit = tonumber(limit)
	for _, id in ipairs(raw or {}) do
		id = tonumber(id)
		if (id and !seen[id]) then
			out[#out + 1] = id
			seen[id] = true
			if (limit and limit > 0 and #out >= limit) then break end
		end
	end
	return out
end

local function selectedSourceVolume(inventory, recipe, substanceID, containerIDs)
	local total = 0
	for _, id in ipairs(containerIDs or {}) do
		local item = getInventoryItemByID(inventory, id)
		if (!item or !ix.thermo.IsThermoContainer(item)) then continue end
		if (!inValidContainerList(recipe, item)) then continue end
		if (ix.thermo.GetStoredSubstanceID(item) != substanceID) then continue end
		total = total + math.max(ix.thermo.GetCurrentVolume(item), 0)
	end
	return total
end

local function selectedFillSpace(inventory, recipe, substanceID, containerIDs)
	local total = 0
	for _, id in ipairs(containerIDs or {}) do
		local item = getInventoryItemByID(inventory, id)
		if (!item or !ix.thermo.IsThermoContainer(item)) then continue end
		if (!inValidContainerList(recipe, item)) then continue end
		if (!ix.thermo.ItemCanStoreSubstance(item, substanceID)) then continue end
		local sid = ix.thermo.GetStoredSubstanceID(item)
		if (sid and sid != substanceID) then continue end
		local space = math.max(ix.thermo.GetCapacityLiters(item) - ix.thermo.GetCurrentVolume(item), 0)
		total = total + space
	end
	return total
end

local function buildSourceGroups(recipe)
	local groups = {}

	for i, entry in ipairs(recipe.thermoRequirements or {}) do
		local parsed = parseFluidEntry(entry)
		if (!parsed) then continue end
		local liters, sub = entryToLiters(parsed, nil)
		if (!sub) then continue end
		groups[#groups + 1] = {
			groupID = "req:" .. i,
			title = sub.name or sub.id,
			alternatives = false,
			maxContainers = parsed.maxContainers or tonumber(recipe.maxSourceContainers),
			options = {{
				optionID = 1,
				substance = sub.id,
				substanceName = sub.name or sub.id,
				isWildcard = parsed.isWildcard,
				starFactor = parsed.volumeFactor or parsed.weightFactor,
				needLiters = liters,
				minLiters = parsed.minVolumeNum,
				needText = sourceNeedText(parsed, liters),
				sourceGroup = parsed.sourceGroup,
			}},
		}
	end

	for altIdx, altGroup in ipairs(recipe.requirementAlternatives or {}) do
		local options = altGroup.options or altGroup
		local groupOpts = {}
		if (istable(options[1])) then
			for optIdx, opt in ipairs(options) do
				local parsed = parseFluidEntry(opt)
				if (!parsed) then continue end
				local liters, sub = entryToLiters(parsed, nil)
				if (!sub) then continue end
				groupOpts[#groupOpts + 1] = {
					optionID = optIdx,
					substance = sub.id,
					substanceName = sub.name or sub.id,
					isWildcard = parsed.isWildcard,
					starFactor = parsed.volumeFactor or parsed.weightFactor,
					needLiters = liters,
					minLiters = parsed.minVolumeNum,
					needText = sourceNeedText(parsed, liters),
				}
			end
		end
		if (#groupOpts > 0) then
			groups[#groups + 1] = {
				groupID = "alt:" .. altIdx,
				title = "Alternative fluid requirement " .. altIdx,
				alternatives = true,
				maxContainers = tonumber(altGroup.maxContainers) or tonumber(recipe.maxSourceContainers),
				options = groupOpts,
			}
		end
	end

	return groups
end

local function buildResultGroups(recipe)
	local groups = {}
	for i, entry in ipairs(recipe.thermoResults or {}) do
		local parsed = parseFluidEntry(entry)
		if (!parsed) then continue end
		local liters, sub = entryToLiters(parsed, nil)
		if (!sub) then continue end
		groups[#groups + 1] = {
			groupID = "res:" .. i,
			title = sub.name or sub.id,
			alternatives = false,
			maxContainers = parsed.maxContainers or tonumber(recipe.maxFillContainers),
			options = {{
				optionID = 1,
				substance = sub.id,
				substanceName = sub.name or sub.id,
				isWildcard = parsed.isWildcard,
				starFactor = parsed.volumeFactor or parsed.weightFactor,
				needLiters = liters,
				needText = parsed.isWildcard and (tostring(parsed.volumeRaw or parsed.weightRaw)) or fmtVol(liters),
				sourceGroup = parsed.sourceGroup,
			}},
		}
	end
	return groups
end

local function buildOpenPayload(client, recipe)
	local char = client:GetCharacter()
	if (!char) then return nil, "@CraftConsumeFail" end
	local inv = char:GetInventory()

	local sourceGroups = buildSourceGroups(recipe)
	local resultGroups = buildResultGroups(recipe)
	local fillSourceWithProduct = (recipe.fillSourceWithProduct == true)
	local fillOnly = (recipe.fluidFillOnly == true)
	local sourceOnly = (recipe.fluidSourceOnly == true)

	if (fillOnly) then
		if (#resultGroups == 0) then
			return nil, "This recipe has no fluid output groups configured."
		end
	elseif (sourceOnly) then
		if (#sourceGroups == 0) then
			return nil, "This recipe has no fluid source groups configured."
		end
	elseif (#sourceGroups == 0 or #resultGroups == 0) then
		return nil, "This recipe has no fluid protocol groups configured."
	end

	local payload = {
		recipeID = recipe.uniqueID,
		recipeName = recipe.GetName and recipe:GetName() or recipe.name or recipe.uniqueID,
		sourcePrompt = recipe.fluidRequirementText,
		fillPrompt = recipe.fluidResultText,
		fillSourceWithProduct = fillSourceWithProduct,
		sourceGroups = {},
		fillGroups = {},
		resultGroups = resultGroups,
	}

	if (!fillOnly) then
		for _, group in ipairs(sourceGroups) do
			local outGroup = { groupID = group.groupID, title = group.title, alternatives = group.alternatives, maxContainers = group.maxContainers, options = {} }

			for _, opt in ipairs(group.options) do
				local cands = buildSourceCandidates(inv, recipe, opt.substance)
				local optOut = table.Copy(opt)
				optOut.candidates = cands
				outGroup.options[#outGroup.options + 1] = optOut
			end

			payload.sourceGroups[#payload.sourceGroups + 1] = outGroup
		end
	end

	if (!fillSourceWithProduct and !sourceOnly) then
		for _, group in ipairs(resultGroups) do
			local outGroup = { groupID = group.groupID, title = group.title, alternatives = group.alternatives, maxContainers = group.maxContainers, options = {} }

			for _, opt in ipairs(group.options) do
				local cands = buildFillCandidates(inv, recipe, opt.substance)
				local optOut = table.Copy(opt)
				optOut.candidates = cands
				outGroup.options[#outGroup.options + 1] = optOut
			end

			payload.fillGroups[#payload.fillGroups + 1] = outGroup
		end
	end

	return payload
end

function PLUGIN.craft.ClearFluidProtocolSession(client)
	if (!IsValid(client)) then return end
	PLUGIN.craft.fluidProtocolSessions[client:SteamID64()] = nil
end

function PLUGIN.craft.IsFluidProtocolActive(client, recipe)
	if (!IsValid(client) or !recipe) then return false end
	local session = PLUGIN.craft.fluidProtocolSessions[client:SteamID64()]
	return session and session.recipeID == recipe.uniqueID
end

local function snapshotItemState(item, snapshots)
	if (!item or snapshots[item.id]) then return end
	snapshots[item.id] = {
		item = item,
		currentlyStored = ix.thermo.GetStoredSubstanceID(item),
		currentVolume = ix.thermo.GetCurrentVolume(item),
		pressure = ix.thermo.GetCurrentPressure(item),
	}
end

local function rollbackSnapshots(snapshots)
	for _, snap in pairs(snapshots) do
		ix.thermo.ApplyFluidState(snap.item, {
			currentlyStored = snap.currentlyStored,
			currentVolume = snap.currentVolume,
			pressure = snap.pressure,
		})
	end
end

local function consumeFromContainers(inventory, recipe, substanceID, litersNeed, orderedIDs, snapshots)
	local left = math.max(tonumber(litersNeed) or 0, 0)
	for _, id in ipairs(orderedIDs or {}) do
		if (left <= 1e-6) then break end
		local item = getInventoryItemByID(inventory, id)
		if (!item or !ix.thermo.IsThermoContainer(item) or !inValidContainerList(recipe, item)) then continue end
		if (ix.thermo.GetStoredSubstanceID(item) != substanceID) then continue end
		local vol = ix.thermo.GetCurrentVolume(item)
		if (vol <= 1e-6) then continue end
		local take = math.min(left, vol)
		local remain = math.max(vol - take, 0)
		snapshotItemState(item, snapshots)
		local ok = ix.thermo.ApplyFluidState(item, {
			currentlyStored = (remain > 1e-6) and substanceID or nil,
			currentVolume = remain,
			pressure = ix.thermo.GetCurrentPressure(item),
		})
		if (ok == false) then return false end
		left = left - take
	end
	return left <= 1e-5
end

local function fillIntoContainers(inventory, recipe, substanceID, litersNeed, orderedIDs, snapshots)
	local left = math.max(tonumber(litersNeed) or 0, 0)
	for _, id in ipairs(orderedIDs or {}) do
		if (left <= 1e-6) then break end
		local item = getInventoryItemByID(inventory, id)
		if (!item or !ix.thermo.IsThermoContainer(item) or !inValidContainerList(recipe, item)) then continue end
		if (!ix.thermo.ItemCanStoreSubstance(item, substanceID)) then continue end
		local stored = ix.thermo.GetStoredSubstanceID(item)
		if (stored and stored != substanceID) then continue end
		local cap = ix.thermo.GetCapacityLiters(item)
		local vol = ix.thermo.GetCurrentVolume(item)
		local space = math.max(cap - vol, 0)
		if (space <= 1e-6) then continue end
		local give = math.min(left, space)
		snapshotItemState(item, snapshots)
		local ok = ix.thermo.ApplyFluidState(item, {
			currentlyStored = substanceID,
			currentVolume = vol + give,
			pressure = ix.thermo.GetCurrentPressure(item),
		})
		if (ok == false) then return false end
		left = left - give
	end
	return left <= 1e-5
end

function PLUGIN.craft.ExecuteFluidProtocolPlan(client, recipe, inventory)
	local steam = IsValid(client) and client:SteamID64() or nil
	local session = steam and PLUGIN.craft.fluidProtocolSessions[steam] or nil
	if (!session or session.recipeID != recipe.uniqueID) then return false, "@CraftConsumeFail" end
	PLUGIN.craft.fluidProtocolSessions[steam] = nil

	local snapshots = {}
	for _, step in ipairs(session.sourceSteps or {}) do
		if (!consumeFromContainers(inventory, recipe, step.substance, step.needLiters, step.containerIDs or {}, snapshots)) then
			rollbackSnapshots(snapshots)
			return false, "@CraftConsumeFail"
		end
	end
	for _, step in ipairs(session.fillSteps or {}) do
		if (!fillIntoContainers(inventory, recipe, step.substance, step.needLiters, step.containerIDs or {}, snapshots)) then
			rollbackSnapshots(snapshots)
			return false, "You do not have a way to store the produced liquid(s)!"
		end
	end
	return true
end

net.Receive("ixCraftFluidProtocolOpenRequest", function(_, client)
	local uniqueID = net.ReadString()
	local recipe = PLUGIN.craft.recipes[uniqueID]
	if (!recipe) then return end

	if (!(recipe.UsesFluidProtocol and recipe:UsesFluidProtocol())) then
		PLUGIN.craft.CraftRecipe(client, uniqueID)
		return
	end

	local canCraft, fail = recipe:OnCanCraft(client)
	if (!canCraft) then
		if (isstring(fail) and fail != "") then
			client:Notify(fail)
		else
			client:Notify("You cannot craft this yet.")
		end

		return
	end

	local payload, err = buildOpenPayload(client, recipe)
	if (!payload) then
		client:Notify(err or "@CraftConsumeFail")
		return
	end

	net.Start("ixCraftFluidProtocolOpen")
	net.WriteTable(payload)
	net.Send(client)
end)

net.Receive("ixCraftFluidProtocolSubmit", function(_, client)
	local submit = net.ReadTable() or {}
	local recipeID = tostring(submit.recipeID or "")
	local recipe = PLUGIN.craft.recipes[recipeID]
	if (!recipe or !(recipe.UsesFluidProtocol and recipe:UsesFluidProtocol())) then return end

	local payload, err = buildOpenPayload(client, recipe)
	if (!payload) then
		client:Notify(err or "@CraftConsumeFail")
		return
	end

	local char = client:GetCharacter()
	if (!char) then
		client:Notify("@CraftConsumeFail")
		return
	end
	local inv = char:GetInventory()

	local sourceSteps = {}
	local sourceStepByGroup = {}
	local fillOnly = (recipe.fluidFillOnly == true)
	local sourceOnly = (recipe.fluidSourceOnly == true)

	if (!fillOnly) then
	for _, group in ipairs(payload.sourceGroups or {}) do
		local gPlan = (submit.sources or {})[group.groupID] or {}
		local opt = pickOptionByID(group, gPlan.optionID)
		if (!opt) then client:Notify("@CraftConsumeFail") return end

		local ids = sanitizeContainerIDs(gPlan.containerIDs, group.maxContainers)
		if (#ids <= 0) then client:Notify("@CraftConsumeFail") return end

		local selectedAvail = selectedSourceVolume(inv, recipe, opt.substance, ids)
		local need = opt.needLiters
		if (opt.isWildcard) then
			need = selectedAvail * (tonumber(opt.starFactor) or 1)
		end

		local minSel = opt.minLiters or need

		if (!need or need <= 1e-6 or selectedAvail + 1e-6 < minSel) then
			client:Notify("@CraftConsumeFail")
			return
		end

		local step = {
			groupID = group.groupID,
			substance = opt.substance,
			needLiters = need,
			containerIDs = ids,
		}
		sourceSteps[#sourceSteps + 1] = step
		sourceStepByGroup[group.groupID] = step
	end
	end

	local fillSteps = {}
	if (!sourceOnly) then
	for _, group in ipairs(payload.resultGroups or {}) do
		local gPlan = (submit.fills or {})[group.groupID] or {}
		local opt = pickOptionByID(group, gPlan.optionID)
		if (!opt) then
			client:Notify("You do not have a way to store the produced liquid(s)!")
			return
		end

		local sourceKey = (isstring(opt.sourceGroup) and opt.sourceGroup != "") and opt.sourceGroup or ((payload.sourceGroups[1] and payload.sourceGroups[1].groupID) or nil)
		local sourceStep = sourceKey and sourceStepByGroup[sourceKey] or nil
		local base = sourceStep and sourceStep.needLiters or nil
		local need = opt.needLiters
		if (opt.isWildcard) then
			need = (tonumber(base) or 0) * (tonumber(opt.starFactor) or 1)
		end
		if (!need or need <= 1e-6) then
			client:Notify("You do not have a way to store the produced liquid(s)!")
			return
		end

		local ids
		if (payload.fillSourceWithProduct) then
			if (!sourceStep) then
				client:Notify("You do not have a way to store the produced liquid(s)!")
				return
			end
			ids = table.Copy(sourceStep.containerIDs or {})
			if (group.maxContainers and group.maxContainers > 0 and #ids > group.maxContainers) then
				while (#ids > group.maxContainers) do table.remove(ids) end
			end
		else
			ids = sanitizeContainerIDs(gPlan.containerIDs, group.maxContainers)
			if (#ids <= 0) then
				client:Notify("You do not have a way to store the produced liquid(s)!")
				return
			end
			local space = selectedFillSpace(inv, recipe, opt.substance, ids)
			if (space + 1e-6 < need) then
				client:Notify("You do not have a way to store the produced liquid(s)!")
				return
			end
		end

		fillSteps[#fillSteps + 1] = {
			groupID = group.groupID,
			substance = opt.substance,
			needLiters = need,
			containerIDs = ids,
		}
	end
	end

	PLUGIN.craft.fluidProtocolSessions[client:SteamID64()] = {
		recipeID = recipeID,
		sourceSteps = sourceSteps,
		fillSteps = fillSteps,
	}

	local success = PLUGIN.craft.CraftRecipe(client, recipeID)
	if (!success) then
		PLUGIN.craft.ClearFluidProtocolSession(client)
	end
end)
