-- Runtime behavior for valued weapon traits: Modular modes, Injection fluid,
-- Boost overcharge, and Deadly crit dice (with grade scaling).

ix.haven = ix.haven or {}
ix.haven.rpg = ix.haven.rpg or {}

local rpg = ix.haven.rpg

local MODE_INDEX_KEY = "sfModeIndex"
local BOOST_UNTIL_KEY = "sfBoostUntil"
local BOOST_DIE_KEY = "sfBoostDie"
local BOOST_DICE_KEY = "sfBoostDice"
local BOOST_OOC_SECONDS = 12

local function rawTraitTokens(weaponItem)
	if (!istable(weaponItem) or !istable(weaponItem.sfTraits)) then
		return {}
	end

	return weaponItem.sfTraits
end

local function parseDieSidesToken(raw, prefix)
	raw = string.lower(tostring(raw or "")):gsub("%s+", "_")
	local sides = string.match(raw, "^" .. prefix .. "[_%-]?d(%d+)$")

	if (sides) then
		return tonumber(sides)
	end

	local full = string.match(raw, "^" .. prefix .. "_(%d+d%d+)$")

	if (full) then
		local n = string.match(full, "d(%d+)$")

		return tonumber(n)
	end
end

----------------------------------------------------------------
-- Grade helpers
----------------------------------------------------------------

--- Boost die count by equipment grade (mirrors grade weapon damage-die steps).
function rpg.GetBoostDiceCount(weaponItem)
	local gradeId = rpg.GetItemGradeId and rpg.GetItemGradeId(weaponItem) or "commercial"
	local def = rpg.GetGradeDef and rpg.GetGradeDef(gradeId)
	local fromGrade = def and def.weapon and tonumber(def.weapon.damageDice)

	if (fromGrade and fromGrade > 0) then
		return math.floor(fromGrade)
	end

	if (gradeId == "paragon") then
		return 4
	end

	if (gradeId == "elite" or gradeId == "ultimate") then
		return 3
	end

	if (gradeId == "advanced" or gradeId == "superior") then
		return 2
	end

	return 1
end

--- Deadly extra dice on a critical hit, rolled after doubling.
--- Elite = 2. Legendary (ultimate) and Artifact (paragon) = 3.
function rpg.GetDeadlyDiceCount(weaponItem)
	local gradeId = rpg.GetItemGradeId and rpg.GetItemGradeId(weaponItem) or "commercial"

	if (gradeId == "paragon" or gradeId == "ultimate") then
		return 3
	end

	if (gradeId == "elite") then
		return 2
	end

	return 1
end

----------------------------------------------------------------
-- Modular modes
----------------------------------------------------------------

