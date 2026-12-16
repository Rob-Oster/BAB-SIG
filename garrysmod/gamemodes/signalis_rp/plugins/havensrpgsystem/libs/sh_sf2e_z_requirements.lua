-- Shared SF2e requirement gates + DC checks for world interactions
-- (Systems Toolkit, listening devices, item actions, etc).
--
-- Requirement table schema (all fields optional; empty / nil always passes):
--   skill      string   SF2e skill id ("computers", "crafting", ...)
--   perception bool     use Perception instead of a skill
--   lore       string   lore id
--   rank       number   min proficiency (rpg.RANK_*); gate only — never rolls
--   dc         number   if > 0, ResolveRequirementCheck rolls; Success+ only (degree >= 2)
--   feat       string   required feat id
--   feats      table    all of these feats (list or set)
--   anyFeat    table    at least one of these feats
--   item       string   inventory uniqueID required
--   items      table    all of these items
--   anyItem    table    at least one of these items
--   label      string   announce / failure label
--   mode       "advantage"|"disadvantage"|nil  RollCheck mode
--   anyOf      {req..}  OR — first matching child wins
--   allOf      {req..}  AND — every child must pass
--
-- MeetsRequirements ignores `dc` (menus / tooltips / OnCanRun).
-- ResolveRequirementCheck enforces gates, then rolls when `dc` > 0.

local rpg = ix.haven.rpg

--- Degree threshold for "success or higher" on requirement DCs.
rpg.REQUIREMENT_SUCCESS_DEGREE = 2

local function isReqTable(req)
	return istable(req) and next(req) != nil
end

local function eachId(container, fn)
	if (!istable(container)) then
		return true
	end

	if (container[1] != nil) then
		for _, id in ipairs(container) do
			if (fn(id) == false) then
				return false
			end
		end

		return true
	end

	for id, on in pairs(container) do
		if (on and fn(id) == false) then
			return false
		end
	end

	return true
end

local function anyId(container, fn)
	if (!istable(container)) then
		return false
	end

	local found = false

	eachId(container, function(id)
		if (fn(id)) then
			found = true
			return false
		end
	end)

	return found
end

function rpg.CharacterHasItem(character, uniqueID)
	if (!character or !isstring(uniqueID) or uniqueID == "") then
		return false
	end

	local inventory = character.GetInventory and character:GetInventory() or nil

	if (!inventory or !inventory.GetItemsByUniqueID) then
		return false
	end

	local items = inventory:GetItemsByUniqueID(uniqueID)

	return items and next(items) != nil
end

function rpg.GetRequirementProficiency(character, req)
	if (!character or !istable(req)) then
		return nil
	end

	if (req.perception) then
		return rpg.GetPerceptionRank(character)
	end

	if (isstring(req.lore) and req.lore != "") then
		return rpg.GetLoreRank(character, req.lore)
	end

	if (isstring(req.skill) and req.skill != "") then
		return rpg.GetSkillRank(character, req.skill)
	end

	return nil
end

function rpg.GetRequirementModifier(character, req)
	if (!character or !istable(req)) then
		return 0
	end

	if (req.perception) then
		return rpg.GetPerceptionModifier(character) or 0
	end

	if (isstring(req.lore) and req.lore != "") then
		return rpg.GetLoreModifier(character, req.lore) or 0
	end

	if (isstring(req.skill) and req.skill != "") then
		return rpg.GetSkillModifier(character, req.skill) or 0
	end

	return 0
end

function rpg.GetRequirementLabel(req)
	if (!istable(req)) then
		return "check"
	end

	if (isstring(req.label) and req.label != "") then
		return req.label
	end

	if (req.perception) then
		return "Perception"
	end

	if (isstring(req.lore) and req.lore != "") then
		local def = rpg.lores and rpg.lores.list and rpg.lores.list[req.lore]
		return (def and def.name) or req.lore
	end

	if (isstring(req.skill) and req.skill != "") then
		local def = rpg.skills and rpg.skills.list and rpg.skills.list[req.skill]
		return (def and def.name) or req.skill
	end

	return "check"
end

local function proficiencyName(req)
	if (req.perception) then
		return "Perception"
	end

	if (isstring(req.lore) and req.lore != "") then
		local def = rpg.lores and rpg.lores.list and rpg.lores.list[req.lore]
		return (def and def.name) or req.lore
	end

	if (isstring(req.skill) and req.skill != "") then
		local def = rpg.skills and rpg.skills.list and rpg.skills.list[req.skill]
		return (def and def.name) or req.skill
	end

	return "proficiency"
