ix.syringe = ix.syringe or {}

ix.syringe.CAPACITY = 0.02 -- 20 mL
ix.syringe.HISTORY_MAX = 10
ix.syringe.TARGET_RANGE = 100

ix.syringe.SKILL_SELF_DRAW = 20
ix.syringe.SKILL_TARGET_DRAW_HUMAN = 15
ix.syringe.SKILL_TARGET_DRAW_REPLIKA = 15

ix.syringe.HEAL_AMOUNT = 10
ix.syringe.WRONG_TYPE_DAMAGE = 50
ix.syringe.CONTAMINATION_DAMAGE_PER = 7
ix.syringe.CONTAMINATION_THRESHOLD = 2

ix.syringe.SUBSTANCE_SKIN = {
	blood = 1,
	oxidant = 2,
	misc_fluid = 3,
	medicine = 4,
}

ix.syringe.SKIN_SUBSTANCE = {
	[1] = "blood",
	[2] = "oxidant",
	[3] = "misc_fluid",
	[4] = "medicine",
}

ix.syringe.ALLOWED_SUBSTANCES = {
	blood = true,
	oxidant = true,
	misc_fluid = true,
	medicine = true,
}

-- Tooltip lines controlled here; set a field to true via ix.syringe.SetTooltipField to re-enable.
ix.syringe.TOOLTIP = {
	needle = false,
	contents = false,
	sampleSource = false,
	priorSubjects = false,
}

function ix.syringe.ShouldShowTooltipField(field)
	return ix.syringe.TOOLTIP[field] == true
end

function ix.syringe.SetTooltipField(field, enabled)
	if ix.syringe.TOOLTIP[field] ~= nil then
		ix.syringe.TOOLTIP[field] = enabled == true
	end
end

function ix.syringe.RegisterSubstances()
	if not (ix.thermo and ix.thermo.GetSubstance) then
		return
	end

	-- Substances live in havensthermodynamics defaults; this is only a legacy fallback.
	if ix.thermo.GetSubstance("blood") and ix.thermo.GetSubstance("oxidant") then
		return
	end

	if not ix.thermo.RegisterSubstance then
		return
	end

	ix.thermo.RegisterSubstance("blood", {
		name = "Blood",
		phase = "Liquid",
		weightPerLiter = 1.06,
		color = Color(160, 20, 20),
		canThermoConsume = false,
	})

	ix.thermo.RegisterSubstance("oxidant", {
		name = "Oxidant",
		phase = "Liquid",
		weightPerLiter = 1.02,
		color = Color(70, 120, 220),
		canThermoConsume = false,
	})

	ix.thermo.RegisterSubstance("misc_fluid", {
		name = "Miscellaneous Fluid",
		phase = "Liquid",
		weightPerLiter = 1.0,
		color = Color(180, 180, 120),
		canThermoConsume = false,
	})

	ix.thermo.RegisterSubstance("medicine", {
		name = "Medicine",
		phase = "Liquid",
		weightPerLiter = 1.0,
		color = Color(120, 220, 160),
		canThermoConsume = false,
	})
end

function ix.syringe.CanAcceptSubstance(substanceID)
	substanceID = substanceID and string.lower(string.Trim(tostring(substanceID)))

	return substanceID ~= nil and ix.syringe.ALLOWED_SUBSTANCES[substanceID] == true
end

local function normalizeName(name)
	name = string.Trim(tostring(name or ""))

	if name == "" then
		return nil
	end

	return name
end

function ix.syringe.GetSkillLevel(character, skillID)
	if not character then
		return 0
	end

	if ix.haven and ix.haven.rpg and ix.haven.rpg.GetSubskillDisplayTotal then
		return math.floor(tonumber(ix.haven.rpg.GetSubskillDisplayTotal(character, skillID)) or 0)
	end

	if character.GetSubskill then
		return math.max(0, math.floor(tonumber(character:GetSubskill(skillID, 0)) or 0))
	end

	return 0
end

function ix.syringe.HasNeedleAttached(item)
	return item:GetData("needleAttached", false) == true
end

function ix.syringe.GetStoredVolume(item)
	return math.max(tonumber(item:GetData("currentVolume", 0)) or 0, 0)
end

function ix.syringe.GetStoredSubstanceID(item)
	if ix.thermo and ix.thermo.GetStoredSubstanceID then
		return ix.thermo.GetStoredSubstanceID(item)
	end

	local stored = item:GetData("currentlyStored", nil)

	if not stored or stored == "" then
		return nil
	end

	return string.lower(string.Trim(tostring(stored)))
end

function ix.syringe.IsFull(item)
	return ix.syringe.GetStoredVolume(item) >= (ix.syringe.CAPACITY - 1e-6)