function rpg.GetWeaponModes(weaponItem)
	if (!istable(weaponItem)) then
		return nil
	end

	if (istable(weaponItem.sfModes) and #weaponItem.sfModes > 0) then
		return weaponItem.sfModes
	end

	local uid = weaponItem.uniqueID
	local stock = uid and ix.item and ix.item.list and ix.item.list[uid]

	if (istable(stock) and istable(stock.sfModes) and #stock.sfModes > 0) then
		return stock.sfModes
	end

	-- Simple modular B/P/S trait → synthetic damage-type modes.
	local types = nil

	for _, token in ipairs(rawTraitTokens(weaponItem)) do
		local raw = string.lower(tostring(token or "")):gsub("%s+", "_")
		local listed = string.match(raw, "^modular[_%-]+(.+)$")

		if (listed) then
			types = {}

			for piece in string.gmatch(listed, "[bps]") do
				types[#types + 1] = piece
			end

			break
		end
	end

	if (!types or #types == 0) then
		if (rpg.WeaponHasTrait and rpg.WeaponHasTrait(weaponItem, "modular")) then
			return {
				{id = "default", name = "Default"}
			}
		end

		return nil
	end

	local typeNames = {
		b = "Bludgeoning",
		p = "Piercing",
		s = "Slashing",
	}
	local typeIds = {
		b = "bludgeoning",
		p = "piercing",
		s = "slashing",
	}
	local modes = {}

	for _, letter in ipairs(types) do
		modes[#modes + 1] = {
			id = letter,
			name = typeNames[letter] or string.upper(letter),
			sfDamageType = typeIds[letter] or letter,
		}
	end

	return modes
end

function rpg.GetActiveWeaponModeIndex(weaponItem)
	local modes = rpg.GetWeaponModes(weaponItem)

	if (!modes or #modes < 1) then
		return 1
	end

	local index = 1

	if (istable(weaponItem) and weaponItem.GetData) then
		index = tonumber(weaponItem:GetData(MODE_INDEX_KEY, 1)) or 1
	elseif (istable(weaponItem) and istable(weaponItem.data)) then
		index = tonumber(weaponItem.data[MODE_INDEX_KEY] or 1) or 1
	end

	return math.Clamp(math.floor(index), 1, #modes)
end

function rpg.GetActiveWeaponMode(weaponItem)
	local modes = rpg.GetWeaponModes(weaponItem)

	if (!modes) then
		return nil
	end

	return modes[rpg.GetActiveWeaponModeIndex(weaponItem)]
end

function rpg.SetActiveWeaponModeIndex(weaponItem, index)
	if (!istable(weaponItem) or !weaponItem.SetData) then
		return false
	end

	local modes = rpg.GetWeaponModes(weaponItem)

	if (!modes or #modes < 1) then
		return false
	end

	index = math.Clamp(math.floor(tonumber(index) or 1), 1, #modes)
	weaponItem:SetData(MODE_INDEX_KEY, index)

	return true, modes[index]
end

function rpg.CycleWeaponMode(weaponItem)
	local modes = rpg.GetWeaponModes(weaponItem)

	if (!modes or #modes < 2) then
		return false
	end

	local nextIndex = rpg.GetActiveWeaponModeIndex(weaponItem) + 1

	if (nextIndex > #modes) then
		nextIndex = 1
	end

	return rpg.SetActiveWeaponModeIndex(weaponItem, nextIndex)
end

local function bindInstanceMethods(proxy, instance)
	if (!istable(proxy) or !istable(instance)) then
		return proxy
	end

	-- Call the real item so Helix/thermo read instance data, not an empty proxy table.
	proxy.GetData = function(_, key, default)
		if (instance.GetData) then
			return instance:GetData(key, default)
		end

		return default
	end

	proxy.SetData = function(_, key, value, receivers, noSave, noCheckEntity)
		if (instance.SetData) then
			return instance:SetData(key, value, receivers, noSave, noCheckEntity)
		end
	end

	proxy.GetID = function()
		if (instance.GetID) then
			return instance:GetID()
		end

		return instance.id
	end

	proxy.id = instance.id
	proxy.player = instance.player
	proxy.invID = instance.invID
	proxy.data = instance.data

	return proxy
end

--- Merge the active modular mode onto a combat proxy for the item.
function rpg.ResolveWeaponCombatItem(weaponItem)
	if (!istable(weaponItem)) then
		return weaponItem
	end

	-- Always work from the live Helix instance so GetData / modes / quality stay correct.
	local instance = weaponItem

	if (weaponItem.id and ix.item and ix.item.instances and istable(ix.item.instances[weaponItem.id])) then
		instance = ix.item.instances[weaponItem.id]
	end

	local source = (rpg.ResolveItemSfSource and rpg.ResolveItemSfSource(instance)) or instance

	if (!istable(source)) then
		return weaponItem
	end

	local mode = rpg.GetActiveWeaponMode(instance) or rpg.GetActiveWeaponMode(source)

	if (!istable(mode)) then
		-- ResolveItemSfSource already applied instance personalization overrides.
		if (source == instance) then
			return instance
		end

		local proxy = bindInstanceMethods({}, instance)

		setmetatable(proxy, {__index = source})
		proxy.uniqueID = source.uniqueID or instance.uniqueID
		proxy.class = instance.class or source.class

		return proxy
	end

	local proxy = bindInstanceMethods({}, instance)

	setmetatable(proxy, {
		__index = function(_, key)
			return source[key]
		end
	})

	for key, value in pairs(mode) do
		if (key == "id" or key == "name") then
			continue
		end

		if (key == "sfTraits" and istable(value)) then
			-- A listed mode trait set replaces the base list so a mode can drop Analog, add Unwieldy, and so on.
			local merged = {"modular"}
			local seen = {modular = true}

			for _, token in ipairs(value) do
				local id = rpg.NormalizeItemTraitId and rpg.NormalizeItemTraitId(token) or tostring(token)

				if (id != "" and !seen[id]) then
					seen[id] = true
					merged[#merged + 1] = token
				end
			end

			proxy.sfTraits = merged
		else
			proxy[key] = istable(value) and table.Copy(value) or value
		end
	end

	-- Instance personalization still wins over mode defaults (admin overrides).
	if (instance.GetData) then
		local keys = (rpg and rpg.SF_ITEM_FIELD_KEYS) or {
			"sfDamage", "sfDamageType", "sfDamageBonus", "sfAttackBonus", "sfAttackMod", "sfToHitBonus",
			"sfRange", "sfReload", "sfMagazine", "sfExpend", "sfAreaExpend", "sfTraits",
			"sfMelee", "sfBurstRadius", "sfReach", "sfBayonet", "sfBayonetDamage", "sfBayonetDamageType",
			"sfMeleeDamage", "sfMeleeDamageType", "sfRangedDamage", "sfRangedDamageType",
		}

		for _, key in ipairs(keys) do
			local v = instance:GetData(key, nil)

			if (v != nil) then
				proxy[key] = v
			end
		end
	end

	proxy.uniqueID = source.uniqueID or (instance and instance.uniqueID)
	proxy.class = proxy.class or source.class or (instance and instance.class)
	proxy._sfActiveMode = mode
	proxy._sfActiveModeIndex = rpg.GetActiveWeaponModeIndex(instance)
	bindInstanceMethods(proxy, instance)

	return proxy
end

----------------------------------------------------------------
-- Injection (ml per magazine round → thermo capacity)
----------------------------------------------------------------

function rpg.GetWeaponInjectionMlPerRound(weaponItem)
	local function scan(item)
		for _, token in ipairs(rawTraitTokens(item)) do
			local raw = string.lower(tostring(token or "")):gsub("%s+", "_")
			local ml = string.match(raw, "^injection[_%-]?(%d+)$")

			if (ml) then
				return math.max(0, math.floor(tonumber(ml) or 0))
			end
		end

		local explicit = tonumber(item and item.sfInjectionMl)

		if (explicit and explicit > 0) then
			return math.floor(explicit)
		end
	end

	local found = scan(weaponItem)

	if (found) then
		return found
	end

	-- Active modular mode may carry injection without the base profile listing it.
	local mode = rpg.GetActiveWeaponMode and rpg.GetActiveWeaponMode(weaponItem)

	if (istable(mode)) then
		found = scan(mode)

		if (found) then
			return found
		end
	end

	return nil
end

function rpg.GetWeaponMagazineSize(weaponItem)
	local mag = tonumber(weaponItem and weaponItem.sfMagazine)

	if (mag and mag > 0) then
		return math.floor(mag)
	end

	if (istable(weaponItem) and weaponItem.GetData) then
		local ammo = tonumber(weaponItem:GetData("ammo", nil))

		if (ammo and ammo > 0) then
			return math.floor(ammo)
		end
	end

	return 1
end

function rpg.GetWeaponInjectionCapacityLiters(weaponItem)
	local ml = rpg.GetWeaponInjectionMlPerRound(weaponItem)

	if (!ml or ml <= 0) then
		return 0
	end

	return (ml * rpg.GetWeaponMagazineSize(weaponItem)) / 1000
end

function rpg.WeaponIsInjectionReservoir(weaponItem)
	return (rpg.GetWeaponInjectionMlPerRound(weaponItem) or 0) > 0
end

--- Rounds still loaded, including the shot about to fire. Falls back to magazine size.
function rpg.GetWeaponInjectionRoundsRemaining(weaponItem)
	if (istable(weaponItem) and weaponItem.GetData) then
		local ammo = tonumber(weaponItem:GetData("ammo", nil))

		if (ammo and ammo >= 0) then
			return math.max(1, math.floor(ammo))
		end
	end

	return math.max(1, rpg.GetWeaponMagazineSize(weaponItem))
end

--- Liters consumed by this attack: (remaining fluid ÷ rounds still loaded) × rounds fired.
--- Call before the magazine is expended so the current shot is still in the count.
function rpg.GetWeaponInjectionConsumeLiters(weaponItem, roundsFired)
	if (!rpg.WeaponIsInjectionReservoir(weaponItem)) then
		return 0
	end

	if (!ix.thermo or !ix.thermo.GetCurrentVolume) then
		return 0
	end

	local volume = tonumber(ix.thermo.GetCurrentVolume(weaponItem)) or 0

	if (volume <= 1e-9) then
		return 0
	end

	roundsFired = math.floor(tonumber(roundsFired) or 1)

	if (roundsFired <= 0) then
		return 0
	end

	local roundsLeft = math.max(roundsFired, rpg.GetWeaponInjectionRoundsRemaining(weaponItem))
	local consume = (volume / roundsLeft) * roundsFired

	return math.min(volume, consume)
end

function rpg.TryConsumeWeaponInjection(weaponItem, roundsFired)
	if (!SERVER or !rpg.WeaponIsInjectionReservoir(weaponItem)) then
		return true, 0
	end

	if (!ix.thermo or !ix.thermo.ApplyFluidState) then
		return true, 0
	end

	local consume = rpg.GetWeaponInjectionConsumeLiters(weaponItem, roundsFired)

	if (consume <= 1e-9) then
		return true, 0
	end

	local volume = tonumber(ix.thermo.GetCurrentVolume(weaponItem)) or 0
	local substance = ix.thermo.GetStoredSubstanceID and ix.thermo.GetStoredSubstanceID(weaponItem)
	local nextVolume = math.max(0, volume - consume)

	local ok = ix.thermo.ApplyFluidState(weaponItem, {
		currentlyStored = (nextVolume > 1e-9) and substance or nil,
		currentVolume = nextVolume,
		pressure = ix.thermo.GetCurrentPressure and ix.thermo.GetCurrentPressure(weaponItem) or 1,
	})

	if (ok == false) then
		return false, 0
	end

	-- Stash last injection for future substance-effect hooks (ml delivered this shot).
	if (weaponItem.SetData) then
		weaponItem:SetData("sfLastInjectionMl", consume * 1000)
		weaponItem:SetData("sfLastInjectionSubstance", substance)
	end

	return true, consume
end

----------------------------------------------------------------
-- Boost
----------------------------------------------------------------

function rpg.GetWeaponBoostDieSides(weaponItem)
	for _, token in ipairs(rawTraitTokens(weaponItem)) do
		local sides = parseDieSidesToken(token, "boost")

		if (sides and sides > 0) then
			return sides
		end
	end
end

function rpg.GetWeaponBoostDiceExpr(weaponItem)
	local sides = rpg.GetWeaponBoostDieSides(weaponItem)

	if (!sides) then
		return nil, 0
	end

	local count = rpg.GetBoostDiceCount(weaponItem)

	return count .. "d" .. sides, count, sides
end

function rpg.ActivateWeaponBoost(weaponItem, combatant)
	local expr, count, sides = rpg.GetWeaponBoostDiceExpr(weaponItem)

	if (!expr or !istable(weaponItem) or !weaponItem.SetData) then
		return false
	end

	weaponItem:SetData(BOOST_DIE_KEY, "1d" .. sides)
	weaponItem:SetData(BOOST_DICE_KEY, count)
	weaponItem:SetData(BOOST_UNTIL_KEY, CurTime() + BOOST_OOC_SECONDS)

	if (istable(combatant)) then
		combatant.weaponBoost = {
			itemId = weaponItem.id,
			die = "1d" .. sides,
			diceCount = count,
			lingerTurns = 2,
		}
	end

	return true, expr
end

function rpg.GetActiveWeaponBoost(weaponItem, combatant)
	if (istable(combatant) and istable(combatant.weaponBoost)) then
		local boost = combatant.weaponBoost

		if (!weaponItem or !weaponItem.id or boost.itemId == weaponItem.id) then
			return boost.die, boost.diceCount
		end
	end

	if (!istable(weaponItem) or !weaponItem.GetData) then
		return nil
	end

	local untilTime = tonumber(weaponItem:GetData(BOOST_UNTIL_KEY, 0)) or 0

	if (untilTime < CurTime()) then
		return nil
	end

	local die = weaponItem:GetData(BOOST_DIE_KEY, nil)
	local count = tonumber(weaponItem:GetData(BOOST_DICE_KEY, 1)) or 1

	if (!isstring(die) or die == "") then
		return nil
	end

	return die, math.max(1, math.floor(count))
end

function rpg.ClearWeaponBoost(weaponItem, combatant)
	if (istable(combatant)) then
		combatant.weaponBoost = nil
	end

	if (istable(weaponItem) and weaponItem.SetData) then
		weaponItem:SetData(BOOST_UNTIL_KEY, nil)
		weaponItem:SetData(BOOST_DIE_KEY, nil)
		weaponItem:SetData(BOOST_DICE_KEY, nil)
	end
end

function rpg.TickWeaponBoostOnEndTurn(combatant)
	if (!istable(combatant) or !istable(combatant.weaponBoost)) then
		return
	end

	combatant.weaponBoost.lingerTurns = (tonumber(combatant.weaponBoost.lingerTurns) or 1) - 1

	if (combatant.weaponBoost.lingerTurns <= 0) then
		combatant.weaponBoost = nil
	end
end

----------------------------------------------------------------
-- Deadly helpers (grade-scaled, rolled after doubling)
----------------------------------------------------------------

function rpg.GetWeaponDeadlyDieSides(weaponItem)
	local sides = nil

	for _, token in ipairs(rawTraitTokens(weaponItem)) do
		local deadly = parseDieSidesToken(token, "deadly")

		if (deadly) then
			sides = deadly
		end
	end

	return sides
end

function rpg.FormatDeadlyDiceExpr(weaponItem)
	local sides = rpg.GetWeaponDeadlyDieSides(weaponItem)

	if (!sides) then
		return nil
	end

	local count = rpg.GetDeadlyDiceCount(weaponItem)

	return count .. "d" .. sides
end

----------------------------------------------------------------
-- Item inventory functions
----------------------------------------------------------------

local function attachWeaponTraitFunctions(ITEM)
	if (!istable(ITEM) or ITEM.sfCombat == false) then
		return
	end

	ITEM.functions = ITEM.functions or {}

	if (!ITEM.functions.sfSwitchMode) then
		ITEM.functions.sfSwitchMode = {
			name = "Switch Mode",
			tip = "Cycle modular configurations",
			icon = "icon16/arrow_refresh.png",
			OnCanRun = function(item)
				if (IsValid(item.entity)) then
					return false
				end

				local modes = rpg.GetWeaponModes(item)

				return modes != nil and #modes >= 2
			end,
			OnRun = function(item)
				local client = item.player
				local combatant, enc = nil, nil

				if (IsValid(client) and rpg.combat and rpg.combat.GetEncounter) then
					enc = rpg.combat.GetEncounter(client)

					if (enc and enc.combatants) then
						combatant = enc.combatants[client:EntIndex()]
					end
				end

				-- Interact cost only while it is your turn in combat.
				if (combatant and enc and rpg.combat.Current and rpg.combat.Current(enc) == combatant) then
					if (rpg.combat.SpendAction and !rpg.combat.SpendAction(combatant, 1, false)) then
						if (IsValid(client)) then
							client:Notify("No actions left to switch modes.")
						end

						return false
					end
				end

				local ok, mode = rpg.CycleWeaponMode(item)

				if (ok and IsValid(client)) then
					local label = (mode and (mode.name or mode.id)) or "?"

					if (rpg.AnnounceNotice) then
						rpg.AnnounceNotice(client, client:Name() .. " switches to mode: " .. tostring(label))
					end
				elseif (IsValid(client)) then
					client:Notify("This weapon has no alternate modes.")
				end

				return false
			end
		}
	end

	if (!ITEM.functions.sfBoost) then
		ITEM.functions.sfBoost = {
			name = "Boost",
			tip = "Overcharge for extra damage dice (Interact)",
			icon = "icon16/lightning.png",
			OnCanRun = function(item)
				if (IsValid(item.entity)) then
					return false
				end

				return rpg.GetWeaponBoostDieSides(item) != nil
			end,
			OnRun = function(item)
				local client = item.player
				local combatant, enc = nil, nil

				if (IsValid(client) and rpg.combat and rpg.combat.GetEncounter) then
					enc = rpg.combat.GetEncounter(client)

					if (enc and enc.combatants) then
						combatant = enc.combatants[client:EntIndex()]
					end
				end

				if (combatant and enc and rpg.combat.Current and rpg.combat.Current(enc) == combatant) then
					if (rpg.combat.SpendAction and !rpg.combat.SpendAction(combatant, 1, false)) then
						if (IsValid(client)) then
							client:Notify("No actions left to boost this weapon.")
						end

						return false
					end
				end

				local ok, expr = rpg.ActivateWeaponBoost(item, combatant)

				if (ok and IsValid(client)) then
					if (rpg.AnnounceNotice) then
						rpg.AnnounceNotice(client, client:Name() .. " boosts their weapon (" .. tostring(expr) .. ") until the end of their next turn.")
					end
				elseif (IsValid(client)) then
					client:Notify("This weapon cannot be boosted.")
				end

				return false
			end
		}
	end
end

function rpg.EnsureWeaponTraitFunctions(itemTable)
	attachWeaponTraitFunctions(itemTable)
end

----------------------------------------------------------------
-- Thermo hooks for injection reservoirs
----------------------------------------------------------------

local function installThermoInjectionHooks()
	if (!ix.thermo or ix.thermo._havenInjectionHooks) then
		return
	end

	ix.thermo._havenInjectionHooks = true

	local oldIs = ix.thermo.IsThermoContainer
	local oldCap = ix.thermo.GetCapacityLiters

	function ix.thermo.IsThermoContainer(item)
		if (rpg.WeaponIsInjectionReservoir and rpg.WeaponIsInjectionReservoir(item)) then
			return true
		end

		if (oldIs) then
			return oldIs(item)
		end

		return false
	end

	function ix.thermo.GetCapacityLiters(item)
		local inj = rpg.GetWeaponInjectionCapacityLiters and rpg.GetWeaponInjectionCapacityLiters(item)

		if (inj and inj > 0) then
			return inj
		end

		if (oldCap) then
			return oldCap(item)
		end

		return 0
	end
end

hook.Add("InitializedPlugins", "ixSf2eWeaponTraitBehaviors", function()
	installThermoInjectionHooks()

	if (!ix.item or !ix.item.list) then
		return
	end

	for _, itemTable in pairs(ix.item.list) do
		if (istable(itemTable) and itemTable.sfCombat != false) then
			rpg.EnsureWeaponTraitFunctions(itemTable)
		end
	end
end)

-- Late forge templates / stamps — one deferred full pass (was 0s + 2s, stacking menu hitches).
hook.Add("InitializedPlugins", "ixSf2eWeaponTraitBehaviorsLate", function()
	timer.Simple(2, function()
		installThermoInjectionHooks()

		if (!ix.item or !ix.item.list) then
			return
		end

		for _, itemTable in pairs(ix.item.list) do
			if (istable(itemTable) and itemTable.sfCombat != false) then
				rpg.EnsureWeaponTraitFunctions(itemTable)
			end
		end
	end)
end)
