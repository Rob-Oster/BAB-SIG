-- SF2e equipment grades (improvements) mapped onto Haven Itemforge qualities.
-- Works with or without Itemforge: items may set sfGrade / quality / data.quality.

local rpg = ix.haven.rpg

--- Equipment grade ladder. Internal ids stay SF2e-shaped for math;
--- `name` is the Haven quality label shown in UI.
rpg.SF_GRADES = {
	commercial = {
		id = "commercial",
		name = "Commercial",
		rank = 0,
		level = 0,
		weapon = {damageDice = 1, tracking = 0, upgrades = 0},
		armor = {acBonus = 0, resilient = 0, upgrades = 0}
	},
	tactical = {
		id = "tactical",
		name = "Decent",
		rank = 1,
		level = 2,
		weapon = {damageDice = 1, tracking = 1, upgrades = 0},
		armor = {acBonus = 1, resilient = 0, upgrades = 1, armorLevel = 5}
	},
	advanced = {
		id = "advanced",
		name = "High Quality",
		rank = 2,
		level = 4,
		weapon = {damageDice = 2, tracking = 1, upgrades = 1},
		armor = {acBonus = 1, resilient = 1, upgrades = 1, armorLevel = 8}
	},
	superior = {
		id = "superior",
		name = "Exceptional",
		rank = 3,
		level = 10,
		weapon = {damageDice = 2, tracking = 2, upgrades = 1},
		armor = {acBonus = 2, resilient = 1, upgrades = 2, armorLevel = 11}
	},
	elite = {
		id = "elite",
		name = "Masterwork",
		rank = 4,
		level = 12,
		weapon = {damageDice = 3, tracking = 2, upgrades = 2},
		armor = {acBonus = 2, resilient = 2, upgrades = 2, armorLevel = 14}
	},
	ultimate = {
		id = "ultimate",
		name = "Legendary",
		rank = 5,
		level = 16,
		weapon = {damageDice = 3, tracking = 3, upgrades = 2},
		armor = {acBonus = 3, resilient = 2, upgrades = 3, armorLevel = 18}
	},
	paragon = {
		id = "paragon",
		name = "Artifact",
		rank = 6,
		level = 19,
		weapon = {damageDice = 4, tracking = 3, upgrades = 3},
		armor = {acBonus = 3, resilient = 3, upgrades = 3, armorLevel = 20}
	}
}

--- Below-commercial condition grades (haven quality ladder).
rpg.SF_GRADES.ruined = {
	id = "ruined",
	name = "Ruined",
	rank = -3,
	level = 0,
	weapon = {damageDice = 1, tracking = -2, upgrades = 0},
	armor = {acBonus = -2, resilient = 0, upgrades = 0}
}

rpg.SF_GRADES.damaged = {
	id = "damaged",
	name = "Damaged",
	rank = -2,
	level = 0,
	weapon = {damageDice = 1, tracking = -1, upgrades = 0},
	armor = {acBonus = -1, resilient = 0, upgrades = 0}
}

rpg.SF_GRADES.worn = {
	id = "worn",
	name = "Worn",
	rank = -1,
	level = 0,
	weapon = {damageDice = 1, tracking = 0, upgrades = 0},
	armor = {acBonus = 0, resilient = 0, upgrades = 0}
}

--- Itemforge quality id → SF grade id.
--- nil / missing quality ⇒ commercial.
rpg.QUALITY_TO_GRADE = {
	-- Negative / worn condition
	Broken = "ruined",
	broken = "ruined",
	Ruined = "ruined",
	ruined = "ruined",
	Damaged = "damaged",
	damaged = "damaged",
	Worn = "worn",
	worn = "worn",

	-- Commercial (explicit)
	commercial = "commercial",
	Commercial = "commercial",

	-- Haven ladder → SF grades
	decentquality = "tactical",
	Decent = "tactical",
	decent = "tactical",
	Quality = "tactical", -- legacy name for Decent

	highquality = "advanced",
	HighQuality = "advanced",

	Exceptional = "superior",
	exceptional = "superior",

	Mastercrafted = "elite",
	mastercrafted = "elite",
	Masterwork = "elite",
	masterwork = "elite",

	Legendary = "ultimate",
	legendary = "ultimate",

	Artifact = "paragon",
	artifact = "paragon"
}

