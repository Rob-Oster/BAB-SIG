local rpg = ix.haven.rpg

--- Base language pool from config, plus `languagePointsBonus` on the given feat ids.
-- Used by chargen / level-up drafts before feats are written to the character.
-- @realm shared
function rpg.GetLanguagePointPoolForFeatIds(featIds)
	local pool = math.max(0, math.floor(tonumber(ix.config.Get("havenRpgCreationPointsLanguage", 300)) or 300))

	for _, featId in ipairs(istable(featIds) and featIds or {}) do
		if (rpg.NormalizeFeatId) then
			featId = rpg.NormalizeFeatId(featId) or featId
		end

		local feat = rpg.feats and rpg.feats.list and rpg.feats.list[featId]

		if (feat) then
			pool = pool + math.max(0, math.floor(tonumber(feat.languagePointsBonus) or 0))
		end
	end

	return math.max(0, math.floor(pool))
end

--- Sanitize uid -> floor% map (0-100). Missing / invalid entries dropped.
-- @realm shared
function rpg.SanitizeLanguageAdminFloorMap(raw)
	local out = {}

	if (!istable(raw)) then
		return out
	end

	if (rpg.RefreshLanguageListFromHavensLanguages) then
		rpg.RefreshLanguageListFromHavensLanguages()
	end

	local known = ix.languages and ix.languages.GetAll and ix.languages:GetAll() or {}

	for uid, val in pairs(raw) do
		if (isstring(uid) and uid != "" and known[uid]) then
			local pct = tonumber(val)

			if (pct != nil) then
				pct = math.Clamp(math.floor(pct), 0, 100)
				out[uid] = pct
			end
		end
	end

	return out
end

--- Staff-locked fluency floors (uid -> 0-100).
-- @realm shared
function rpg.GetLanguageAdminFloorMap(character)
	if (!character) then
		return {}
	end

	return rpg.SanitizeLanguageAdminFloorMap(character:GetData(rpg.DATA_LANGUAGE_ADMIN_FLOORS))
end

--- Admin floor for one language (0 if none).
-- @realm shared
function rpg.GetLanguageAdminFloor(character, uid)
	uid = tostring(uid or "")

	if (uid == "" or !character) then
		return 0
	end

	local floors = rpg.GetLanguageAdminFloorMap(character)

	return math.max(0, math.floor(tonumber(floors[uid]) or 0))
end

--- Persist the full admin floor map (nil / empty clears).
-- @realm server
function rpg.SetLanguageAdminFloorMap(character, floors)
	if (!SERVER or !character) then
		return
	end

	floors = rpg.SanitizeLanguageAdminFloorMap(floors)

	if (next(floors) == nil) then
		character:SetData(rpg.DATA_LANGUAGE_ADMIN_FLOORS, nil)
	else
		character:SetData(rpg.DATA_LANGUAGE_ADMIN_FLOORS, floors)
	end
end

--- Set or clear one language's admin floor. `pct` nil / < 0 clears.
-- @realm server
function rpg.SetLanguageAdminFloor(character, uid, pct)
	if (!SERVER or !character) then
		return
	end

	uid = tostring(uid or ""):Trim()

	if (uid == "") then
		return
	end

	local floors = rpg.GetLanguageAdminFloorMap(character)

	if (pct == nil or tonumber(pct) == nil or tonumber(pct) < 0) then
		floors[uid] = nil
	else
		floors[uid] = math.Clamp(math.floor(tonumber(pct) or 0), 0, 100)
	end

	rpg.SetLanguageAdminFloorMap(character, floors)
end

--- After /langmenu: lock the fluency staff just wrote as an admin floor (or clear on wipe).
-- @realm server
function rpg.SyncLanguageAdminFloorFromLangMenu(character, uid, pctOrClear)
	if (!SERVER or !character) then
		return
	end

	uid = tostring(uid or ""):Trim()

	if (uid == "") then
		return
	end

	local pct = tonumber(pctOrClear)

	if (pct == nil or pct < 0) then
		rpg.SetLanguageAdminFloor(character, uid, nil)
	else
		rpg.SetLanguageAdminFloor(character, uid, math.Clamp(math.floor(pct), 0, 100))
	end

	-- Mark floors as staff-granted so the legacy cleanup doesn't strip them.
	character:SetData(rpg.DATA_LANGUAGE_FLOORS_EXPLICIT, true)
end