end

function ix.syringe.IsEmpty(item)
	local substance = ix.syringe.GetStoredSubstanceID(item)

	return (not substance or substance == "") and ix.syringe.GetStoredVolume(item) <= 1e-6
end

function ix.syringe.GetTraceTarget(client, maxRange)
	if not IsValid(client) then
		return nil
	end

	maxRange = math.max(tonumber(maxRange) or ix.syringe.TARGET_RANGE, 0)
	local trace = client:GetEyeTrace()
	local target = trace and trace.Entity

	if not IsValid(target) or not target:IsPlayer() or not target:Alive() then
		return nil
	end

	if client:GetPos():DistToSqr(target:GetPos()) > (maxRange * maxRange) then
		return nil
	end

	return target
end

function ix.syringe.GetHistory(item)
	local history = item:GetData("syringeHistory", {})

	if not istable(history) then
		history = {}
	end

	return history
end

function ix.syringe.GetUniqueHistoryCount(item)
	local history = ix.syringe.GetHistory(item)
	local seen = {}

	for _, name in ipairs(history) do
		name = normalizeName(name)

		if name then
			seen[name] = true
		end
	end

	local count = 0

	for _ in pairs(seen) do
		count = count + 1
	end

	return count
end

function ix.syringe.GetContaminationDamage(item)
	local uniqueCount = ix.syringe.GetUniqueHistoryCount(item)

	if uniqueCount <= ix.syringe.CONTAMINATION_THRESHOLD then
		return 0
	end

	return (uniqueCount - ix.syringe.CONTAMINATION_THRESHOLD) * ix.syringe.CONTAMINATION_DAMAGE_PER
end