--- Ordered forge quality ladder for registration (worst → best).
rpg.SF_QUALITY_LADDER = {
	{
		id = "Broken",
		name = "Ruined",
		sfGrade = "ruined",
		tooltipColor = {180, 90, 90},
		backgroundColor = {40, 16, 16, 180},
		color = {180, 90, 90}
	},
	{
		id = "Damaged",
		name = "Damaged",
		sfGrade = "damaged",
		tooltipColor = {200, 130, 90},
		backgroundColor = {42, 24, 12, 180},
		color = {200, 130, 90}
	},
	{
		id = "Worn",
		name = "Worn",
		sfGrade = "worn",
		tooltipColor = {180, 160, 120},
		backgroundColor = {36, 32, 20, 180},
		color = {180, 160, 120}
	},
	-- nil quality = Commercial (not registered as a row)
	{
		id = "decentquality",
		name = "Decent",
		sfGrade = "tactical",
		tooltipColor = {160, 190, 210},
		backgroundColor = {20, 32, 42, 180},
		color = {160, 190, 210}
	},
	{
		id = "highquality",
		name = "High Quality",
		sfGrade = "advanced",
		tooltipColor = {120, 190, 160},
		backgroundColor = {16, 36, 28, 180},
		color = {120, 190, 160}
	},
	{
		id = "Exceptional",
		name = "Exceptional",
		sfGrade = "superior",
		tooltipColor = {140, 160, 230},
		backgroundColor = {20, 24, 48, 180},
		color = {140, 160, 230}
	},
	{
		id = "Mastercrafted",
		name = "Masterwork",
		sfGrade = "elite",
		tooltipColor = {210, 170, 90},
		backgroundColor = {42, 32, 12, 180},
		color = {210, 170, 90}
	},
	{
		id = "Legendary",
		name = "Legendary",
		sfGrade = "ultimate",
		tooltipColor = {220, 120, 200},
		backgroundColor = {40, 16, 36, 180},
		color = {220, 120, 200}
	},
	{
		id = "Artifact",
		name = "Artifact",
		sfGrade = "paragon",
		tooltipColor = {240, 210, 120},
		backgroundColor = {48, 36, 10, 200},
		color = {240, 210, 120}
	}
}

local function toColorTable(c)
	if (istable(c) and c.r) then
		return {c.r, c.g, c.b, c.a or 255}
	end

	return c
end

--- Upsert the SF2e quality ladder into Itemforge memory (one Persist after forge KV is ready).
--- Calling SaveQuality per-row during boot flooded console with PersistKVKey skips and raced the async KV load.
function rpg.RegisterSf2eItemforgeQualities()
	if (!ix.itemforge) then
		return false
	end

	local function applyLadderToMemory()
		ix.itemforge.qualities = ix.itemforge.qualities or {}

		for _, entry in ipairs(rpg.SF_QUALITY_LADDER) do
			local prev = ix.itemforge.GetQuality and ix.itemforge.GetQuality(entry.id) or nil
			local payload = {
				id = entry.id,
				name = entry.name,
				sfGrade = entry.sfGrade,
				color = entry.color,
				tooltipColor = entry.tooltipColor,
				backgroundColor = entry.backgroundColor,
				createdBy = (prev and prev.createdBy) or "havensrpgsystem",
				createdByName = (prev and prev.createdByName) or "Haven RPG"
			}

			-- Preserve custom colors if an admin already recolored, but always fix name + sfGrade.
			if (prev) then
				if (prev.color) then payload.color = toColorTable(prev.color) end
				if (prev.tooltipColor) then payload.tooltipColor = toColorTable(prev.tooltipColor) end
				if (prev.backgroundColor) then payload.backgroundColor = toColorTable(prev.backgroundColor) end
				payload.name = entry.name
				payload.sfGrade = entry.sfGrade
				payload.color = payload.color or entry.color
				payload.tooltipColor = payload.tooltipColor or entry.tooltipColor
				payload.backgroundColor = payload.backgroundColor or entry.backgroundColor
			end

			ix.itemforge.qualities[tostring(payload.id)] = payload
		end
	end

	local function finishPersistAndSync()
		applyLadderToMemory()

		if (SERVER and ix.itemforge._forgeKvLoadOk == true and ix.itemforge.SaveQualities) then
			ix.itemforge.SaveQualities()
		end

		if (SERVER and ix.itemforge.SyncQualitiesToClients) then
			ix.itemforge.SyncQualitiesToClients()
		end
	end

	-- Forge KV loads async on MySQL; wait so we do not PersistQualities before _forgeKvLoadOk.
	if (SERVER and ix.itemforge._forgeKvLoadOk != true) then
		applyLadderToMemory()

		hook.Add("ItemForgeKVHydrated", "havenRpgSf2eQualities", function()
			hook.Remove("ItemForgeKVHydrated", "havenRpgSf2eQualities")
			finishPersistAndSync()
		end)

		return true
	end

	finishPersistAndSync()

	return true
