local rpg = ix.haven.rpg

rpg.proficiencies = rpg.proficiencies or {}
rpg.proficiencies.list = rpg.proficiencies.list or {}

rpg.proficiencyCategories = {
	armor = {
		id = "armor",
		name = "All Armor",
		order = 1
	},
	weapon = {
		id = "weapon",
		name = "All Weapons",
		order = 2
	},
	vehicle = {
		id = "vehicle",
		name = "All Vehicles",
		order = 3
	},
	bioresonance = {
		id = "bioresonance",
		name = "Bioresonance",
		order = 4
	}
}

local function addProficiency(id, name, category, description, opts)
	opts = istable(opts) and opts or {}

	rpg.proficiencies.list[id] = {
		name = name,
		description = description or "",
		category = category,
		adminOnly = opts.adminOnly and true or false,
		bioTier = tonumber(opts.bioTier) or nil
	}
end

addProficiency("heavy_armor", "Heavy Armor", "armor", "Training with bulky protective gear that restricts movement.")
addProficiency("medium_armor", "Medium Armor", "armor", "Training with balanced armor that trades some mobility for protection.")
addProficiency("light_armor", "Light Armor", "armor", "Training with flexible armor that preserves speed and stealth.")
addProficiency("shielding", "Shielding", "armor", "Training with shields and similar defensive equipment.")

addProficiency("machine_guns", "Machine Guns", "weapon", "Proficiency with sustained-fire automatic weapons.")
addProficiency("vehicle_weapons", "Vehicle Weapons", "weapon", "Proficiency with mounted and vehicle-based armaments.")
addProficiency("rifles", "Rifles", "weapon", "Proficiency with long-barreled precision and battle rifles.")
addProficiency("submachineguns", "Submachineguns", "weapon", "Proficiency with compact automatic firearms.")
addProficiency("pistols", "Pistols", "weapon", "Proficiency with sidearms and holdout handguns.")
addProficiency("shotguns", "Shotguns", "weapon", "Proficiency with Area (Cone) scatterguns and breaching shotguns.")
addProficiency("launchers", "Launchers", "weapon", "Proficiency with rocket, grenade, and similar launch systems.")
addProficiency("throwing_weapon", "Throwing Weapon", "weapon", "Proficiency with thrown knives, grenades, and similar weapons.")
addProficiency("makeshift_weapons", "Makeshift Weapons", "weapon", "Proficiency with improvised and cobbled-together armaments.")
addProficiency("short_melee", "Short Melee", "weapon", "Proficiency with knives, batons, and other short melee weapons.")
addProficiency("long_melee", "Long Melee", "weapon", "Proficiency with polearms, staves, and other long melee weapons.")
addProficiency("specialized_weapons", "Specialized Weapons", "weapon", "Proficiency with unusual or purpose-built weapon systems.")
addProficiency("energy_weapons", "Energy Weapons", "weapon", "Proficiency with laser, plasma, and other energy-based arms.")

addProficiency("spacecraft", "Spacecraft", "vehicle", "Proficiency with spacecraft and orbital or deep-space vessels.")
addProficiency("land_vehicles", "Land Vehicles", "vehicle", "Proficiency with ground cars, trucks, and other wheeled or tracked transport.")
addProficiency("fixed_wing_vehicles", "Fixed Wing Vehicles", "vehicle", "Proficiency with fixed-wing aircraft and similar winged craft.")
addProficiency("rotorcraft", "Rotorcraft", "vehicle", "Proficiency with helicopters and other rotor-driven aircraft.")
addProficiency("watercraft", "Watercraft", "vehicle", "Proficiency with boats, ships, and other surface or subsurface water vessels.")

addProficiency("gedampft", "Gedämpft (Muffled)", "bioresonance", "A bioresonant role focused on dampened reception and muted song.", {adminOnly = true, bioTier = 1})
addProficiency("hoerer", "Hörerin / Hörer (Listener)", "bioresonance", "A bioresonant role focused on listening to and interpreting nearby songs.", {adminOnly = true, bioTier = 2})
addProficiency("aufmerksam", "Aufmerksam (Attentive)", "bioresonance", "A bioresonant role focused on attentive perception of resonant minds.", {adminOnly = true, bioTier = 3})
addProficiency("lautsprecher", "Lautsprecher (Speaker)", "bioresonance", "A bioresonant role focused on outward telepathic speech and broadcast.", {adminOnly = true, bioTier = 4})
addProficiency("saenger", "Sängerin / Sänger (Vocalist)", "bioresonance", "A bioresonant role focused on vocal harmonization and song.", {adminOnly = true, bioTier = 5})
addProficiency("musiker", "Musikerin / Musiker (Musician)", "bioresonance", "A bioresonant role focused on musical resonance and ensemble harmony.", {adminOnly = true, bioTier = 6})
addProficiency("pianist", "Pianistin / Pianist (Pianist)", "bioresonance", "A bioresonant role focused on precise harmonic control and composition.", {adminOnly = true, bioTier = 7})
addProficiency("influencer", "Influencer", "bioresonance", "A bioresonant role focused on empathic influence and mental sway.", {adminOnly = true, bioTier = 8})
addProficiency("conduktor", "Conduktor", "bioresonance", "A bioresonant role focused on conducting and coordinating resonant fields.", {adminOnly = true, bioTier = 9})
addProficiency("goett", "Gott/Gottin", "bioresonance", "A bioresonant role of supreme resonance and dominion over song.", {adminOnly = true, bioTier = 10})

--- @realm shared
function rpg.ProficiencySelectableInChargen(id)
	local def = rpg.proficiencies.list[id]

	return istable(def) and !def.adminOnly
end

--- Count selected proficiencies that are allowed during character creation.
-- @realm shared
function rpg.ProficiencySelectionCount(sel)
	if (!istable(sel)) then
		return 0
	end

	local n = 0

	for id, on in pairs(sel) do
		if (on and rpg.ProficiencySelectableInChargen(id)) then
			n = n + 1
		end
	end

	return n
end

--- @realm shared
function rpg.HasChargenSelectableProficiencies()
	for _, def in pairs(rpg.proficiencies.list) do
		if (istable(def) and !def.adminOnly) then
			return true
		end
	end

	return false
end

--- @realm shared
function rpg.ProficiencyCategoryLabel(categoryId)
	local cat = rpg.proficiencyCategories and rpg.proficiencyCategories[categoryId]

	if (istable(cat) and isstring(cat.name) and cat.name != "") then
		local phrase = L("havenRpgProficiencyCategory_" .. categoryId)

		if (isstring(phrase) and phrase != "" and phrase != ("havenRpgProficiencyCategory_" .. categoryId)) then
			return phrase
		end

		return cat.name
	end

	return tostring(categoryId or "?")
end

--- Sorted category ids for UI (armor, then weapons).
-- @realm shared
function rpg.ProficiencyCategoryOrder()
	local out = {}

	for id, cat in pairs(rpg.proficiencyCategories or {}) do
		out[#out + 1] = {
			id = id,
			order = tonumber(cat.order) or 999
		}
	end

	table.sort(out, function(a, b)
		if (a.order != b.order) then
			return a.order < b.order
		end

		return a.id < b.id
	end)

	local ids = {}

	for i = 1, #out do
		ids[i] = out[i].id
	end

	return ids
end