--- Retire legacy language data. Old characters were blanket-floored by an
--- earlier migration (every fluency entry became an admin floor). Drop floor
--- entries that exactly match current fluency — the migration signature —
--- while keeping floors that differ or cover unallocated languages (those can
--- only come from an explicit /langmenu grant). Once any explicit floor is
--- seen the character is marked and never cleaned again.
-- @realm server
function rpg.MigrateLanguagePoolGrantToAdminFloors(character)
	if (!SERVER or !character) then
		return false
	end

	local changed = false

	if (character:GetData(rpg.DATA_LANGUAGE_FLOORS_EXPLICIT) != true) then
		local fluency = (character.GetLanguageFluencyMap and character:GetLanguageFluencyMap()) or {}
		local floors = rpg.GetLanguageAdminFloorMap(character)

		for uid, floorPct in pairs(floors) do
			local f = fluency[uid]

			if (f ~= nil and math.floor(tonumber(f) or -1) == floorPct) then
				-- Blanket-migration signature: floor == fluency. Not staff-set —
				-- unless it is the mandatory server default language floor.
				local srvDefault = tostring(ix.config.Get("languagesServerDefault", "") or ""):Trim()

				if (uid != srvDefault or ix.config.Get("languagesAllowNoLanguage", true) != false) then
					floors[uid] = nil
					changed = true
				end
			elseif (f == nil) then
				-- Floor on a language with no fluency can only be an explicit grant.
				character:SetData(rpg.DATA_LANGUAGE_FLOORS_EXPLICIT, true)
			end
		end

		if (changed) then
			rpg.SetLanguageAdminFloorMap(character, floors)
		end
	end

	if (math.max(0, math.floor(tonumber(character:GetData(rpg.DATA_LANGUAGE_POOL_GRANT, 0)) or 0)) > 0) then
		character:SetData(rpg.DATA_LANGUAGE_POOL_GRANT, nil)
		changed = true
	end

	return changed
end

--- Draft / live pool from feat list + INT/WIS/CHA attribute boost bonuses.
--- Pass `draft` during chargen/level-up so boosts allocated this session count immediately.
-- @realm shared
function rpg.GetLanguagePointPoolForDraft(character, featIds, draft)
	local pool = rpg.GetLanguagePointPoolForFeatIds(featIds)

	if (istable(draft) and rpg.GetAttributeChoiceBonusesFromDraft) then
		pool = pool + (rpg.GetAttributeChoiceBonusesFromDraft(draft).languagePoints or 0)
	elseif (character and rpg.BuildDraftFromCharacter and rpg.GetAttributeChoiceBonusesFromDraft) then
		local snap = rpg.BuildDraftFromCharacter(character)

		if (istable(snap)) then
			pool = pool + (rpg.GetAttributeChoiceBonusesFromDraft(snap).languagePoints or 0)
		end
	end

	return math.max(0, math.floor(pool))
end

--- Base language pool from config plus linguist feat bonuses and INT/WIS/CHA boosts.
-- @realm shared
function rpg.GetLanguagePointPool(character)
	return rpg.GetLanguagePointPoolForDraft(character, character and rpg.GetFeatList and rpg.GetFeatList(character) or nil)
end

--- Pool points spent for one language at cost tier T.
-- Chargen maps UI fluency 0-100 -> tier = fluency + 1 (tier 1 = recognized @ 15 pts, tier 101 = 100% fluency).
-- Recognition (tier 1): 15. Next 30 tiers: 2 each. Remainder to tier 101: 1 each.
-- @realm shared
function rpg.LanguageCumulativeCost(rating)
	rating = math.Clamp(math.floor(tonumber(rating) or 0), 0, 101)

	if (rating <= 0) then
		return 0
	end

	local cost = 15

	if (rating == 1) then
		return cost
	end

	local extra = rating - 1
	local chunk = math.min(extra, 30)

	cost = cost + chunk * 2

	if (extra > 30) then
		cost = cost + (extra - 30)
	end

	return cost
end

--- Cost of fluency above an admin floor (forced fluency is free; 0% with no floor still costs recognition).
-- @realm shared
function rpg.LanguagePoolCostAboveFloor(uiPercent, floorPercent)
	local ui = math.Clamp(math.floor(tonumber(uiPercent) or 0), 0, 100)
	local floorUi = math.Clamp(math.floor(tonumber(floorPercent) or 0), 0, 100)

	local uiCost = rpg.LanguageCumulativeCost(ui + 1)
	local grantedCost = (floorUi > 0) and rpg.LanguageCumulativeCost(floorUi + 1) or rpg.LanguageCumulativeCost(0)

	return math.max(0, uiCost - grantedCost)
end

--- Raw pool cost ignoring admin floors (migration / diagnostics).
-- @realm shared
function rpg.LanguagePoolCostTotalRaw(ratings)
	if (!istable(ratings)) then
		return 0
	end

	local total = 0

	for _, r in pairs(ratings) do
		if (r == nil) then
			continue
		end

		local ui = math.Clamp(math.floor(tonumber(r) or 0), 0, 100)
		total = total + rpg.LanguageCumulativeCost(ui + 1)
	end

	return total
end

--- Total pool spent for fluency map; admin floors do not count.
-- @realm shared
-- @tparam table ratings languageId -> UI fluency
-- @tparam[opt] table floors languageId -> admin floor%
function rpg.LanguagePoolCostTotal(ratings, floors)
	if (!istable(ratings)) then
		return 0
	end

	floors = istable(floors) and floors or {}
	local total = 0

	for uid, r in pairs(ratings) do
		if (r == nil) then
			continue
		end

		total = total + rpg.LanguagePoolCostAboveFloor(r, floors[uid] or 0)
	end

	return total