end

function rpg.GetGradeDef(gradeId)
	if (!gradeId or gradeId == "") then
		return rpg.SF_GRADES.commercial
	end

	return rpg.SF_GRADES[tostring(gradeId)] or rpg.SF_GRADES.commercial
end

--- Resolve Itemforge / item quality id (nil means commercial).
function rpg.GetItemQualityId(item)
	if (!istable(item)) then
		return nil
	end

	if (ix.itemforge and ix.itemforge.ResolveInstanceQualityId) then
		local q = ix.itemforge.ResolveInstanceQualityId(item)

		if (q and q != "") then
			return tostring(q)
		end
	end

	if (item.GetData and isfunction(item.GetData)) then
		local q = item:GetData("quality", nil)

		if (q and q != "") then
			return tostring(q)
		end
	end

	if (item.quality and item.quality != "") then
		return tostring(item.quality)
	end

	if (item.sfGrade and item.sfGrade != "") then
		-- Direct grade on item (no Itemforge quality).
		return nil
	end

	return nil
end

function rpg.GetItemGradeId(item)
	if (!istable(item)) then
		return "commercial"
	end

	if (item.sfGrade and rpg.SF_GRADES[tostring(item.sfGrade)]) then
		return tostring(item.sfGrade)
	end

	local qualityId = rpg.GetItemQualityId(item)

	if (qualityId) then
		-- Prefer sfGrade field on the quality definition when present.
		if (ix.itemforge and ix.itemforge.GetQuality) then
			local q = ix.itemforge.GetQuality(qualityId)

			if (q and q.sfGrade and rpg.SF_GRADES[tostring(q.sfGrade)]) then
				return tostring(q.sfGrade)
			end
		end

		local mapped = rpg.QUALITY_TO_GRADE[qualityId]

		if (mapped) then
			return mapped
		end

		-- Case-insensitive fallback.
		mapped = rpg.QUALITY_TO_GRADE[string.lower(qualityId)]

		if (mapped) then
			return mapped
		end
	end

	return "commercial"
end

function rpg.GetItemGradeDef(item)
	return rpg.GetGradeDef(rpg.GetItemGradeId(item))
end

--- Prefer Haven quality labels (Decent, Masterwork, …) over SF2e grade words.
function rpg.GetItemGradeDisplayName(item)
	local qualityId = rpg.GetItemQualityId(item)

	if (qualityId and ix.itemforge and ix.itemforge.GetQuality) then
		local q = ix.itemforge.GetQuality(qualityId)

		if (q and q.name and tostring(q.name) != "") then
			return tostring(q.name)
		end
	end

	if (qualityId) then
		for _, entry in ipairs(rpg.SF_QUALITY_LADDER or {}) do
			if (tostring(entry.id) == tostring(qualityId)) then
				return entry.name
			end
		end
	end

	local grade = rpg.GetItemGradeDef(item)

	return (grade and grade.name) or "Commercial"
end

