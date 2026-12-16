-- Weapon Strike SFX + trait helpers for SF2e combat resolve.

ix.haven = ix.haven or {}
ix.haven.rpg = ix.haven.rpg or {}

local rpg = ix.haven.rpg

local FALLBACK_RANGED = "weapons/pistol/pistol_fire2.wav"
local FALLBACK_MELEE = "weapons/crowbar/crowbar_impact1.wav"

-- Played when a gun or fists have no usable fire sound. Degree matches a Strike roll.
local FALLBACK_BY_DEGREE = {
	[0] = "havens/combat/strikecritfail.wav",
	[1] = "havens/combat/strikefail.wav",
	[2] = "havens/combat/strikesuccess.wav",
	[3] = "havens/combat/strikecrit.wav",
}

for _, outcomePath in pairs(FALLBACK_BY_DEGREE) do
	util.PrecacheSound(outcomePath)
end

function rpg.GetStrikeOutcomeSound(degree)
	local n = 2

	if (degree != nil and degree != false) then
		n = tonumber(degree) or 2
	end

	n = math.Clamp(math.floor(n), 0, 3)

	return FALLBACK_BY_DEGREE[n]
end

function rpg.UsesFallbackStrikeSound(classOrItem, combatant, attacker)
	local path = rpg.GetWeaponStrikeSound(classOrItem, combatant, attacker)

	return path == FALLBACK_RANGED or path == FALLBACK_MELEE
end

function rpg.EmitStrikeOutcomeSound(attacker, degree, delay)
	if (!IsValid(attacker)) then
		return
	end

	local path = rpg.GetStrikeOutcomeSound(degree)
	local delayN = 0

	if (delay != nil and delay != false) then
		delayN = tonumber(delay) or 0
	end

	local function play()
		if (IsValid(attacker)) then
			attacker:EmitSound(path, 80, 100, 1)
		end
	end

	if (delayN > 0) then
		timer.Simple(delayN, play)
	else
		play()
	end
end

local function firstSound(...)
	for i = 1, select("#", ...) do
		local v = select(i, ...)

		if (isstring(v) and v != "" and v != " ") then
			return v
		end

		if (istable(v)) then
			-- ARC9 / TFA style: { "path.ogg", ... } or { s = "path", t = 0 } or { path = "..." }
			if (isstring(v.s) and v.s != "") then
				return v.s
			end

			if (isstring(v.path) and v.path != "") then
				return v.path
			end

			if (isstring(v.Sound) and v.Sound != "") then
				return v.Sound
			end

			for _, entry in ipairs(v) do
				if (isstring(entry) and entry != "") then
					return entry
				elseif (istable(entry) and isstring(entry[1]) and entry[1] != "") then
					return entry[1]
				elseif (istable(entry) and isstring(entry.s) and entry.s != "") then
					return entry.s
				elseif (istable(entry) and isstring(entry.path) and entry.path != "") then
					return entry.path
				end
			end
		end
	end
end

--- Dig fire samples out of a live SWEP or weapons.GetStored table (ARC9 / TFA / HL2).
local function extractWeaponFireSound(wepOrStored)
	if (!istable(wepOrStored) and !IsValid(wepOrStored)) then
		return nil
	end

	local obj = wepOrStored

	-- Live ARC9: prefer processed shoot sound (attachments / silencers applied).
	if (IsValid(obj) and obj.GetProcessedValue) then
		local processed = firstSound(obj:GetProcessedValue("ShootSound", true), obj:GetProcessedValue("ShootSoundSilenced", true))

		if (processed) then
			return processed
		end
	end

	if (IsValid(obj) and obj.GetShootSound) then
		local ok, result = pcall(obj.GetShootSound, obj)

		if (ok) then
			local fromMethod = firstSound(result)

			if (fromMethod) then
				return fromMethod
			end
		end
	end

	local primary = obj.Primary or obj.primary

	return firstSound(
		obj.ShootSound,
		obj.ShootSoundIndoor,
		obj.ShootSoundSilenced,
		obj.LayerSound,
		obj.LayerSoundIndoor,
		obj.DistantShootSound,
		obj.FireSound,
		obj.PrimarySound,
		primary and primary.Sound,
		primary and primary.ShootSound,
		primary and primary.Sound_DryFire,
		obj.Sounds and obj.Sounds.Fire,
		obj.ShootSounds,
		obj.PathSound,
		obj.ARC9 and obj.ARC9.ShootSound,
		obj.Trivia and obj.Trivia.ShootSound
	)
end

function rpg.GetWeaponClassFromItem(weaponItem, combatant)
	if (istable(weaponItem) and isstring(weaponItem.class) and weaponItem.class != "") then
		return weaponItem.class
	end

	if (istable(combatant) and combatant.isCent) then
		local ent = Entity(combatant.entIndex or 0)

		if (IsValid(ent) and rpg.GetCentWeaponClass) then
			return rpg.GetCentWeaponClass(ent)
		end

		if (istable(weaponItem) and isstring(weaponItem.weaponClass)) then
			return weaponItem.weaponClass
		end
	end

	return nil
end

function rpg.GetWeaponStrikeSound(classOrItem, combatant, attacker)
	local class = classOrItem
	local weaponItem = istable(classOrItem) and classOrItem or nil

	if (istable(classOrItem)) then
		class = rpg.GetWeaponClassFromItem(classOrItem, combatant)
	end

	local meleeItem = istable(weaponItem) and (
		weaponItem.sfMelee == true
		or string.lower(tostring(weaponItem.weaponCategory or "")) == "melee"
	)

	-- Live SWEP first (ARC9 minigun / attached barrels often only resolve here).
	if (IsValid(attacker) and attacker:IsPlayer()) then
		local wep = attacker:GetActiveWeapon()

		if (IsValid(wep)) then
			local live = extractWeaponFireSound(wep)

			if (live) then
				return live
			end
		end
	elseif (IsValid(attacker) and attacker:IsWeapon()) then
		local live = extractWeaponFireSound(attacker)

		if (live) then
			return live
		end
	end

	if (!isstring(class) or class == "") then
		return meleeItem and FALLBACK_MELEE or FALLBACK_RANGED
	end

	local stored = weapons.GetStored(class)

	if (!istable(stored)) then
		return meleeItem and FALLBACK_MELEE or FALLBACK_RANGED
	end

	local soundPath = extractWeaponFireSound(stored)

	if (soundPath) then
		return soundPath
	end

	local primary = stored.Primary or stored.primary

	if (meleeItem or stored.Melee or (primary and primary.IsMelee)) then
		return FALLBACK_MELEE
	end

	return FALLBACK_RANGED
end

--- SWEP shot counts. Example on a weapon class:
--- SWEP.Sf2eShots = {strike = 1, area = 6, automatic = 20, assault = 12}
--- Defaults use the weapon Expend trait/field: Strike = Expend, Auto = Expend×2×creatures,
--- Spray = Expend×4×creatures, Area = sfAreaExpend or Expend.
function rpg.GetWeaponClassTable(classOrItem, combatant)
	local class = classOrItem

	if (istable(classOrItem)) then
		class = rpg.GetWeaponClassFromItem(classOrItem, combatant)
	end

	if (!isstring(class) or class == "") then
		return nil
	end

	local stored = weapons.GetStored(class)

	return istable(stored) and stored or nil
end

local function numericField(...)
	for i = 1, select("#", ...) do
		local value = select(i, ...)

		if (value != nil and value != false) then
			local number = tonumber(value)

			if (number) then
				return number
			end
		end
	end
end

local function expendAmountFromTraits(traits)
	if (!istable(traits)) then
		return nil
	end

	for _, token in ipairs(traits) do
		local raw = string.lower(tostring(token or "")):gsub("%s+", "_")

		-- Bare "expend" = 1 round. Valued tokens (expend_10) keep their number.
		if (raw == "expend") then
			return 1
		end

		local amount = string.match(raw, "^expend[_%-]?(%d+)$")
			or string.match(raw, "^expend[_%-](%d+)")

		if (amount) then
			return math.max(1, math.floor(tonumber(amount) or 1))
		end
	end
end