end

local function featDisplayName(featId)
	local feat = rpg.feats and rpg.feats.list and rpg.feats.list[featId]
	return (feat and feat.name) or tostring(featId)
end

--- Gate-only check. Ignores `dc` (use ResolveRequirementCheck to roll).
-- @return boolean ok, string|nil err
function rpg.MeetsRequirements(character, req)
	if (!isReqTable(req)) then
		return true
	end

	if (!character) then
		return false, "No character."
	end

	if (istable(req.allOf)) then
		for _, child in ipairs(req.allOf) do
			local ok, err = rpg.MeetsRequirements(character, child)

			if (!ok) then
				return false, err
			end
		end
	end

	if (istable(req.anyOf) and #req.anyOf > 0) then
		local lastErr = "Requirements not met."

		for _, child in ipairs(req.anyOf) do
			local ok, err = rpg.MeetsRequirements(character, child)

			if (ok) then
				lastErr = nil
				break
			end

			lastErr = err or lastErr
		end

		if (lastErr) then
			return false, lastErr
		end
	end

	local needRank = math.floor(tonumber(req.rank) or 0)

	if (needRank > rpg.RANK_UNTRAINED) then
		local have = rpg.GetRequirementProficiency(character, req)

		if (have == nil) then
			return false, "Invalid proficiency requirement."
		end

		if (have < needRank) then
			local rankName = (rpg.RANK_NAMES and rpg.RANK_NAMES[needRank]) or tostring(needRank)
			return false, "Requires " .. rankName .. " " .. proficiencyName(req) .. "."
		end
	end

	if (isstring(req.feat) and req.feat != "") then
		if (!rpg.HasFeat(character, req.feat)) then
			return false, "Requires feat: " .. featDisplayName(req.feat) .. "."
		end
	end

	if (istable(req.feats)) then
		local missing = nil

		eachId(req.feats, function(featId)
			if (!rpg.HasFeat(character, featId)) then
				missing = featId
				return false
			end
		end)

		if (missing) then
			return false, "Requires feat: " .. featDisplayName(missing) .. "."
		end
	end

	if (istable(req.anyFeat) and next(req.anyFeat) != nil) then
		if (!anyId(req.anyFeat, function(featId)
			return rpg.HasFeat(character, featId)
		end)) then
			return false, "Missing a required feat."
		end
	end

	if (isstring(req.item) and req.item != "") then
		if (!rpg.CharacterHasItem(character, req.item)) then
			return false, "Requires item: " .. req.item .. "."
		end
	end

	if (istable(req.items)) then
		local missing = nil

		eachId(req.items, function(uniqueID)
			if (!rpg.CharacterHasItem(character, uniqueID)) then
				missing = uniqueID
				return false
			end
		end)

		if (missing) then
			return false, "Requires item: " .. missing .. "."
		end
	end

	if (istable(req.anyItem) and next(req.anyItem) != nil) then
		if (!anyId(req.anyItem, function(uniqueID)
			return rpg.CharacterHasItem(character, uniqueID)
		end)) then
			return false, "Missing a required item."
		end
	end

	return true
end

local function resolveLeafCheck(character, req, opts)
	opts = opts or {}
	local dc = math.floor(tonumber(req.dc) or 0)
	local label = rpg.GetRequirementLabel(req)

	if (dc <= 0) then
		return true, {
			degree = rpg.REQUIREMENT_SUCCESS_DEGREE,
			roll = 0,
			total = 0,
			dc = 0,
			label = label,
			rolled = false
		}
	end

	local mod = rpg.GetRequirementModifier(character, req)
	local roll, total = rpg.RollCheck(character, mod, req.mode)
	local degree = rpg.DegreeOfSuccess(roll, total, dc)

	if (!opts.silent and rpg.AnnounceCheckResult) then
		rpg.AnnounceCheckResult(character, label, roll, total, dc, degree)
	end

	local info = {
		degree = degree,
		roll = roll,
		total = total,
		dc = dc,
		label = label,
		rolled = true
	}

	if (degree < rpg.REQUIREMENT_SUCCESS_DEGREE) then
		info.err = "Check failed (" .. label .. ")."
		return false, info
	end

	return true, info
end

--- Gates first (no roll on gate failure). If `dc` > 0, rolls and requires Success+.
-- For `anyOf`, tries each child that passes gates until one resolves successfully.
-- @return boolean ok, table info
function rpg.ResolveRequirementCheck(character, req, opts)
	opts = opts or {}

	if (!isReqTable(req)) then
		return true, {
			degree = rpg.REQUIREMENT_SUCCESS_DEGREE,
			roll = 0,
			total = 0,
			dc = 0,
			rolled = false
		}
	end

	if (!character) then
		return false, {err = "No character.", rolled = false}
	end

	if (istable(req.allOf) and #req.allOf > 0) then
		local lastInfo = nil

		for _, child in ipairs(req.allOf) do
			local ok, info = rpg.ResolveRequirementCheck(character, child, opts)

			if (!ok) then
				return false, info
			end

			lastInfo = info
		end

		-- Root may still carry its own dc after children pass.
		local okGate, err = rpg.MeetsRequirements(character, {
			skill = req.skill,
			perception = req.perception,
			lore = req.lore,
			rank = req.rank,
			feat = req.feat,
			feats = req.feats,
			anyFeat = req.anyFeat,
			item = req.item,
			items = req.items,
			anyItem = req.anyItem
		})

		if (!okGate) then
			return false, {err = err, rolled = false}
		end

		if (math.floor(tonumber(req.dc) or 0) > 0) then
			return resolveLeafCheck(character, req, opts)
		end

		return true, lastInfo or {
			degree = rpg.REQUIREMENT_SUCCESS_DEGREE,
			roll = 0,
			total = 0,
			dc = 0,
			rolled = false
		}
	end

	if (istable(req.anyOf) and #req.anyOf > 0) then
		local lastInfo = {err = "Requirements not met.", rolled = false}

		for _, child in ipairs(req.anyOf) do
			local okGate, err = rpg.MeetsRequirements(character, child)

			if (okGate) then
				local ok, info = rpg.ResolveRequirementCheck(character, child, opts)

				if (ok) then
					return true, info
				end

				lastInfo = info or lastInfo
			else
				lastInfo = {err = err, rolled = false}
			end
		end

		return false, lastInfo
	end

	local okGate, err = rpg.MeetsRequirements(character, req)

	if (!okGate) then
		return false, {err = err, rolled = false}
	end

	return resolveLeafCheck(character, req, opts)
end

--- Map old flat subskill totals onto SF2e proficiency ranks (provisional migration bands).
-- 0 → Untrained, 1–10 → Trained, 11–20 → Expert, 21–30 → Master, 31+ → Legendary
function rpg.LegacyFlatToRank(flat)
	flat = math.floor(tonumber(flat) or 0)

	if (flat <= 0) then
		return rpg.RANK_UNTRAINED
	end

	if (flat <= 10) then
		return rpg.RANK_TRAINED
	end

	if (flat <= 20) then
		return rpg.RANK_EXPERT
	end

	if (flat <= 30) then
		return rpg.RANK_MASTER
	end

	return rpg.RANK_LEGENDARY
end

--- Map old flat totals onto a check DC (same curve as craft recipe migration).
function rpg.LegacyFlatToDC(flat)
	flat = math.floor(tonumber(flat) or 0)
	return math.Clamp(10 + math.floor((flat + 1) / 2), 10, 30)
end

--- Build a requirement table from a legacy flat score.
-- opts: skill / perception / lore / flat / useDC / feat / feats / anyFeat / item / items / label / mode
function rpg.RequirementFromLegacyFlat(opts)
	opts = opts or {}
	local flat = math.floor(tonumber(opts.flat) or 0)
	local req = {
		skill = opts.skill,
		perception = opts.perception and true or nil,
		lore = opts.lore,
		rank = rpg.LegacyFlatToRank(flat),
		feat = opts.feat,
		feats = opts.feats,
		anyFeat = opts.anyFeat,
		item = opts.item,
		items = opts.items,
		anyItem = opts.anyItem,
		label = opts.label,
		mode = opts.mode
	}

	if (opts.useDC) then
		req.dc = rpg.LegacyFlatToDC(flat)
	end

	if (req.rank <= rpg.RANK_UNTRAINED) then
		req.rank = nil
	end

	return req
end