function ix.syringe.AddHistoryName(item, name)
	name = normalizeName(name)

	if not name then
		return
	end

	local history = ix.syringe.GetHistory(item)
	history[#history + 1] = name

	while #history > ix.syringe.HISTORY_MAX do
		table.remove(history, 1)
	end

	item:SetData("syringeHistory", history)
end

function ix.syringe.NotifyNeedled(victim)
	if IsValid(victim) then
		victim:Notify("You were injected with a needle.")
	end
end

function ix.syringe.SetFluidContents(item, substanceID, volume)
	ix.syringe.RegisterSubstances()

	substanceID = substanceID and string.lower(string.Trim(tostring(substanceID))) or nil
	volume = math.max(tonumber(volume) or 0, 0)

	local state = {
		currentlyStored = (volume > 1e-6) and substanceID or nil,
		currentVolume = (volume > 1e-6) and volume or 0,
	}

	if ix.thermo and ix.thermo.ApplyFluidState then
		ix.thermo.ApplyFluidState(item, state)
	elseif item.SetFluidState then
		item:SetFluidState(state)
	else
		item:SetData("currentlyStored", state.currentlyStored)
		item:SetData("currentVolume", state.currentVolume)
	end

	if state.currentVolume > 1e-6 then
		local stored = item:GetData("currentlyStored")
		local vol = tonumber(item:GetData("currentVolume", 0)) or 0

		if stored ~= state.currentlyStored or math.abs(vol - state.currentVolume) > 1e-6 then
			item:SetData("currentlyStored", state.currentlyStored)
			item:SetData("currentVolume", state.currentVolume)
		end
	end

	if ix.thermo and ix.thermo.RefreshItemWeight then
		ix.thermo.RefreshItemWeight(item)
	end
end

function ix.syringe.ClearFluid(item)
	ix.syringe.SetFluidContents(item, nil, 0)
end

function ix.syringe.SyncWorldEntity(item)
	if not IsValid(item.entity) then
		return
	end

	local ent = item.entity
	ent:SetSkin(isfunction(item.GetSkin) and item:GetSkin() or 0)

	local needleIdx = ent:FindBodygroupByName("needle")
	local partIdx = ent:FindBodygroupByName("syringe_part")

	if needleIdx and needleIdx >= 0 then
		ent:SetBodygroup(needleIdx, ix.syringe.HasNeedleAttached(item) and 1 or 0)
	end

	if partIdx and partIdx >= 0 then
		ent:SetBodygroup(partIdx, math.floor(tonumber(item:GetData("syringePart", 1)) or 0))
	end
end

function ix.syringe.SetNeedleAttached(item, attached)
	item:SetData("needleAttached", attached == true)
	ix.syringe.SyncWorldEntity(item)
end

function ix.syringe.SetSyringePart(item, part)
	item:SetData("syringePart", math.Clamp(math.floor(tonumber(part) or 0), 0, 2))
	ix.syringe.SyncWorldEntity(item)
end

function ix.syringe.SubstanceForPlayer(client)
	if IsValid(client) and client:IsReplika() then
		return "oxidant"
	end

	return "blood"
end

function ix.syringe.CanDrawFromTarget(character, target)
	if not character or not IsValid(target) then
		return false, "Invalid target."
	end

	local needSkill
	local skillName

	if target:IsReplika() then
		needSkill = ix.syringe.SKILL_TARGET_DRAW_REPLIKA
		skillName = "Biomechanical Repair"
	else
		needSkill = ix.syringe.SKILL_TARGET_DRAW_HUMAN
		skillName = "First Aid"
	end

	local skillID = target:IsReplika() and "biomechanicalrepair" or "firstaid"
	local have = ix.syringe.GetSkillLevel(character, skillID)

	if have < needSkill then
		return false, string.format("You need %d %s to draw a sample from this target.", needSkill, skillName)
	end

	return true
end

function ix.syringe.CanDrawSelf(character)
	local have = ix.syringe.GetSkillLevel(character, "firstaid")

	if have < ix.syringe.SKILL_SELF_DRAW then
		return false, string.format("You need %d First Aid to draw your own blood sample.", ix.syringe.SKILL_SELF_DRAW)
	end

	return true
end

function ix.syringe.FillFromPlayer(item, client, target)
	local character = client:GetCharacter()

	if not character then
		return false, "No character loaded."
	end

	if not ix.syringe.HasNeedleAttached(item) then
		return false, "Attach the needle first."
	end

	if ix.syringe.IsFull(item) then
		return false, "The syringe is already full."
	end

	local substance = ix.syringe.SubstanceForPlayer(target)
	local sampleName

	if target == client then
		local ok, reason = ix.syringe.CanDrawSelf(character)

		if not ok then
			return false, reason
		end

		sampleName = character:GetName()
	else
		local ok, reason = ix.syringe.CanDrawFromTarget(character, target)

		if not ok then
			return false, reason
		end

		local targetChar = target:GetCharacter()
		sampleName = targetChar and targetChar:GetName() or target:Name()
	end

	ix.syringe.SetFluidContents(item, substance, ix.syringe.CAPACITY)
	item:SetData("syringeSourceName", sampleName)
	ix.syringe.SetSyringePart(item, 1)
	ix.syringe.AddHistoryName(item, sampleName)

	if target ~= client then
		ix.syringe.NotifyNeedled(target)
	end

	ix.syringe.SyncWorldEntity(item)

	return true, sampleName, substance
end

function ix.syringe.InjectIntoPlayer(item, client, target)
	if not ix.syringe.HasNeedleAttached(item) then
		return false, "Attach the needle first."
	end

	if not ix.syringe.IsFull(item) then
		return false, "The syringe is empty."
	end

	local substance = ix.syringe.GetStoredSubstanceID(item)

	if not substance then
		return false, "The syringe has no injectable contents."
	end

	local targetChar = target:GetCharacter()
	local targetName = targetChar and targetChar:GetName() or target:Name()
	local isReplika = target:IsReplika()
	local wrongType = (substance == "blood" and isReplika) or (substance == "oxidant" and not isReplika)
	local damage = ix.syringe.GetContaminationDamage(item)

	if wrongType then
		damage = damage + ix.syringe.WRONG_TYPE_DAMAGE
	elseif substance == "blood" or substance == "oxidant" then
		target:SetHealth(math.Clamp(target:Health() + ix.syringe.HEAL_AMOUNT, 0, target:GetMaxHealth()))
	end

	if damage > 0 then
		target:TakeDamage(damage, client, client)
	end

	ix.syringe.AddHistoryName(item, targetName)

	if target ~= client then
		ix.syringe.NotifyNeedled(target)
	end

	ix.syringe.ClearFluid(item)
	item:SetData("syringePart", 0)
	ix.syringe.SyncWorldEntity(item)

	if wrongType then
		return true, string.format("You injected %s with the wrong fluid.", targetName)
	end

	if substance == "blood" or substance == "oxidant" then
		return true, string.format("You injected %s.", targetName)
	end

	return true, string.format("You injected %s with the syringe contents.", targetName)
end

hook.Add("InitializedPlugins", "ixSyringeRegisterSubstances", function()
	ix.syringe.RegisterSubstances()
end)

hook.Add("OnItemSpawned", "ixSyringeSyncWorldEntity", function(entity)
	if not IsValid(entity) or not entity.ixItemID then
		return
	end

	local item = ix.item.instances[entity.ixItemID]

	if not item or item.uniqueID ~= "syringe" then
		return
	end

	timer.Simple(0, function()
		if IsValid(entity) and item then
			item.entity = entity
			ix.syringe.SyncWorldEntity(item)
		end
	end)
end)