end

--- Clamp an allocation map so nothing falls below admin floors.
-- @realm shared
function rpg.ClampLanguageAllocToAdminFloors(allocation, floors)
	allocation = istable(allocation) and allocation or {}
	floors = istable(floors) and floors or {}
	local out = {}

	for uid, pct in pairs(allocation) do
		if (pct != nil) then
			out[uid] = math.Clamp(math.floor(tonumber(pct) or 0), 0, 100)
		end
	end

	for uid, floorPct in pairs(floors) do
		floorPct = math.Clamp(math.floor(tonumber(floorPct) or 0), 0, 100)
		out[uid] = math.max(math.floor(tonumber(out[uid]) or 0), floorPct)
	end

	return out
end

--- Points spent on the character's current fluency map (above admin floors).
-- @realm shared
function rpg.GetLanguagePointsSpent(character)
	if (!character or !character.GetLanguageFluencyMap) then
		return 0
	end

	return rpg.LanguagePoolCostTotal(
		character:GetLanguageFluencyMap() or {},
		rpg.GetLanguageAdminFloorMap(character)
	)
end

--- Unspent language pool (feats / config growth above player-paid allocation).
-- @realm shared
function rpg.GetUnspentLanguagePoints(character)
	return math.max(0, rpg.GetLanguagePointPool(character) - rpg.GetLanguagePointsSpent(character))
end

--- Live `ix.languages` def for a uid, else the Haven list fallback.
-- @realm shared
function rpg.ResolveLanguageDef(uid, fallbackDef)
	if (ix.languages and ix.languages.GetAll) then
		local all = ix.languages:GetAll()

		if (istable(all) and istable(all[uid])) then
			return all[uid]
		end
	end

	return fallbackDef
end

--- Category key used by langmenu / Character → Languages / Help → Languages.
-- @realm shared
function rpg.ResolveLanguageCategoryKey(uid, fallbackDef)
	local def = rpg.ResolveLanguageDef(uid, fallbackDef)

	if (istable(def) and isstring(def.category) and def.category != "") then
		return def.category
	end

	if (istable(fallbackDef) and isstring(fallbackDef.category) and fallbackDef.category != "") then
		return fallbackDef.category
	end

	return ""
end

--- Sort category groups the same way as langmenu and Languages Help.
-- @realm shared
function rpg.SortLanguageCategoryGroups(groups)
	if (!istable(groups)) then
		return groups
	end

	table.sort(groups, function(a, b)
		local pa = (ix.langtables and ix.langtables.HelpCategorySortRank) and ix.langtables.HelpCategorySortRank(a.ck or "") or nil
		local pb = (ix.langtables and ix.langtables.HelpCategorySortRank) and ix.langtables.HelpCategorySortRank(b.ck or "") or nil

		if (pa != nil and pb != nil and pa != pb) then
			return pa < pb
		end

		if (pa != nil and pb == nil) then
			return true
		end

		if (pa == nil and pb != nil) then
			return false
		end

		return string.lower(tostring(a.name or a.ck or "")) < string.lower(tostring(b.name or b.ck or ""))
	end)

	return groups
end

--- Group every registered language by `LANGUAGE.category`.
-- @realm shared
-- @tparam[opt] table opts `{ includeHidden = bool, keepUid = function(uid, def, langDef) }`
-- @treturn table `{ { ck, name, entries = { { uid, def, langDef } } } }`
function rpg.BuildLanguageCategoryGroups(opts)
	opts = istable(opts) and opts or {}
	local includeHidden = opts.includeHidden == true
	local keepUid = opts.keepUid
	local grouped = {}

	if (rpg.RefreshLanguageListFromHavensLanguages) then
		rpg.RefreshLanguageListFromHavensLanguages()
	end

	for uid, def in pairs(rpg.languages.list or {}) do
		local langDef = rpg.ResolveLanguageDef(uid, def)

		if (isfunction(keepUid)) then
			if (!keepUid(uid, def, langDef)) then
				continue
			end
		elseif (istable(langDef) and langDef.isHidden and !includeHidden) then
			continue
		end

		local ck = rpg.ResolveLanguageCategoryKey(uid, def)
		grouped[ck] = grouped[ck] or {}
		grouped[ck][#grouped[ck] + 1] = {
			uid = uid,
			def = def,
			langDef = langDef,
		}
	end

	local groups = {}

	for ck, entries in pairs(grouped) do
		table.sort(entries, function(a, b)
			local an = string.lower(tostring((a.def and a.def.name) or a.uid or ""))
			local bn = string.lower(tostring((b.def and b.def.name) or b.uid or ""))

			return an < bn
		end)

		local displayName = ck

		if (displayName == "") then
			displayName = (CLIENT and L and L("languagesUncategorized")) or "Uncategorized"
		end

		groups[#groups + 1] = {
			ck = ck,
			name = displayName,
			entries = entries,
		}
	end

	return rpg.SortLanguageCategoryGroups(groups)
end