--- Apply grade damage-dice to an NdS expression (keeps die size).
--- Authored count is the commercial baseline (e.g. grenade 3d6). Higher grades add
--- (gradeDice - 1) dice so commercial multi-die weapons are not crushed to 1dX.
function rpg.ApplyGradeDamageDice(damageExpr, gradeOrItem)
	local grade = istable(gradeOrItem) and gradeOrItem.weapon and gradeOrItem or rpg.GetItemGradeDef(gradeOrItem)
	local gradeDice = math.max(1, tonumber(grade and grade.weapon and grade.weapon.damageDice) or 1)
	local expr = tostring(damageExpr or "1d6"):lower():gsub("%s", "")
	local n, sides, bonus = string.match(expr, "^(%d+)d(%d+)([%+%-]%d+)$")

	if (!n) then
		n, sides = string.match(expr, "^(%d+)d(%d+)$")
		bonus = ""
	end

	if (!n) then
		return damageExpr
	end

	n = tonumber(n) or 1
	sides = tonumber(sides) or 6

	-- 0d0 placeholders stay inert (incomplete forge weapons).
	if (n <= 0) then
		return bonus != "" and ("0d0" .. bonus) or "0d0"
	end

	n = math.max(1, n)
	local finalCount = math.max(1, n + (gradeDice - 1))
	local out = tostring(finalCount) .. "d" .. tostring(sides)

	-- Preserve flat bonuses: "2d6+1" / "19d12+21" survive grade scaling.
	if (isstring(bonus) and bonus != "") then
		out = out .. bonus
	end

	return out
end

function rpg.GetWeaponTrackingBonus(item)
	local grade = rpg.GetItemGradeDef(item)
	local tracking = tonumber(grade.weapon and grade.weapon.tracking) or 0
	local explicit = tonumber(item and (item.sfAttackBonus or item.sfAttackMod or item.sfToHitBonus)) or 0

	-- Trait token tracking_N (item bonus to attack / area DCs).
	if (istable(item) and istable(item.sfTraits)) then
		for _, token in ipairs(item.sfTraits) do
			local raw = string.lower(tostring(token or "")):gsub("%s+", "_")
			local n = string.match(raw, "^tracking[_%-]?(%d+)$")

			if (n) then
				tracking = math.max(tracking, tonumber(n) or 0)
			elseif (raw == "tracking") then
				tracking = math.max(tracking, 1)
			end
		end
	end

	return tracking + explicit
end

function rpg.GetArmorGradeAcBonus(item)
	local grade = rpg.GetItemGradeDef(item)

	return tonumber(grade.armor and grade.armor.acBonus) or 0
end

function rpg.GetArmorResilientBonus(item)
	local grade = rpg.GetItemGradeDef(item)

	return tonumber(grade.armor and grade.armor.resilient) or 0
end

function rpg.GetItemGradeTooltipLines(item)
	if (!istable(item)) then
		return {}
	end

	local isArmor = item.sfArmorCategory != nil
	local isWeapon = item.sfDamage != nil or item.class or item.weaponCategory

	if (!isArmor and !isWeapon) then
		return {}
	end

	local grade = rpg.GetItemGradeDef(item)
	local lines = {}

	lines[#lines + 1] = "Grade: " .. (rpg.GetItemGradeDisplayName and rpg.GetItemGradeDisplayName(item) or grade.name or "Commercial")

	if (isArmor) then
		local ac = rpg.GetArmorGradeAcBonus(item)
		local res = rpg.GetArmorResilientBonus(item)

		if (ac != 0) then
			lines[#lines + 1] = "Grade AC: " .. (ac > 0 and ("+" .. ac) or tostring(ac))
		end

		if (res != 0) then
			lines[#lines + 1] = "Resilient: +" .. tostring(res)
		end
	else
		local track = tonumber(grade.weapon and grade.weapon.tracking) or 0
		local dice = tonumber(grade.weapon and grade.weapon.damageDice) or 1

		if (track != 0) then
			lines[#lines + 1] = "Tracking: " .. (track > 0 and ("+" .. track) or tostring(track))
		end

		if (dice > 1) then
			lines[#lines + 1] = "Damage Dice: ×" .. tostring(dice)
		end
	end

	return lines
end