--- Rounds consumed by one Strike. Prefer valued trait tokens (expend_10), then sfExpend.
--- No expend trait / sfExpend = 0 (unarmed, melee, guns that don't declare ammo use).
--- sfExpend = 0 is also a real "no ammo" mode (modular analog / powered-off).
function rpg.GetWeaponExpend(weaponItem)
	-- Empty hands / missing item: never consume magazine ammo.
	if (!istable(weaponItem)) then
		return 0
	end

	local fromTraits = expendAmountFromTraits(weaponItem.sfTraits)

	-- Proxies / personalization sometimes drop valued tokens — fall back to the item definition.
	if (!fromTraits and ix.item and ix.item.list) then
		if (isstring(weaponItem.uniqueID)) then
			local base = ix.item.list[weaponItem.uniqueID]
			fromTraits = expendAmountFromTraits(base and base.sfTraits)
		end

		-- CENT / synthetic proxies often only carry .class (e.g. arc9_havens_mnhr_minigun).
		if (!fromTraits and isstring(weaponItem.class) and weaponItem.class != "") then
			for _, def in pairs(ix.item.list) do
				if (istable(def) and def.class == weaponItem.class) then
					fromTraits = expendAmountFromTraits(def.sfTraits)

					if (fromTraits) then
						break
					end
				end
			end
		end
	end

	if (fromTraits) then
		return fromTraits
	end

	local explicit = numericField(weaponItem.sfExpend)

	if (explicit != nil) then
		return math.max(0, math.floor(explicit))
	end

	return 0
end

function rpg.GetAreaFireAmmoCost(weaponItem, combatant)
	local stored = rpg.GetWeaponClassTable(weaponItem, combatant)
	local cost = numericField(weaponItem and weaponItem.sfAreaExpend, weaponItem and weaponItem.sfAreaAmmo)

	if (!cost and stored) then
		cost = numericField(stored.Sf2eAreaExpend, stored.Sf2eAreaAmmo)
	end

	if (!cost) then
		cost = rpg.GetWeaponExpend(weaponItem)
	end

	return math.max(0, math.floor(cost))
end

--- Ammo / hearable shot count for a fire mode.
--- Strike = Expend. Auto-Fire = Expend × 2 × creatures. Spray = Expend × 4 × creatures.
--- SWEP.Sf2eShots = {strike = N, area = N, automatic = N, assault = N} still wins when set.
function rpg.GetSimulatedShotCount(weaponItem, mode, creatureCount, combatant)
	local stored = rpg.GetWeaponClassTable(weaponItem, combatant)
	local shots = stored and (stored.Sf2eShots or stored.sf2eShots)
	local expend = rpg.GetWeaponExpend(weaponItem)
	creatureCount = math.max(0, math.floor(tonumber(creatureCount) or 0))
	mode = mode or "strike"

	local function override(key, altKey)
		if (!istable(shots)) then
			return
		end

		local value = numericField(shots[key], altKey and shots[altKey])

		if (!value) then
			return
		end

		return math.max(1, math.floor(value))
	end

	if (mode == "automatic" or mode == "auto") then
		-- Auto-Fire: Expend × 2 × creatures in the cone (min one creature's worth if the burst still fires).
		return override("automatic", "auto")
			or math.max(expend * 2, math.max(1, creatureCount) * expend * 2)
	end

	if (mode == "assault" or mode == "spray") then
		return override("assault", "spray")
			or math.max(expend * 4, math.max(1, creatureCount) * expend * 4)
	end

	if (mode == "area") then
		return override("area") or rpg.GetAreaFireAmmoCost(weaponItem, combatant)
	end

	return override("strike") or expend
end

local TITAN_SPIN_PATH = ")uplp_rz/badminigunplaceholders/"

--- Pull windup / barrel-mech / winddown samples from ARC9 animation EventTables (minigun, etc.).
local function extractArc9SpinSounds(wep)
	local windup, mech, winddown

	local function scan(events)
		if (!istable(events)) then
			return
		end

		for _, ev in ipairs(events) do
			local s = ev and ev.s

			if (isstring(s)) then
				local lower = string.lower(s)

				if (!windup and string.find(lower, "windup", 1, true)) then
					windup = s
				elseif (!winddown and string.find(lower, "winddown", 1, true)) then
					winddown = s
				elseif (!mech and (string.find(lower, "mech", 1, true)
					or string.find(lower, "spin", 1, true)
					or string.find(lower, "motor", 1, true)
					or string.find(lower, "electrosaw_mech", 1, true))) then
					mech = s
				end
			elseif (istable(s)) then
				for _, entry in ipairs(s) do
					if (isstring(entry)) then
						local lower = string.lower(entry)

						if (!mech and string.find(lower, "mech", 1, true)) then
							mech = entry
						end
					end
				end
			end
		end
	end

	local function scanAnimTable(anims)
		if (!istable(anims)) then
			return
		end

		local trigger = anims.trigger or anims["trigger"]
		local fire = anims.fire or anims["fire"]

		scan(trigger and trigger.EventTable)
		scan(fire and fire.EventTable)
	end

	if (IsValid(wep)) then
		scanAnimTable(wep.Animations)

		-- Live SWEP sometimes only has attachment-merged anims; fall back to stored base.
		if ((!windup or !mech or !winddown) and weapons and weapons.GetStored) then
			local stored = weapons.GetStored(wep:GetClass())
			scanAnimTable(stored and stored.Animations)

			-- Titan inherits electrosaw events from arc9_uplp_minigun.
			if ((!windup or !mech or !winddown) and isstring(stored and stored.Base)) then
				local base = weapons.GetStored(stored.Base)
				scanAnimTable(base and base.Animations)
			end
		end

		-- Hard fallback for the known Titan / Poly Arms minigun pack paths.
		local class = string.lower(wep:GetClass() or "")

		if (string.find(class, "minigun", 1, true) or string.find(class, "mnhr_minigun", 1, true)) then
			windup = windup or (TITAN_SPIN_PATH .. "electrosaw_windup.wav")
			mech = mech or (TITAN_SPIN_PATH .. "electrosaw_mech.wav")
			winddown = winddown or (TITAN_SPIN_PATH .. "electrosaw_winddown.ogg")
		end
	end

	return windup, mech, winddown
end

--- Pick a fire sample the same way ARC9's RandomChoice would (table of ShootSounds).
local function pickArc9FireSample(wep)
	local samples

	if (IsValid(wep) and wep.GetProcessedValue) then
		samples = wep:GetProcessedValue("ShootSound", true)
	end

	if (!samples) then
		samples = wep.ShootSound
	end

	if (istable(samples)) then
		local pick = samples[math.random(1, #samples)]

		if (isstring(pick) and pick != "") then
			return pick
		end
	elseif (isstring(samples) and samples != "") then
		return samples
	end

	return extractWeaponFireSound(wep)
end

--- Simulate holding ARC9 trigger for `shotCount` rounds at the SWEP's RPM (sound/FX only).
--- Plays windup + barrel mech whir + fire samples as one continuous stream (not clipped per target).
function rpg.SimulateArc9HeldTrigger(attacker, wep, shotCount)
	if (!IsValid(attacker) or !IsValid(wep)) then
		return false
	end

	shotCount = math.max(1, math.floor(tonumber(shotCount) or 1))

	local rpm = 600

	if (wep.GetProcessedValue) then
		rpm = tonumber(wep:GetProcessedValue("RPM", true)) or rpm
	elseif (wep.RPM) then
		rpm = tonumber(wep.RPM) or rpm
	end

	rpm = math.Clamp(rpm, 120, 3000)
	local gap = 60 / rpm

	-- Cap wall-clock so a 1000-round Titan Auto-Fire is still a held burst, not a 40s audio marathon.
	-- Audible rate stays at real RPM; we just stop early once the burst reads as continuous.
	local maxSeconds = 3.5
	local playCount = shotCount

	if (shotCount * gap > maxSeconds) then
		playCount = math.max(math.min(shotCount, 16), math.floor(maxSeconds / gap))
	end

	local windup, mech, winddown = extractArc9SpinSounds(wep)
	local triggerDelay = 0

	if (wep.GetProcessedValue and wep:GetProcessedValue("TriggerDelay", true)) then
		triggerDelay = math.max(0, tonumber(wep:GetProcessedValue("TriggerDelayTime", true)) or 0)
	elseif (windup) then
		-- Titan disables TriggerDelay but still has the electrosaw windup sample — use a short spool.
		triggerDelay = 0.22
	end

	local level = 80
	local fireVol = 0.7
	local gen = (wep._sf2eFireBurstGen or 0) + 1
	wep._sf2eFireBurstGen = gen

	-- Pitch variation matches ARC9 minigun ShootPitchVariation (~15).
	local pitchVar = 8

	if (wep.GetProcessedValue) then
		pitchVar = math.Clamp(tonumber(wep:GetProcessedValue("ShootPitchVariation", true)) or pitchVar, 0, 20)
	elseif (wep.ShootPitchVariation) then
		pitchVar = math.Clamp(tonumber(wep.ShootPitchVariation) or pitchVar, 0, 20)
	end

	if (windup and triggerDelay > 0) then
		attacker:EmitSound(windup, 75, 100, 0.6)
	end

	-- Barrel whir starts with the first shot and is re-layered so it doesn't die mid-burst.
	-- (ARC9 plays electrosaw_mech from the fire EventTable; we keep that feel without PrimaryAttack.)
	local mechInterval = math.max(1, math.floor(0.12 / gap))

	for i = 0, playCount - 1 do
		local delay = triggerDelay + (i * gap)

		timer.Simple(delay, function()
			if (!IsValid(attacker) or !IsValid(wep) or wep._sf2eFireBurstGen != gen) then
				return
			end

			if (wep.SetNextPrimaryFire) then
				wep:SetNextPrimaryFire(CurTime() + gap + 0.05)
			end

			-- Emit fire samples directly (same ShootSound pool ARC9 uses). Avoid DoShootSounds
			-- every tick — its DistantShootSound is networktoeveryone and hammers big Auto-Fires.
			local path = pickArc9FireSample(wep)

			if (path) then
				local pitch = 100 + math.Rand(-pitchVar, pitchVar)
				attacker:EmitSound(path, level, pitch, fireVol)
			end

			if (mech and (i == 0 or (i % mechInterval) == 0)) then
				attacker:EmitSound(mech, 72, 100 + math.random(-2, 2), (i == 0) and 0.9 or 0.55)
			end
		end)
	end

	timer.Simple(triggerDelay + (playCount * gap) + 0.02, function()
		if (!IsValid(attacker) or !IsValid(wep) or wep._sf2eFireBurstGen != gen) then
			return
		end

		if (wep.EndLoop) then
			wep:EndLoop()
		end

		if (winddown) then
			attacker:EmitSound(winddown, 70, 100, 0.45)
		end
	end)

	return true
end

function rpg.EmitWeaponStrikeSound(attacker, weaponItem, combatant, heavy, count, degree)
	if (!IsValid(attacker)) then
		return
	end

	count = math.max(1, math.floor(tonumber(count) or 1))

	-- Prefer a real held-trigger simulation on the live ARC9 SWEP (RPM, windup, mech whir, loop).
	if (attacker:IsPlayer()) then
		local wep = attacker:GetActiveWeapon()

		if (IsValid(wep) and (wep.ARC9 or wep.DoShootSounds or wep.Animations)) then
			if (rpg.SimulateArc9HeldTrigger(attacker, wep, count)) then
				return
			end
		end
	end

	local path = rpg.GetWeaponStrikeSound(weaponItem or rpg.GetWeaponClassFromItem(nil, combatant), combatant, attacker)

	-- No real fire sound: one outcome stinger. heavy is ignored; these are not shot samples.
	if (path == FALLBACK_RANGED or path == FALLBACK_MELEE) then
		rpg.EmitStrikeOutcomeSound(attacker, degree, 0)
		return
	end

	local volume = heavy and 0.7 or 0.55
	local level = heavy and 80 or 75
	local gap = (count >= 8 and 0.045) or 0.055
	local pulses = math.min(count, 48)

	for i = 0, pulses - 1 do
		timer.Simple(i * gap, function()
			if (IsValid(attacker)) then
				attacker:EmitSound(path, level, 100 + math.random(-3, 3), volume)
			end
		end)
	end
end

function rpg.WeaponHasTrait(weaponItem, traitId)
	traitId = rpg.NormalizeItemTraitId and rpg.NormalizeItemTraitId(traitId) or string.lower(tostring(traitId or ""))

	if (!istable(weaponItem) or !istable(weaponItem.sfTraits)) then
		return false
	end

	for _, token in ipairs(weaponItem.sfTraits) do
		local id = rpg.NormalizeItemTraitId and rpg.NormalizeItemTraitId(token) or string.lower(tostring(token))

		if (id == traitId) then
			return true
		end

		-- Generic "area" matches any Area (shape) form.
		if (traitId == "area" and (id == "area_cone" or id == "area_burst" or id == "area_line")) then
			return true
		end

		-- volley_30 etc.
		if (traitId == "volley" and string.sub(id, 1, 7) == "volley_") then
			return true
		end
	end

	return false
end

--- "cone" | "burst" | "line" | nil for Area Fire shape.
function rpg.GetWeaponAreaShape(weaponItem)
	if (!istable(weaponItem)) then
		return nil
	end

	if (rpg.WeaponHasTrait(weaponItem, "area_cone")) then
		return "cone"
	end

	if (rpg.WeaponHasTrait(weaponItem, "area_burst") or rpg.WeaponHasTrait(weaponItem, "blast")) then
		return "burst"
	end

	if (rpg.WeaponHasTrait(weaponItem, "area_line")) then
		return "line"
	end

	if (rpg.WeaponHasTrait(weaponItem, "area")) then
		-- Unshaped Area defaults to cone (shotgun-style) unless burst radius / throw-burst says otherwise.
		if (rpg.IsBurstAreaWeapon and rpg.IsBurstAreaWeapon(weaponItem)) then
			return "burst"
		end

		return "cone"
	end

	return nil
end

function rpg.GetWeaponVolleyFeet(weaponItem)
	if (!istable(weaponItem) or !istable(weaponItem.sfTraits)) then
		return nil
	end

	for _, token in ipairs(weaponItem.sfTraits) do
		local raw = string.lower(tostring(token or "")):gsub("%s+", "_")
		local feet = string.match(raw, "^volley[_%-]?(%d+)$")

		if (feet) then
			return tonumber(feet)
		end
	end

	return nil
end

--- Kickback_N: +N damage always; –N attack penalty unless Strength modifier >= N.
--- Bare "kickback" uses classic SF2e: +1 damage, –2 penalty, ignored at Strength +2.
--- Returns damageBonus, attackPenalty (0 if Strength meets the requirement), strengthRequired.
function rpg.GetWeaponKickback(weaponItem, strengthMod)
	if (!istable(weaponItem) or !istable(weaponItem.sfTraits)) then
		return 0, 0, 0
	end

	local valuedN = nil
	local bare = false

	for _, token in ipairs(weaponItem.sfTraits) do
		local raw = string.lower(tostring(token or "")):gsub("%s+", "_")

		if (raw == "kickback") then
			bare = true
		else
			local n = string.match(raw, "^kickback[_%-]?(%d+)$")

			if (n) then
				valuedN = math.max(1, math.floor(tonumber(n) or 1))
			end
		end
	end

	if (!valuedN and !bare) then
		return 0, 0, 0
	end

	local damageBonus, penalty, strReq

	if (valuedN) then
		damageBonus = valuedN
		penalty = valuedN
		strReq = valuedN
	else
		damageBonus = 1
		penalty = 2
		strReq = 2
	end

	strengthMod = tonumber(strengthMod)

	if (strengthMod != nil and strengthMod >= strReq) then
		penalty = 0
	end

	return damageBonus, penalty, strReq
end

--- Extra damage vs objects / structures / vehicles from Razing (2 × weapon damage dice).
function rpg.GetWeaponRazingBonus(weaponItem, targetEnt)
	if (!rpg.WeaponHasTrait or !rpg.WeaponHasTrait(weaponItem, "razing")) then
		return 0
	end

	if (!IsValid(targetEnt) or targetEnt:IsPlayer()) then
		return 0
	end

	-- Creatures never count; props / vehicles / world junk do.
	if ((targetEnt.IsNPC and targetEnt:IsNPC()) or (targetEnt.IsNextBot and targetEnt:IsNextBot())) then
		return 0
	end

	local class = string.lower(tostring(targetEnt:GetClass() or ""))
	local isStructure = targetEnt:IsVehicle()
		or string.find(class, "prop_", 1, true)
		or string.find(class, "func_breakable", 1, true)
		or string.find(class, "func_physbox", 1, true)
		or targetEnt.isSfObject == true

	if (!isStructure) then
		return 0
	end

	local dice = 1
	local expr = isstring(weaponItem.sfDamage) and weaponItem.sfDamage or ""
	local count = string.match(expr, "^(%d+)d")

	if (count) then
		dice = math.max(1, tonumber(count) or 1)
	end

	return 2 * dice
end

function rpg.GetWeaponDeadlyFatal(weaponItem)
	local deadly, fatal = nil, nil

	if (!istable(weaponItem) or !istable(weaponItem.sfTraits)) then
		return deadly, fatal
	end

	for _, token in ipairs(weaponItem.sfTraits) do
		-- Parse die size from the raw token first. NormalizeItemTraitId maps
		-- deadly_d8 / fatal_d12 down to deadly / fatal and would drop the die.
		local raw = string.lower(tostring(token or "")):gsub("%s+", "_")
		local id = rpg.NormalizeItemTraitId and rpg.NormalizeItemTraitId(token) or raw

		local dSides = string.match(raw, "^deadly[_%-]?d(%d+)$")
			or string.match(raw, "^deadly_(%d+)$")
		local dFull = string.match(raw, "^deadly_(%d+d%d+)$")
		local fSides = string.match(raw, "^fatal[_%-]?d(%d+)$")
			or string.match(raw, "^fatal_(%d+)$")
		local fFull = string.match(raw, "^fatal_(%d+d%d+)$")

		if (dFull) then
			deadly = dFull
		elseif (dSides) then
			deadly = "1d" .. dSides
		elseif (id == "deadly") then
			deadly = deadly or "1d8"
		end

		if (fFull) then
			fatal = fFull
		elseif (fSides) then
			fatal = "1d" .. fSides
		elseif (id == "fatal") then
			fatal = fatal or "1d10"
		end
	end

	-- Deadly die count scales with grade (elite = 2; Legendary and Artifact = 3).
	-- Die size stays the listed deadly die, not the weapon's normal damage die.
	if (deadly and rpg.FormatDeadlyDiceExpr) then
		local scaled = rpg.FormatDeadlyDiceExpr(weaponItem)

		if (isstring(scaled) and scaled != "") then
			deadly = scaled
		elseif (rpg.GetDeadlyDiceCount) then
			local sides = string.match(tostring(deadly), "d(%d+)$")
			local count = rpg.GetDeadlyDiceCount(weaponItem)

			if (sides and count and count > 1) then
				deadly = count .. "d" .. sides
			end
		end
	end

	return deadly, fatal
end

--- On a crit, resize the primary weapon dice to the fatal die and add one extra die of that size.
--- Grade already changed the die count; this only changes size, then adds the extra fatal die.
function rpg.ApplyFatalDice(parts, fatalExpr, fallbackType)
	local sides = string.match(tostring(fatalExpr or ""), "d(%d+)$")

	if (!sides) then
		return parts
	end

	local out = {}
	local upgraded = false

	for i, part in ipairs(parts or {}) do
		local copy = {
			dice = part.dice,
			damageType = part.damageType,
			scaleWithGrade = false,
			primary = part.primary == true
		}

		if (!upgraded and (part.primary or i == 1)) then
			local count = tonumber(string.match(tostring(part.dice or ""), "^(%d+)d")) or 1

			copy.dice = (math.max(1, count) + 1) .. "d" .. sides
			copy.primary = true
			upgraded = true
		end

		out[#out + 1] = copy
	end

	if (!upgraded) then
		out[1] = {
			dice = "2d" .. sides,
			damageType = tostring(fallbackType or "piercing"),
			scaleWithGrade = false,
			primary = true
		}
	end

	return out
end

function rpg.IsAreaOnlyWeapon(weaponItem)
	return rpg.WeaponHasTrait(weaponItem, "area")
		or rpg.WeaponHasTrait(weaponItem, "area_cone")
		or rpg.WeaponHasTrait(weaponItem, "area_burst")
		or rpg.WeaponHasTrait(weaponItem, "area_line")
		or rpg.WeaponHasTrait(weaponItem, "blast")
end

function rpg.IsAutomaticWeapon(weaponItem)
	return rpg.WeaponHasTrait(weaponItem, "automatic")
end

--- Assault trait (Spray). Prefer Automatic when a weapon incorrectly has both.
function rpg.IsAssaultWeapon(weaponItem)
	if (!rpg.WeaponHasTrait(weaponItem, "assault")) then
		return false
	end

	if (rpg.WeaponHasTrait(weaponItem, "automatic")) then
		return false
	end

	return true
end

function rpg.IsNonlethalWeapon(weaponItem)
	return rpg.WeaponHasTrait(weaponItem, "nonlethal")
end

function rpg.IsThrownGrenade(weaponItem)
	-- Same rules as throw-burst. Splash alone must never promote a gun into a throwable.
	return rpg.IsThrowBurstWeapon and rpg.IsThrowBurstWeapon(weaponItem) or false
end

--- Prefer SWEP.ixItem (ARC9/Helix link), then inventory class match. Always ResolveItemSfSource.
function rpg.GetEquippedWeaponItem(ply, wep)
	if (!IsValid(ply) or !ply:IsPlayer()) then
		return nil
	end

	wep = IsValid(wep) and wep or ply:GetActiveWeapon()

	if (IsValid(wep) and istable(wep.ixItem) and wep.ixItem.sfCombat != false) then
		return rpg.ResolveItemSfSource and rpg.ResolveItemSfSource(wep.ixItem) or wep.ixItem
	end

	local char = ply:GetCharacter()

	if (!char or !char.GetInventory or !IsValid(wep)) then
		return nil
	end

	local inv = char:GetInventory()

	if (!inv or !inv.GetItems) then
		return nil
	end

	local class = wep:GetClass()
	local fallback = nil

	for _, item in pairs(inv:GetItems() or {}) do
		if (item and item.class == class and item.sfCombat != false) then
			-- Prefer the equipped instance when multiple copies exist.
			if (item.GetData and item:GetData("equip")) then
				return rpg.ResolveItemSfSource and rpg.ResolveItemSfSource(item) or item
			end

			fallback = fallback or item
		end
	end

	if (fallback) then
		return rpg.ResolveItemSfSource and rpg.ResolveItemSfSource(fallback) or fallback
	end

	return nil
end

--- Equipped shield item (weaponCategory shield / sfHardness), even if not active weapon.
function rpg.GetEquippedShieldItem(ply)
	if (!IsValid(ply) or !ply:IsPlayer()) then
		return nil
	end

	local char = ply:GetCharacter()

	if (!char or !char.GetInventory) then
		return nil
	end

	local inv = char:GetInventory()

	if (!inv or !inv.GetItems) then
		return nil
	end

	for _, item in pairs(inv:GetItems() or {}) do
		if (!item or item.sfCombat == false) then
			continue
		end

		local cat = string.lower(tostring(item.weaponCategory or ""))
		local isShield = cat == "shield" or (item.sfHardness != nil) or (item.uniqueID == "shield")

		if (isShield and item.GetData and item:GetData("equip")) then
			return rpg.ResolveItemSfSource and rpg.ResolveItemSfSource(item) or item
		end
	end

	return nil
end

function rpg.PersistWeaponMagazine(wep, clipOverride)
	if (!IsValid(wep)) then
		return
	end

	local item = wep.ixItem

	if (!istable(item) or !item.SetData) then
		return
	end

	local clip = clipOverride
	local forced = clipOverride != nil

	if (clip == nil and wep.Clip1) then
		clip = wep:Clip1()
	end

	-- Only reconcile against LoadedRounds when reading live state. Explicit overrides
	-- (engagement refunds) must not be capped by a stale LoadedRounds value.
	if (!forced and wep.GetLoadedRounds and isfunction(wep.GetLoadedRounds)) then
		local loaded = tonumber(wep:GetLoadedRounds())

		if (loaded and loaded >= 0) then
			clip = math.min(tonumber(clip) or loaded, loaded)
		end
	end

	clip = math.max(0, math.floor(tonumber(clip) or 0))
	item:SetData("ammo", clip)
	hook.Run("Sf2ePersistWeaponMagazine", wep, item, clip)
end

--- Ammo consumed by one trigger pull (ARC9 AmmoPerShot, else 1).
function rpg.GetWeaponAmmoPerShot(wep)
	if (!IsValid(wep)) then
		return 1
	end

	local amount = 1

	if (wep.GetProcessedValue) then
		amount = tonumber(wep:GetProcessedValue("AmmoPerShot", true)) or amount
	elseif (wep.AmmoPerShot != nil) then
		amount = tonumber(wep.AmmoPerShot) or amount
	end

	return math.max(1, math.floor(amount))
end

--- Put rounds back into the active mag after an engagement shot was voided.
function rpg.RefundWeaponMagazineRound(attacker, amount)
	amount = math.max(1, math.floor(tonumber(amount) or 1))

	if (!IsValid(attacker) or !attacker:IsPlayer()) then
		return false
	end

	local wep = attacker:GetActiveWeapon()

	if (!IsValid(wep) or !wep.Clip1 or !wep.SetClip1) then
		return false
	end

	local item = wep.ixItem

	if (istable(item) and (item.isGrenade or item.sfGrenade == true or item.sfCombat == false)) then
		return false
	end

	local clipNow = tonumber(wep:Clip1())

	-- Fists / melee report Clip1 = -1; never invent magazine ammo for them.
	if (!clipNow or clipNow < 0) then
		return false
	end

	local clip = math.max(0, math.floor(clipNow))
	local loaded = clip

	if (wep.GetLoadedRounds) then
		local lr = tonumber(wep:GetLoadedRounds())

		if (lr and lr >= 0) then
			loaded = math.max(loaded, math.floor(lr))
		end
	end

	local restored = loaded + amount
	local maxClip = wep.GetMaxClip1 and tonumber(wep:GetMaxClip1()) or -1

	if (wep.GetCapacity) then
		local cap = tonumber(wep:GetCapacity(false))

		if (cap and cap > 0) then
			maxClip = cap
		end
	end

	if (maxClip and maxClip > 0) then
		restored = math.min(restored, math.floor(maxClip))
	end

	wep:SetClip1(restored)

	if (wep.SetLoadedRounds) then
		wep:SetLoadedRounds(restored)
	end

	if (wep.SetLastLoadedRounds) then
		wep:SetLastLoadedRounds(restored)
	end

	rpg.PersistWeaponMagazine(wep, restored)

	return true
end

--- Players / CENTs that raised-weapon left-click can pull into SF2e combat.
function rpg.IsEngageCombatant(ent)
	if (!IsValid(ent)) then
		return false
	end

	if (rpg.IsCombatUntargetable and rpg.IsCombatUntargetable(ent)) then
		return false
	end

	if (ent:IsPlayer()) then
		return ent:Alive()
	end

	if (ent:GetClass() != "ix_haven_cent") then
		return false
	end

	if (rpg.IsCentDead and rpg.IsCentDead(ent)) then
		return false
	end

	if (rpg.IsCentCorpse and rpg.IsCentCorpse(ent)) then
		return false
	end

	return true
end

local ENGAGE_SKIP_WEAPONS = {
	weapon_physgun = true,
	weapon_physcannon = true,
	gmod_tool = true,
	gmod_camera = true,
	weapon_camera = true,
	weapon_ix_sf2e_combat_tool = true,
	weapon_ix_sf2e_cent_tool = true,
}

--- Sandbox / staff tools never start combat — only real weapons and fists.
function rpg.IsEngageInterceptWeapon(wep)
	if (!IsValid(wep)) then
		return false
	end

	local class = wep:GetClass() or ""

	if (ENGAGE_SKIP_WEAPONS[class]) then
		return false
	end

	-- Catch renamed / workshop variants of the sandbox tools.
	local lower = string.lower(class)

	if (string.find(lower, "physgun", 1, true)
		or string.find(lower, "physcannon", 1, true)
		or string.find(lower, "gmod_tool", 1, true)
		or string.find(lower, "toolgun", 1, true)
		or (string.find(lower, "camera", 1, true) and !string.find(lower, "arc9", 1, true))) then
		return false
	end

	local item = wep.ixItem

	if (istable(item) and item.sfCombat == false) then
		return false
	end

	return true
end

--- Helix raised weapon (or always-raised config). No ammo required.
--- While possessing a CENT, raise state comes from the CENT (R toggle), not the admin's toolgun.
function rpg.CanEngageWithRaisedWeapon(ply)
	if (!IsValid(ply) or !ply:IsPlayer()) then
		return false
	end

	if (!ix.config.Get("havenRpgAttackStartsCombat", true)) then
		return false
	end

	-- Possessing: engage as the CENT when its gun is raised (combat idle).
	if (rpg.IsPossessingCent and rpg.IsPossessingCent(ply) and rpg.GetPossessedCent) then
		local cent = rpg.GetPossessedCent(ply)

		if (!IsValid(cent)) then
			return false
		end

		-- Already in a fight: never steal LMB from Stride / Strike / etc.
		if (ply:GetNWBool("ixSf2eInCombat", false)) then
			return false
		end

		if (SERVER and rpg.combat and rpg.combat.FindForEntity and rpg.combat.FindForEntity(cent)) then
			return false
		end

		if (CLIENT and istable(rpg._combatState) and rpg._combatState.status != "ended") then
			local idx = cent:EntIndex()
			local rows = rpg._combatState.combatants

			if (istable(rows) and (rows[idx] or rows[tostring(idx)])) then
				return false
			end
		end

		-- Out of combat only: explicit R-raise (do not treat combat-id as raised here).
		return cent:GetNWBool("ixCentWepRaised", false) == true
	end

	if (ply:GetNWBool("ixSf2eInCombat", false)) then
		return false
	end

	if (rpg.combat and rpg.combat.FindForEntity and rpg.combat.FindForEntity(ply)) then
		return false
	end

	if (!rpg.IsEngageInterceptWeapon(ply:GetActiveWeapon())) then
		return false
	end

	if (ix.config.Get("weaponAlwaysRaised", false)) then
		return true
	end

	return ply.IsWepRaised and ply:IsWepRaised() == true
end

local ENGAGE_HULL = Vector(28, 28, 28)

local function engageAimFilter(ply)
	if (rpg.GetCentAimFilter and rpg.IsPossessingCent and rpg.IsPossessingCent(ply) and rpg.GetPossessedCent) then
		local cent = rpg.GetPossessedCent(ply)

		if (IsValid(cent)) then
			return rpg.GetCentAimFilter(cent, ply)
		end
	end

	return {ply}
end

--- True if aim is close enough to the entity (body size + generous pad).
function rpg.IsEngageAimOnTarget(ply, ent, opts)
	if (!IsValid(ply) or !rpg.IsEngageCombatant(ent) or ent == ply) then
		return false
	end

	if (rpg.GetPossessedCent and rpg.GetPossessedCent(ply) == ent) then
		return false
	end

	opts = opts or {}

	local eye, aim = rpg.GetEngageEyeAim(ply)
	local center = ent:WorldSpaceCenter()
	local delta = center - eye
	local dist = delta:Length()
	local maxDist = tonumber(opts.maxDist) or 32768

	if (dist < 1 or dist > maxDist) then
		return false
	end

	delta:Normalize()

	local radius = math.max(24, tonumber(ent:BoundingRadius()) or 24)
	-- Degrees of forgiveness: entity angular size + flat pad so distant fists still work.
	local padDeg = tonumber(opts.padDeg) or 6
	local halfAngle = math.deg(math.atan(radius / dist)) + padDeg
	local minDot = math.cos(math.rad(math.Clamp(halfAngle, 4, 35)))

	if (aim:Dot(delta) < minDot) then
		-- Also accept eye/head height aim on tall targets.
		local head = center + Vector(0, 0, radius * 0.35)
		local toHead = head - eye
		local headDist = toHead:Length()

		if (headDist < 1) then
			return false
		end

		toHead:Normalize()

		if (aim:Dot(toHead) < minDot) then
			return false
		end
	end

	local filter = engageAimFilter(ply)
	local los = util.TraceLine({
		start = eye,
		endpos = center,
		filter = filter,
		mask = MASK_SHOT
	})

	local possessed = rpg.GetPossessedCent and rpg.GetPossessedCent(ply)

	if (los.Hit and los.Entity != ent and los.Fraction < 0.995) then
		-- Ignore our own CENT / controller clutter if the filter missed a child piece.
		if (IsValid(possessed) and (los.Entity == possessed or los.Entity == ply)) then
			-- treat as clear
		else
			-- Head LOS fallback when torso is blocked by waist props / desks.
			local head = ent:EyePos()

			if (isvector(head)) then
				los = util.TraceLine({
					start = eye,
					endpos = head,
					filter = filter,
					mask = MASK_SHOT
				})

				if (los.Hit and los.Entity != ent and los.Entity != possessed and los.Entity != ply
					and los.Fraction < 0.995) then
					return false
				end
			else
				return false
			end
		end
	end

	return true
end

--- Eye + aim used for engage / possess soft-aim (CENT eyes while possessing).
function rpg.GetEngageEyeAim(ply)
	if (!IsValid(ply)) then
		return vector_origin, vector_origin
	end

	if (rpg.IsPossessingCent and rpg.IsPossessingCent(ply) and rpg.GetPossessedCent and rpg.GetCentEyePos) then
		local cent = rpg.GetPossessedCent(ply)

		if (IsValid(cent)) then
			local aim = ply:EyeAngles():Forward()

			-- Screen clicker (Strike confirm): aim where the mouse points from CENT eyes.
			if (CLIENT and vgui.CursorVisible()) then
				local mx, my = gui.MousePos()

				if (mx and my) then
					aim = gui.ScreenToVector(mx, my)
				end
			end

			-- Large nudge: player ShootPos sits inside the CENT mesh while possessing.
			return rpg.GetCentEyePos(cent) + aim * 28, aim
		end
	end

	return ply:EyePos(), ply:GetAimVector()
end

--- Soft center-aim: direct/hull hit, else best combatant near crosshair / aim cone.
-- opts.screenPixels — client only (default 96).
function rpg.FindEngageAimTarget(ply, opts)
	if (!IsValid(ply) or !ply:IsPlayer()) then
		return nil
	end

	opts = opts or {}

	local eye, aim = rpg.GetEngageEyeAim(ply)
	local maxDist = tonumber(opts.maxDist) or 32768
	local filter = engageAimFilter(ply)
	local possessed = rpg.GetPossessedCent and rpg.GetPossessedCent(ply)

	local function usable(ent)
		if (!rpg.IsEngageCombatant(ent) or ent == ply or ent == possessed) then
			return false
		end

		if (rpg.IsCombatUntargetable and rpg.IsCombatUntargetable(ent)) then
			return false
		end

		return true
	end

	local tr = util.TraceLine({
		start = eye,
		endpos = eye + aim * maxDist,
		filter = filter,
		mask = MASK_SHOT
	})

	if (usable(tr.Entity)) then
		return tr.Entity, tr
	end

	local hull = util.TraceHull({
		start = eye,
		endpos = eye + aim * maxDist,
		mins = -ENGAGE_HULL,
		maxs = ENGAGE_HULL,
		filter = filter,
		mask = MASK_SHOT
	})

	if (usable(hull.Entity)) then
		return hull.Entity, hull
	end

	local best, bestScore, bestTr

	if (CLIENT) then
		local maxPix = math.max(16, tonumber(opts.screenPixels) or 96)
		local maxPixSqr = maxPix * maxPix
		local cx, cy = ScrW() * 0.5, ScrH() * 0.5
		local possessing = IsValid(possessed)

		local function consider(ent)
			if (!usable(ent)) then
				return
			end

			-- While possessing, LOS from inside the CENT mesh is flaky — prefer screen cone.
			if (!possessing and !rpg.IsEngageAimOnTarget(ply, ent, opts)) then
				return
			end

			if (possessing and rpg.IsEngageAimOnTarget and !rpg.IsEngageAimOnTarget(ply, ent, opts)) then
				-- Still require rough aim alignment even if LOS fails.
				local center = ent:WorldSpaceCenter()
				local delta = center - eye
				local dist = delta:Length()

				if (dist < 1) then
					return
				end

				delta:Normalize()

				local padDeg = tonumber(opts.padDeg) or 14
				local radius = math.max(24, tonumber(ent:BoundingRadius()) or 24)
				local halfAngle = math.deg(math.atan(radius / dist)) + padDeg
				local minDot = math.cos(math.rad(math.Clamp(halfAngle, 4, 40)))

				if (aim:Dot(delta) < minDot) then
					return
				end
			end

			local scr = ent:WorldSpaceCenter():ToScreen()

			if (!scr.visible) then
				return
			end

			local dx = scr.x - cx
			local dy = scr.y - cy
			local distSqr = dx * dx + dy * dy

			if (distSqr > maxPixSqr or (bestScore and distSqr >= bestScore)) then
				return
			end

			best = ent
			bestScore = distSqr
			bestTr = nil
		end

		for _, other in ipairs(player.GetAll()) do
			consider(other)
		end

		for _, cent in ipairs(ents.FindByClass("ix_haven_cent")) do
			consider(cent)
		end
	else
		local function consider(ent)
			if (!usable(ent) or !rpg.IsEngageAimOnTarget(ply, ent, opts)) then
				return
			end

			local center = ent:WorldSpaceCenter()
			local delta = center - eye
			local dist = delta:Length()

			if (dist < 1) then
				return
			end

			delta:Normalize()

			local dot = aim:Dot(delta)

			-- Prefer higher aim alignment.
			if (bestScore and dot <= bestScore) then
				return
			end

			best = ent
			bestScore = dot
			bestTr = nil
		end

		for _, other in ipairs(player.GetAll()) do
			consider(other)
		end

		for _, cent in ipairs(ents.FindByClass("ix_haven_cent")) do
			consider(cent)
		end
	end

	if (IsValid(best)) then
		return best, bestTr
	end

	return nil, tr
end

-- Standing player hull for click aim when PAC / clientside models have no collision.
local STRIKE_PICK_MINS = Vector(-18, -18, 0)
local STRIKE_PICK_MAXS = Vector(18, 18, 72)

--- Strike / combat targeted actions: line/hull trace, then ray-vs-hull + screen soft pick on roster.
-- opts.useMouse — aim from cursor when visible (default true).
-- opts.screenPixels — soft pick radius (default 120).
function rpg.FindCombatStrikeTarget(ply, opts)
	if (!CLIENT or !IsValid(ply) or !ply:IsPlayer()) then
		return nil
	end

	opts = opts or {}

	local eye, aim = rpg.GetEngageEyeAim(ply)
	local maxDist = tonumber(opts.maxDist) or 32768
	local filter = engageAimFilter(ply)
	local possessed = rpg.GetPossessedCent and rpg.GetPossessedCent(ply)
	local aimEnd = eye + aim * maxDist
	local state = istable(rpg._combatState) and rpg._combatState or nil

	local function combatRow(ent)
		if (!IsValid(ent) or !state or !istable(state.combatants)) then
			return nil
		end

		local idx = ent:EntIndex()

		return state.combatants[idx] or state.combatants[tostring(idx)]
	end

	local function usable(ent)
		if (!IsValid(ent) or ent == ply or ent == possessed) then
			return false
		end

		if (rpg.CanCombatTarget and !rpg.CanCombatTarget(ent)) then
			return false
		end

		if (rpg.IsCombatUntargetable and rpg.IsCombatUntargetable(ent)) then
			return false
		end

		local requireRoster = opts.requireCombatant != false

		if (requireRoster) then
			local row = combatRow(ent)

			if (!istable(row) or row.left == true or row.observer == true) then
				return false
			end
		end

		return true
	end

	local tr = util.TraceLine({
		start = eye,
		endpos = aimEnd,
		filter = filter,
		mask = MASK_SHOT
	})

	if (usable(tr.Entity)) then
		return tr.Entity, tr
	end

	local hull = util.TraceHull({
		start = eye,
		endpos = aimEnd,
		mins = -ENGAGE_HULL,
		maxs = ENGAGE_HULL,
		filter = filter,
		mask = MASK_SHOT
	})

	if (usable(hull.Entity)) then
		return hull.Entity, hull
	end

	local list = {}

	if (state and istable(state.combatants)) then
		for idx, row in pairs(state.combatants) do
			if (!istable(row) or row.left == true or row.observer == true) then
				continue
			end

			local entIdx = tonumber(row.entIndex) or tonumber(idx) or 0
			local ent = Entity(entIdx)

			if (IsValid(ent)) then
				list[#list + 1] = ent
			end
		end
	else
		for _, other in ipairs(player.GetAll()) do
			list[#list + 1] = other
		end

		for _, cent in ipairs(ents.FindByClass("ix_haven_cent")) do
			list[#list + 1] = cent
		end
	end

	local losOpts = {padDeg = tonumber(opts.padDeg) or 12, maxDist = maxDist}
	local best, bestMetric

	for _, ent in ipairs(list) do
		if (!usable(ent)) then
			continue
		end

		local origin = ent:GetPos()
		local ang = ent:IsPlayer() and Angle(0, ent:EyeAngles().y, 0) or ent:GetAngles()
		local hitPos = select(1, util.IntersectRayWithOBB(eye, aimEnd, origin, ang, STRIKE_PICK_MINS, STRIKE_PICK_MAXS))

		if (isvector(hitPos)) then
			if (rpg.IsEngageAimOnTarget and !rpg.IsEngageAimOnTarget(ply, ent, losOpts)) then
				continue
			end

			local metric = eye:DistToSqr(hitPos)

			if (!bestMetric or metric < bestMetric) then
				best = ent
				bestMetric = metric
			end
		end
	end

	if (IsValid(best)) then
		return best, tr
	end

	local maxPix = math.max(16, tonumber(opts.screenPixels) or 120)
	local maxPixSqr = maxPix * maxPix
	local cx, cy = ScrW() * 0.5, ScrH() * 0.5

	if (opts.useMouse != false and vgui.CursorVisible()) then
		local mx, my = gui.MousePos()

		if (mx and my) then
			cx, cy = mx, my
		end
	end

	local function screenPoints(ent)
		local points = {ent:WorldSpaceCenter()}

		if (ent:IsPlayer()) then
			points[#points + 1] = ent:EyePos()
			points[#points + 1] = ent:GetPos() + Vector(0, 0, 40)
		end

		return points
	end

	for _, ent in ipairs(list) do
		if (!usable(ent)) then
			continue
		end

		if (rpg.IsEngageAimOnTarget and !rpg.IsEngageAimOnTarget(ply, ent, losOpts)) then
			continue
		end

		local nearestSqr

		for _, pt in ipairs(screenPoints(ent)) do
			if (!isvector(pt)) then
				continue
			end

			local scr = pt:ToScreen()

			if (!scr.visible) then
				continue
			end

			local dx = scr.x - cx
			local dy = scr.y - cy
			local distSqr = dx * dx + dy * dy

			if (distSqr <= maxPixSqr and (!nearestSqr or distSqr < nearestSqr)) then
				nearestSqr = distSqr
			end
		end

		if (nearestSqr and (!bestMetric or nearestSqr < bestMetric)) then
			best = ent
			bestMetric = nearestSqr
		end
	end

	if (IsValid(best)) then
		return best, tr
	end

	return nil, tr
end

-- Helix GetData / some SWEP getters can return *no* values. Nesting that in
-- tonumber(...) passes zero args and errors: bad argument #1 (value expected).
local function asNumber(value)
	if (value == nil) then
		return nil
	end

	return tonumber(value)
end

--- Loaded rounds available for combat expend (munitions module / item ammo / Clip1).
--- Returns -1 when the weapon has no magazine economy (fists, melee, etc).
function rpg.GetWeaponAmmoAvailable(attacker, weaponItem)
	if (!IsValid(attacker) or !attacker:IsPlayer()) then
		return -1
	end

	if (rpg.IsThrownGrenade and rpg.IsThrownGrenade(weaponItem)) then
		return -1
	end

	local wep = attacker:GetActiveWeapon()

	-- Titan / munitions-module SWEPs: Clip1 and Helix item ammo are mirrors that
	-- SyncClipFromMunitionsBearer restores every Think. The bearer is authoritative.
	if (IsValid(wep) and wep.GetHavensBearerRounds) then
		local rounds = asNumber(wep:GetHavensBearerRounds())

		if (rounds != nil) then
			return math.max(0, math.floor(rounds))
		end
	end

	-- Helix item ammo is source of truth for ARC9 packs / belts (Clip1 often lies).
	if (istable(weaponItem) and weaponItem.GetData) then
		local ammo = asNumber(weaponItem:GetData("ammo", nil))

		if (ammo == nil and weaponItem.sfMagazine != nil) then
			ammo = asNumber(weaponItem.sfMagazine)
		end

		if (ammo != nil and ammo >= 0) then
			return math.floor(ammo)
		end
	end

	if (IsValid(wep) and wep.Clip1) then
		local clip = asNumber(wep:Clip1())

		if (clip and clip >= 0) then
			local available = math.floor(clip)

			if (wep.GetLoadedRounds) then
				local loaded = asNumber(wep:GetLoadedRounds())

				if (loaded and loaded >= 0) then
					-- Trust the lower of clip/loaded so ghost ARC9 rounds cannot inflate.
					available = math.min(available, math.floor(loaded))
				end
			end

			return available
		end
	end

	return -1
end

function rpg.CanExpendWeaponAmmo(attacker, weaponItem, amount)
	amount = math.floor(tonumber(amount) or 0)

	if (amount <= 0) then
		return true
	end

	if (!IsValid(attacker) or !attacker:IsPlayer()) then
		return true
	end

	if (rpg.IsThrownGrenade and rpg.IsThrownGrenade(weaponItem)) then
		return true
	end

	local available = rpg.GetWeaponAmmoAvailable(attacker, weaponItem)

	-- No magazine economy (fists / Clip1 = -1).
	if (available < 0) then
		return true
	end

	if (available < amount) then
		return false, "Not enough ammo loaded (" .. available .. "/" .. amount .. "). Reload first."
	end

	return true
end

local function applyMagazineLeft(wep, left)
	if (!IsValid(wep)) then
		return
	end

	left = math.max(0, math.floor(tonumber(left) or 0))

	if (wep.SetClip1) then
		wep:SetClip1(left)
	end

	if (wep.SetLoadedRounds) then
		wep:SetLoadedRounds(left)
	end

	if (wep.SetLastLoadedRounds) then
		wep:SetLastLoadedRounds(left)
	end

	-- ARC9 belt/minigun RestoreClip can undo SetClip1 on later ticks — reassert briefly.
	if (wep.ARC9) then
		local entIndex = wep:EntIndex()

		for _, delay in ipairs({0, 0.05, 0.12, 0.25}) do
			timer.Simple(delay, function()
				local live = Entity(entIndex)

				if (!IsValid(live) or !live.SetClip1) then
					return
				end

				live:SetClip1(left)

				if (live.SetLoadedRounds) then
					live:SetLoadedRounds(left)
				end

				if (live.SetLastLoadedRounds) then
					live:SetLastLoadedRounds(left)
				end
			end)
		end
	end

	rpg.PersistWeaponMagazine(wep, left)
end

function rpg.TryExpendMagazine(attacker, weaponItem, amount)
	amount = math.floor(tonumber(amount) or 1)

	if (amount <= 0) then
		return true
	end

	if (!IsValid(attacker) or !attacker:IsPlayer()) then
		return true
	end

	local wep = attacker:GetActiveWeapon()

	if (!IsValid(wep)) then
		return false
	end

	-- Thrown / consumable grenades: no clip economy required.
	if (rpg.IsThrownGrenade(weaponItem)) then
		return true
	end

	local ok = rpg.CanExpendWeaponAmmo(attacker, weaponItem, amount)

	if (!ok) then
		return false
	end

	-- Munitions-module weapons (Titan): call TakeAmmo so the bearer loses rounds.
	-- SetClip1 alone is undone by SyncClipFromMunitionsBearer on the next Think.
	if (wep.GetHavensBearerRounds and wep.TakeAmmo) then
		local rounds = math.max(0, math.floor(asNumber(wep:GetHavensBearerRounds()) or 0))

		if (rounds < amount) then
			return false
		end

		wep:TakeAmmo(amount)

		local left = math.max(0, rounds - amount)

		if (istable(weaponItem) and weaponItem.SetData) then
			weaponItem:SetData("ammo", left)
		end

		return true
	end

	-- Prefer Helix item ammo when present (ARC9 packs / belts often fight Clip1).
	if (istable(weaponItem) and weaponItem.GetData and weaponItem.SetData) then
		local ammo = asNumber(weaponItem:GetData("ammo", nil))

		if (ammo == nil and weaponItem.sfMagazine != nil) then
			ammo = asNumber(weaponItem.sfMagazine)
		end

		if (ammo != nil and ammo >= 0) then
			ammo = math.floor(ammo)

			if (ammo < amount) then
				return false
			end

			local left = math.max(0, ammo - amount)
			weaponItem:SetData("ammo", left)
			applyMagazineLeft(wep, left)

			return true
		end
	end

	if (wep.Clip1 and wep.SetClip1) then
		local clip = asNumber(wep:Clip1())

		if (clip and clip >= 0) then
			local available = clip

			if (wep.GetLoadedRounds) then
				local loaded = asNumber(wep:GetLoadedRounds())

				if (loaded and loaded >= 0) then
					available = math.min(available, loaded)
				end
			end

			if (available < amount) then
				return false
			end

			local left = math.max(0, math.floor(available - amount))
			applyMagazineLeft(wep, left)

			return true
		end
	end

	-- Amount was required but no magazine source could pay it.
	return false
end

-- Weapon groups: hasRanged / hasMelee defaults. Items may override.
-- sfMelee = native melee weapon (knife, club). Guns are not sfMelee.
-- Bayonet (item/instance/trait) grants a real melee Strike. Otherwise melee with a
-- ranged weapon is Improvised Strike (1d6 B, -2).
rpg.SF_WEAPON_GROUPS = rpg.SF_WEAPON_GROUPS or {
	rifle = {hasRanged = true, hasMelee = true, improvisedMelee = true},
	pistol = {hasRanged = true, hasMelee = true, improvisedMelee = true},
	knife = {hasRanged = false, hasMelee = true, nativeMelee = true},
	grenade = {hasRanged = true, hasMelee = true, improvisedMelee = true, throwBurst = true},
	special = {hasRanged = true, hasMelee = true, improvisedMelee = true},
	club = {hasRanged = false, hasMelee = true, nativeMelee = true},
	sword = {hasRanged = false, hasMelee = true, nativeMelee = true},
}

rpg.IMPROVISED_STRIKE_DAMAGE = "1d6"
rpg.IMPROVISED_STRIKE_DAMAGE_TYPE = "bludgeoning"
rpg.IMPROVISED_STRIKE_ATTACK_PENALTY = -2
-- SF2e fist default (Organic). Inorganic fists are 1d6 with Parry instead of Agile/Nonlethal.
rpg.UNARMED_STRIKE_DAMAGE = "1d4"
rpg.UNARMED_STRIKE_DAMAGE_TYPE = "bludgeoning"
rpg.DEFAULT_SPLASH_BURST_FEET = 5

--- "organic" | "inorganic". Defaults to Organic (SF2e fist); CENTs count as Inorganic.
function rpg.GetUnarmedAncestryKind(character, opts)
	opts = opts or {}

	if (character and rpg.IsInorganicAncestry and rpg.IsInorganicAncestry(character)) then
		return "inorganic"
	end

	if (character and rpg.IsOrganicAncestry and rpg.IsOrganicAncestry(character)) then
		return "organic"
	end

	if (opts.isCent == true) then
		return "inorganic"
	end

	return "organic"
end

--- Synthetic weapon table so Strike reuses finesse / agile / nonlethal / parry trait code.
function rpg.GetUnarmedWeaponItem(character, opts)
	local kind = rpg.GetUnarmedAncestryKind(character, opts)

	if (kind == "inorganic") then
		return {
			_unarmedSynthetic = true,
			uniqueID = "unarmed_inorganic",
			name = "Unarmed Strike",
			sfCategory = "unarmed",
			sfGroup = "brawling",
			sfMelee = true,
			sfDamage = "1d6",
			sfDamageType = "bludgeoning",
			sfRange = 5,
			sfReload = 0,
			sfTraits = {"parry", "finesse", "unarmed"},
			sfCombat = true,
			unarmedKind = "inorganic",
		}
	end

	return {
		_unarmedSynthetic = true,
		uniqueID = "unarmed_organic",
		name = "Unarmed Strike",
		sfCategory = "unarmed",
		sfGroup = "brawling",
		sfMelee = true,
		sfDamage = "1d4",
		sfDamageType = "bludgeoning",
		sfRange = 5,
		sfReload = 0,
		sfTraits = {"agile", "finesse", "nonlethal", "unarmed"},
		sfCombat = true,
		unarmedKind = "organic",
	}
end

function rpg.IsUnarmedWeaponItem(weaponItem)
	return istable(weaponItem) and weaponItem._unarmedSynthetic == true
end

--- Split / extra damage (optional). Primary `sfDamage` still gets grade die scaling.
--- Extras default to NOT scaling with Exceptional+ so they stay a small rider.
--- Examples:
---   ITEM.sfExtraDamage = "1d4"
---   ITEM.sfExtraDamageType = "fire"
---   ITEM.sfExtraDamage = { {damage = "1d4", damageType = "fire"}, {damage = "1d4", damageType = "electricity"} }
--- Opt-in grade scaling on a rider: scaleWithGrade = true on that entry.

local function readInstanceData(weaponItem, key, default)
	if (istable(weaponItem) and isfunction(weaponItem.GetData)) then
		local value = weaponItem:GetData(key, nil)

		if (value != nil) then
			return value
		end
	end

	if (istable(weaponItem) and weaponItem[key] != nil) then
		return weaponItem[key]
	end

	return default
end

local function normalizeDamagePart(entry, fallbackType, scaleDefault)
	if (isstring(entry) and entry != "") then
		return {
			dice = entry,
			damageType = tostring(fallbackType or "piercing"),
			scaleWithGrade = scaleDefault == true
		}
	end

	if (!istable(entry)) then
		return nil
	end

	local dice = entry.damage or entry.dice or entry.sfDamage

	if (dice == nil or tostring(dice) == "") then
		return nil
	end

	local scale = entry.scaleWithGrade

	if (scale == nil) then
		scale = scaleDefault == true
	end

	return {
		dice = tostring(dice),
		damageType = tostring(entry.damageType or entry.type or entry.sfDamageType or fallbackType or "piercing"),
		scaleWithGrade = scale == true,
		primary = entry.primary == true
	}
end

--- Raw extra damage entries for a strike mode. Never includes the primary die.
function rpg.GetWeaponExtraDamageEntries(weaponItem, mode)
	if (!istable(weaponItem)) then
		return {}
	end

	mode = mode or "ranged"
	local raw = weaponItem.sfExtraDamage
	local fallbackType = weaponItem.sfExtraDamageType or weaponItem.sfDamageType or "fire"

	if (mode == "melee" and weaponItem.sfMeleeExtraDamage != nil) then
		raw = weaponItem.sfMeleeExtraDamage
		fallbackType = weaponItem.sfMeleeExtraDamageType or weaponItem.sfMeleeDamageType or fallbackType
	elseif (mode == "ranged" and weaponItem.sfRangedExtraDamage != nil) then
		raw = weaponItem.sfRangedExtraDamage
		fallbackType = weaponItem.sfRangedExtraDamageType or weaponItem.sfRangedDamageType or fallbackType
	elseif (mode == "bayonet" and weaponItem.sfBayonetExtraDamage != nil) then
		raw = weaponItem.sfBayonetExtraDamage
		fallbackType = weaponItem.sfBayonetExtraDamageType or weaponItem.sfBayonetDamageType or fallbackType
	elseif (mode == "improvised") then
		-- Improvised Strike stays plain B; ignore weapon riders.
		return {}
	end

	if (raw == nil) then
		return {}
	end

	local list = {}

	if (isstring(raw) or (istable(raw) and (raw.damage or raw.dice or raw.sfDamage))) then
		local part = normalizeDamagePart(raw, fallbackType, false)

		if (part) then
			list[1] = part
		end
	elseif (istable(raw)) then
		for _, entry in ipairs(raw) do
			local part = normalizeDamagePart(entry, fallbackType, false)

			if (part) then
				list[#list + 1] = part
			end
		end
	end

	return list
end

--- Full damage part list for resolve / tooltips.
--- opts.damage / opts.damageType / opts.mode / opts.improvised / opts.applyGrade
function rpg.GetWeaponDamageParts(weaponItem, opts)
	opts = opts or {}
	local mode = opts.mode or "ranged"
	local improvised = opts.improvised == true
	local primaryDice = tostring(opts.damage or (weaponItem and weaponItem.sfDamage) or "1d6")
	local primaryType = tostring(opts.damageType or (weaponItem and weaponItem.sfDamageType) or "piercing")
	local applyGrade = opts.applyGrade != false and !improvised
	local parts = {
		{
			dice = primaryDice,
			damageType = primaryType,
			scaleWithGrade = applyGrade,
			primary = true
		}
	}

	if (!improvised) then
		for _, extra in ipairs(rpg.GetWeaponExtraDamageEntries(weaponItem, mode)) do
			parts[#parts + 1] = {
				dice = extra.dice,
				damageType = extra.damageType,
				scaleWithGrade = extra.scaleWithGrade == true,
				primary = false
			}
		end
	end

	if (applyGrade and istable(weaponItem) and rpg.ApplyGradeDamageDice) then
		for _, part in ipairs(parts) do
			if (part.scaleWithGrade) then
				part.dice = rpg.ApplyGradeDamageDice(part.dice, weaponItem)
			end
		end
	end

	return parts
end

--- rollFn(diceExpr) -> number. Returns total, ordered {type, amount} chunks, and type->amount map.
function rpg.RollDamageParts(parts, rollFn)
	local total = 0
	local chunks = {}
	local byType = {}

	if (!isfunction(rollFn)) then
		return 0, chunks, byType
	end

	for _, part in ipairs(parts or {}) do
		local amount = math.max(0, math.floor(tonumber(rollFn(part.dice)) or 0))

		if (amount > 0) then
			local dmgType = tostring(part.damageType or "damage")
			total = total + amount
			byType[dmgType] = (byType[dmgType] or 0) + amount
			chunks[#chunks + 1] = {damageType = dmgType, amount = amount, primary = part.primary == true}
		end
	end

	return total, chunks, byType
end

--- Fold flat bonuses (Str, precision, etc.) into the primary chunk so the printed
--- total matches the parenthetical split.
function rpg.FormatDamageBreakdown(total, chunks, fallbackType)
	total = math.floor(tonumber(total) or 0)

	if (total <= 0) then
		return "0"
	end

	if (!istable(chunks) or #chunks == 0) then
		return string.format("%d %s", total, tostring(fallbackType or "damage"))
	end

	local display = {}
	local chunkSum = 0

	for _, chunk in ipairs(chunks) do
		local amount = math.floor(tonumber(chunk.amount) or 0)
		display[#display + 1] = {
			damageType = tostring(chunk.damageType or fallbackType or "damage"),
			amount = amount,
			primary = chunk.primary == true
		}
		chunkSum = chunkSum + amount
	end

	local leftover = total - chunkSum

	if (leftover != 0) then
		local primaryIdx = 1

		for i, chunk in ipairs(display) do
			if (chunk.primary) then
				primaryIdx = i
				break
			end
		end

		display[primaryIdx].amount = display[primaryIdx].amount + leftover
	end

	if (#display == 1) then
		return string.format("%d %s", display[1].amount, display[1].damageType)
	end

	local bits = {}

	for _, chunk in ipairs(display) do
		bits[#bits + 1] = string.format("%d %s", chunk.amount, chunk.damageType)
	end

	return string.format("%d (%s)", total, table.concat(bits, " + "))
end

---------------------------------------------------------------------------
-- On-hit conditions + persistent damage riders (weapons / grenades).
-- ITEM.sfOnHit = { {condition = "stupefied", value = 1, on = "failure"} }
-- ITEM.sfPersistentDamage = "1d6" + ITEM.sfPersistentDamageType = "bleed"
--   or { {damage = "1d6", damageType = "bleed", on = "failure"} }
-- Gate `on` (attack): hit, critical, miss, critical_failure, always
-- Gate `on` (save):   failure, critical_failure, success, critical_success, hit, always
-- Default gate: hit for attacks, failure for saves.
---------------------------------------------------------------------------

function rpg.NormalizeEffectGate(on)
	local gate = string.lower(tostring(on or "")):gsub("%s+", "_"):gsub("%-", "_")

	if (gate == "" or gate == "nil") then
		return nil
	end

	if (gate == "crit" or gate == "critical_hit" or gate == "crit_hit") then
		return "critical"
	end

	if (gate == "crit_fail" or gate == "crit_failure" or gate == "critical_fail") then
		return "critical_failure"
	end

	if (gate == "crit_success" or gate == "critical_success") then
		return "critical_success"
	end

	if (gate == "any" or gate == "all") then
		return "always"
	end

	if (gate == "fail") then
		return "failure"
	end

	return gate
end

--- kind = "attack" (Strike) or "save" (Area Fire / Throw / Auto-Fire / Spray).
function rpg.EffectGateMatches(gate, degree, kind)
	degree = tonumber(degree)

	if (degree == nil) then
		return false
	end

	gate = rpg.NormalizeEffectGate(gate)

	if (!gate) then
		gate = (kind == "save") and "failure" or "hit"
	end

	if (gate == "always") then
		return true
	end

	if (kind == "save") then
		if (gate == "failure" or gate == "fail") then
			return degree <= 1
		end

		if (gate == "critical_failure") then
			return degree <= 0
		end

		if (gate == "failure_only") then
			return degree == 1
		end

		if (gate == "success") then
			return degree >= 2
		end

		if (gate == "critical_success") then
			return degree >= 3
		end

		-- "hit" on a save = took damage from a basic save (not crit success).
		if (gate == "hit") then
			return degree <= 2
		end

		return false
	end

	-- Attack roll gates.
	if (gate == "hit" or gate == "success") then
		return degree >= 2
	end

	if (gate == "critical") then
		return degree >= 3
	end

	if (gate == "miss" or gate == "failure") then
		return degree <= 1
	end

	if (gate == "critical_failure") then
		return degree <= 0
	end

	return false
end

local function asEffectList(raw)
	if (raw == nil) then
		return {}
	end

	if (istable(raw) and (raw.condition or raw.damage or raw.dice or raw.sfDamage or raw.persistent)) then
		return {raw}
	end

	if (isstring(raw) and raw != "") then
		return {raw}
	end

	if (istable(raw)) then
		local list = {}

		for _, entry in ipairs(raw) do
			list[#list + 1] = entry
		end

		return list
	end

	return {}
end

function rpg.GetWeaponOnHitEffects(weaponItem)
	if (!istable(weaponItem)) then
		return {}
	end

	local list = {}

	for _, entry in ipairs(asEffectList(weaponItem.sfOnHit or weaponItem.sfEffects)) do
		if (isstring(entry)) then
			list[#list + 1] = {
				condition = string.lower(entry),
				value = true,
				on = nil
			}
		elseif (istable(entry) and (entry.condition or entry.id or entry.effect)) then
			local condition = string.lower(tostring(entry.condition or entry.id or entry.effect))
			local value = entry.value

			if (value == nil) then
				value = entry.level or entry.amount or true
			end

			list[#list + 1] = {
				condition = condition,
				value = value,
				on = rpg.NormalizeEffectGate(entry.on or entry.when or entry.gate),
				rounds = tonumber(entry.rounds or entry.duration or entry.durationRounds)
			}
		end
	end

	return list
end

function rpg.GetWeaponPersistentDamageEffects(weaponItem)
	if (!istable(weaponItem)) then
		return {}
	end

	local raw = weaponItem.sfPersistentDamage or weaponItem.sfPersistent
	local fallbackType = weaponItem.sfPersistentDamageType or weaponItem.sfPersistentType or "bleed"
	local list = {}

	if (raw == nil) then
		return list
	end

	if (isstring(raw) and raw != "") then
		list[1] = {
			damage = raw,
			damageType = tostring(fallbackType),
			on = rpg.NormalizeEffectGate(weaponItem.sfPersistentDamageOn or weaponItem.sfPersistentOn)
		}

		return list
	end

	for _, entry in ipairs(asEffectList(raw)) do
		if (isstring(entry) and entry != "") then
			list[#list + 1] = {
				damage = entry,
				damageType = tostring(fallbackType),
				on = nil
			}
		elseif (istable(entry)) then
			local dice = entry.damage or entry.dice or entry.sfDamage

			if (dice != nil and tostring(dice) != "") then
				list[#list + 1] = {
					damage = tostring(dice),
					damageType = tostring(entry.damageType or entry.type or entry.sfDamageType or fallbackType),
					on = rpg.NormalizeEffectGate(entry.on or entry.when or entry.gate)
				}
			end
		end
	end

	return list
end

local function persistentAverage(dice)
	local n, sides = string.match(tostring(dice or ""), "^(%d+)d(%d+)$")

	n, sides = tonumber(n) or 1, tonumber(sides) or 6

	return n * (sides + 1) * 0.5
end

--- Same damage type: keep the stronger expression (SF2e-ish).
function rpg.AddPersistentDamage(combatant, entry)
	if (!istable(combatant) or !istable(entry)) then
		return false
	end

	local dice = tostring(entry.damage or entry.dice or "")
	local dmgType = tostring(entry.damageType or entry.type or "bleed")

	if (dice == "") then
		return false
	end

	combatant.persistentDamage = combatant.persistentDamage or {}

	local avg = persistentAverage(dice)

	for i, existing in ipairs(combatant.persistentDamage) do
		if (tostring(existing.damageType or "") == dmgType) then
			if (avg >= persistentAverage(existing.damage)) then
				combatant.persistentDamage[i] = {
					damage = dice,
					damageType = dmgType,
					source = entry.source
				}
			end

			return true
		end
	end

	combatant.persistentDamage[#combatant.persistentDamage + 1] = {
		damage = dice,
		damageType = dmgType,
		source = entry.source
	}

	return true
end

function rpg.FormatOnHitEffectLabel(entry)
	if (!istable(entry)) then
		return nil
	end

	local name = tostring(entry.condition or "?")
	local value = entry.value
	local gate = entry.on and (" on " .. tostring(entry.on)) or ""

	if (value == true or value == nil) then
		return name .. gate
	end

	return string.format("%s %s%s", name, tostring(value), gate)
end

function rpg.FormatPersistentEffectLabel(entry)
	if (!istable(entry)) then
		return nil
	end

	local gate = entry.on and (" on " .. tostring(entry.on)) or ""

	return string.format("persistent %s %s%s", tostring(entry.damage), tostring(entry.damageType or "bleed"), gate)
end

function rpg.GetWeaponGroupId(weaponItem)
	if (!istable(weaponItem)) then
		return nil
	end

	local group = string.lower(tostring(weaponItem.sfGroup or ""))

	if (group != "" and rpg.SF_WEAPON_GROUPS[group]) then
		return group
	end

	local cat = string.lower(tostring(weaponItem.weaponCategory or ""))
	local aliased = rpg.SF_WEAPON_CATEGORY_ALIASES and rpg.SF_WEAPON_CATEGORY_ALIASES[cat]
	local profile = aliased and rpg.SF_WEAPON_DEFAULTS and rpg.SF_WEAPON_DEFAULTS[aliased]

	if (profile and profile.sfGroup) then
		return string.lower(tostring(profile.sfGroup))
	end

	if (rpg.SF_WEAPON_DEFAULTS and rpg.SF_WEAPON_DEFAULTS[cat] and rpg.SF_WEAPON_DEFAULTS[cat].sfGroup) then
		return string.lower(tostring(rpg.SF_WEAPON_DEFAULTS[cat].sfGroup))
	end

	return group != "" and group or nil
end

function rpg.GetWeaponGroupProfile(weaponItem)
	local groupId = rpg.GetWeaponGroupId(weaponItem)

	return (groupId and rpg.SF_WEAPON_GROUPS[groupId]) or nil
end

function rpg.WeaponHasBayonet(weaponItem)
	if (!istable(weaponItem)) then
		return false
	end

	local dataFlag = readInstanceData(weaponItem, "bayonet", nil)

	if (dataFlag == true or dataFlag == 1 or dataFlag == "1") then
		return true
	end

	if (weaponItem.sfBayonet == true) then
		return true
	end

	return rpg.WeaponHasTrait and rpg.WeaponHasTrait(weaponItem, "bayonet") or false
end

function rpg.GetWeaponReachFeet(weaponItem)
	local reach = tonumber(readInstanceData(weaponItem, "sfReach", nil))
		or tonumber(weaponItem and weaponItem.sfReach)

	return math.max(5, math.floor(reach or 5))
end

function rpg.IsThrowBurstWeapon(weaponItem)
	if (!istable(weaponItem) or weaponItem.sfCombat == false) then
		return false
	end

	-- Require real booleans — a personalized string leftover must not count as a grenade.
	if (weaponItem.sfGrenade == true or weaponItem.isGrenade == true) then
		return true
	end

	if (rpg.WeaponHasTrait and rpg.WeaponHasTrait(weaponItem, "grenade")) then
		return true
	end

	local group = rpg.GetWeaponGroupProfile(weaponItem)

	if (group and group.throwBurst) then
		return true
	end

	local burstRadius = tonumber(weaponItem.sfBurstRadius) or 0

	-- Thrown + splash/blast: Area Fire as a burst within the first range increment.
	if (rpg.WeaponHasTrait and rpg.WeaponHasTrait(weaponItem, "thrown")) then
		return rpg.WeaponHasTrait(weaponItem, "splash")
			or rpg.WeaponHasTrait(weaponItem, "blast")
			or burstRadius > 0
	end

	return false
end

function rpg.IsBurstAreaWeapon(weaponItem)
	if (!istable(weaponItem)) then
		return false
	end

	if (rpg.IsThrowBurstWeapon(weaponItem)) then
		return true
	end

	if (rpg.WeaponHasTrait and rpg.WeaponHasTrait(weaponItem, "area_burst")) then
		return true
	end

	if (rpg.WeaponHasTrait and rpg.WeaponHasTrait(weaponItem, "blast")) then
		return true
	end

	-- Explicit cone/line Area weapons are never treated as bursts.
	if (rpg.WeaponHasTrait and (rpg.WeaponHasTrait(weaponItem, "area_cone") or rpg.WeaponHasTrait(weaponItem, "area_line"))) then
		return false
	end

	-- Radius 0 / nil must not promote a normal gun into Area Fire.
	return (tonumber(weaponItem.sfBurstRadius) or 0) > 0
end

function rpg.GetWeaponBurstRadiusFeet(weaponItem)
	local explicit = tonumber(readInstanceData(weaponItem, "sfBurstRadius", nil))
		or tonumber(weaponItem and weaponItem.sfBurstRadius)

	if (explicit and explicit > 0) then
		return math.max(5, math.floor(explicit))
	end

	if (rpg.WeaponHasTrait and rpg.WeaponHasTrait(weaponItem, "splash")) then
		return rpg.DEFAULT_SPLASH_BURST_FEET or 5
	end

	if (rpg.WeaponHasTrait and rpg.WeaponHasTrait(weaponItem, "blast")) then
		return 10
	end

	if (rpg.IsThrowBurstWeapon(weaponItem)) then
		return rpg.DEFAULT_SPLASH_BURST_FEET or 5
	end

	return 5
end

function rpg.GetWeaponRangeFeet(weaponItem)
	return math.max(5, math.floor(tonumber(weaponItem and weaponItem.sfRange) or 30))
end

--- Primary Strike button mode for the equipped weapon.
--- "unarmed" | "ranged" | "melee" | "improvised" | "blocked_area"
--- Guns stay "ranged" even with a bayonet (bayonet is the melee profile when used as melee).
--- Throw-burst grenades are Improvised Strike only (no ranged Strike).
function rpg.GetWeaponStrikeMode(weaponItem)
	if (!istable(weaponItem) or (rpg.IsUnarmedWeaponItem and rpg.IsUnarmedWeaponItem(weaponItem))) then
		return "unarmed"
	end

	if (rpg.IsAreaOnlyWeapon and rpg.IsAreaOnlyWeapon(weaponItem) and !rpg.IsThrowBurstWeapon(weaponItem)) then
		return "blocked_area"
	end

	if (rpg.IsThrowBurstWeapon(weaponItem)) then
		return "improvised"
	end

	if (weaponItem.sfMelee == true) then
		return "melee"
	end

	local cat = string.lower(tostring(weaponItem.weaponCategory or ""))
	local norm = rpg.NormalizeWeaponCategory and rpg.NormalizeWeaponCategory(cat) or cat

	if (norm == "melee" or cat == "melee") then
		return "melee"
	end

	local group = rpg.GetWeaponGroupProfile(weaponItem)

	if (group and group.nativeMelee) then
		return "melee"
	end

	if (group and group.hasRanged) then
		return "ranged"
	end

	if (tonumber(weaponItem.sfRange) and tonumber(weaponItem.sfRange) > 5) then
		return "ranged"
	end

	return "improvised"
end

function rpg.WeaponStrikeIsImprovised(weaponItem)
	-- Empty hands are Unarmed, not Improvised (Improvised = bashing with a non-melee weapon).
	if (!istable(weaponItem)) then
		return false
	end

	return rpg.GetWeaponStrikeMode(weaponItem) == "improvised"
end

function rpg.WeaponStrikeIsUnarmed(weaponItem)
	return !istable(weaponItem) or (rpg.IsUnarmedWeaponItem and rpg.IsUnarmedWeaponItem(weaponItem))
end

--- HUD / tip label for the Strike button.
function rpg.GetStrikeActionLabel(weaponItem, character)
	if (rpg.WeaponStrikeIsUnarmed(weaponItem) or rpg.IsUnarmedWeaponItem(weaponItem)) then
		return "Unarmed Strike", {"Unarmed", "Strike"}
	end

	if (rpg.WeaponStrikeIsImprovised(weaponItem)) then
		return "Improvised Strike", {"Improvised", "Strike"}
	end

	return "Strike", nil
end

--- True when empty hands / synthetic fists can use the Parry action (+1 AC).
function rpg.CanParryWith(weaponItem, character)
	if (!rpg.WeaponHasTrait or !rpg.WeaponHasTrait(weaponItem, "parry")) then
		return false
	end

	if (!character or !rpg.GetWeaponProfRank) then
		return true
	end

	local cat = tostring(weaponItem.sfCategory or "unarmed")
	local rank = rpg.GetWeaponProfRank(character, cat) or 0

	return rank >= (rpg.RANK_TRAINED or 1)
end

--- Melee profile when clubbing / bayoneting with a weapon that is not a native melee arm.
function rpg.GetWeaponMeleeStrikeProfile(weaponItem)
	local reach = rpg.GetWeaponReachFeet(weaponItem)

	if (rpg.WeaponHasBayonet(weaponItem)) then
		return {
			mode = "bayonet",
			isMelee = true,
			improvised = false,
			attackPenalty = 0,
			damage = tostring(readInstanceData(weaponItem, "sfBayonetDamage", nil)
				or (weaponItem and weaponItem.sfBayonetDamage)
				or (weaponItem and weaponItem.sfMeleeDamage)
				or "1d6"),
			damageType = tostring(readInstanceData(weaponItem, "sfBayonetDamageType", nil)
				or (weaponItem and weaponItem.sfBayonetDamageType)
				or (weaponItem and weaponItem.sfMeleeDamageType)
				or "piercing"),
			reachFeet = reach,
			rangeFeet = reach,
		}
	end

	return {
		mode = "improvised",
		isMelee = true,
		improvised = true,
		attackPenalty = rpg.IMPROVISED_STRIKE_ATTACK_PENALTY or -2,
		damage = rpg.IMPROVISED_STRIKE_DAMAGE or "1d6",
		damageType = rpg.IMPROVISED_STRIKE_DAMAGE_TYPE or "bludgeoning",
		reachFeet = reach,
		rangeFeet = reach,
	}
end

function rpg.GetWeaponStrikeProfile(weaponItem)
	local mode = rpg.GetWeaponStrikeMode(weaponItem)

	if (mode == "unarmed") then
		local reach = 5
		local item = istable(weaponItem) and weaponItem or nil

		return {
			mode = "unarmed",
			isMelee = true,
			improvised = false,
			unarmed = true,
			unarmedKind = item and item.unarmedKind or nil,
			attackPenalty = 0,
			damage = tostring((item and item.sfDamage) or rpg.UNARMED_STRIKE_DAMAGE or "1d4"),
			damageType = tostring((item and item.sfDamageType) or rpg.UNARMED_STRIKE_DAMAGE_TYPE or "bludgeoning"),
			traits = (item and istable(item.sfTraits) and item.sfTraits)
				or {"agile", "finesse", "nonlethal", "unarmed"},
			reachFeet = reach,
			rangeFeet = reach,
		}
	end

	if (mode == "improvised") then
		return rpg.GetWeaponMeleeStrikeProfile(weaponItem)
	end

	if (mode == "melee") then
		local reach = rpg.GetWeaponReachFeet(weaponItem)

		return {
			mode = "melee",
			isMelee = true,
			improvised = false,
			attackPenalty = 0,
			damage = tostring((weaponItem and (weaponItem.sfMeleeDamage or weaponItem.sfDamage)) or "1d6"),
			damageType = tostring((weaponItem and (weaponItem.sfMeleeDamageType or weaponItem.sfDamageType)) or "bludgeoning"),
			reachFeet = reach,
			rangeFeet = reach,
		}
	end

	if (mode == "blocked_area") then
		return {
			mode = "blocked_area",
			isMelee = false,
			improvised = false,
			attackPenalty = 0,
			damage = "0",
			damageType = "bludgeoning",
			reachFeet = 5,
			rangeFeet = 5,
		}
	end

	-- Ranged Strike (guns, etc.).
	return {
		mode = "ranged",
		isMelee = false,
		improvised = false,
		attackPenalty = 0,
		damage = tostring((weaponItem and (weaponItem.sfRangedDamage or weaponItem.sfDamage)) or "1d6"),
		damageType = tostring((weaponItem and (weaponItem.sfRangedDamageType or weaponItem.sfDamageType)) or "piercing"),
		reachFeet = rpg.GetWeaponReachFeet(weaponItem),
		rangeFeet = rpg.GetWeaponRangeFeet(weaponItem),
	}
end

--- Combat Reload: spend sfReload actions (min 1), call SWEP Reload, persist ammo.
function rpg.CombatReloadWeapon(ply, weaponItem, combatant)
	if (!IsValid(ply) or !ply:IsPlayer()) then
		return false, "bad"
	end

	local cost = math.max(1, math.floor(tonumber(weaponItem and weaponItem.sfReload) or 1))

	if (combatant and !rpg.combat.SpendAction(combatant, cost, false)) then
		return false, "no actions"
	end

	local wep = ply:GetActiveWeapon()

	if (IsValid(wep) and wep.Reload) then
		wep:Reload()
	end

	-- Delay persist so Reload() can finish filling the clip this tick.
	timer.Simple(0, function()
		if (IsValid(wep)) then
			rpg.PersistWeaponMagazine(wep)
		end
	end)

	return true, cost
end
