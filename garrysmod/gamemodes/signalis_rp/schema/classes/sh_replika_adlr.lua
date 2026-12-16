CLASS.name = "ADLR Replika"
CLASS.shortName = "ADLR"
CLASS.faction = FACTION_REPLIKA
CLASS.isDefault = false
CLASS.availableByDefault = false

CLASS.isAdministration = true
CLASS.isProtektor = false

CLASS.isBioresonant = false

CLASS.models = {
	{
		mdl = "models/bbls_adlr/adler_pm.mdl",
		hullMins = Vector(-11, -11, 0),
		hullMaxs = Vector(11, 11, 73),
		gender = "male"
	}
}
CLASS.health = 110
CLASS.physical_damage_taken = 0.82 -- titanium skeleton makes them a bit stronger
CLASS.bullet_damage_taken = 0.72 -- titanium skeleton makes them a bit stronger
CLASS.mental_strength = 1 -- They need many fetish items
CLASS.hunger = 0.9
CLASS.thirst = 0.9
-- titanium skeleton makes them more agile
CLASS.speed = 1.07
CLASS.ladder_speed = 1.2
CLASS.jump_power = 1.04 -- short baby
CLASS.max_stamina = 2.05

CLASS.add_max_weight = 5
CLASS.add_inventory_width = 1
CLASS.add_inventory_height = 0

CLASS.talkPitch = 90
CLASS.talkSpeed = 0.65
CLASS.death_sounds = {
	{
		snd = "eternalis/player/death/death_adlr.wav",
		volume = 1,
		sndLevel = 100,
		pitch = 100
	}
}

-- attributes
CLASS.remove_attributes = true

-- Haven RPG: Adler factory defaults only (sums 10 / 40 / 70). Free pools = FACTION_REPLIKA (2 / 12 / 20).
-- Movement limits inherit from FACTION_REPLIKA (−1/+2 attr, −2/+3 skill, −5/+10 subskill).
CLASS.havenRpgCharGen = {
	defaultAttributes = {
		logic = 4, -- data processing, paperwork, calculations
		mind = 2, -- oversight & persona discipline; fragile if destabilized
		empathy = 2, -- formal hierarchy & FKLR adjutant role, not a charisma unit
		reflex = 2, -- titanium frame; capable in combat, not a line fighter
		vigor = 0, -- administration / logistics, not labor
	},

	defaultSkills = {
		intellectual = 6, -- analysis, records, facility administration
		leadership = 5, -- facility command, departments, Protektor admin
		tech = 6, -- data systems & logistical infrastructure
		social = 4, -- civilian hierarchy & coordination
		perception = 4, -- facility oversight
		will = 3, -- formalities, boredom, persona stability
		art = 2, -- sketching / reading hobbies
		shooting = 2, -- competent sidearm, not a gunner
		dexterity = 2,
		speed = 2,
		crafting = 2, -- office supply / light fabrication fetishes
		grit = 2,
	},

	defaultSubskills = {
		-- paperwork & records (15)
		writing = 7,
		research = 6,
		history = 2,

		-- logistics & data processing (16)
		systems = 5,
		signal = 4,
		navigation = 3,
		electronics = 2,
		repair = 2,

		-- facility command & formal social (12)
		oratory = 4,
		mentoring = 3,
		diplomacy = 3,
		insight = 2,

		-- persona stability (8) — low resolve: rash when destabilized
		lucidity = 4,
		focus = 2,
		resolve = 2,

		-- isolation hobbies (6)
		illustration = 2,
		music = 2,
		photography = 2,

		-- combat capable, not recommended (7)
		handguns = 3,
		reloading = 2,
		defense = 2,

		-- misc admin support (6)
		investigation = 3,
		linguistics = 1,
		hacking = 1,
		mechanics = 1,
	},
}

CLASS.weapon_knowledge = 1
CLASS.min_weapon_knowledge = 0
CLASS.max_weapon_knowledge = 4
CLASS.medical_knowledge = 0
CLASS.min_medical_knowledge = 0
CLASS.max_medical_knowledge = 3

CLASS.description = {
	[[Administration-, Datenverarbeitung-, Logistik-Replika
- 'Adler' -
(Administration, Data Processing, Logistics Replika 'Eagle')
Type: Generation 5 High Command Specialist
Frame: Biomechanical with Polyethylene Shell and Titanium Skeleton
Height: 175 cm]],

	[[An integral part of every Protektor Führungskommando is the Administrator unit.
A single ADLR unit can manage and oversee all the administrative tasks for an entire facility, freeing other Operational Command units to focus on the direct control of Protektor units.
The Adler is designed to work as a direct counterpart to the Falke Unit, serving as her adjutant by taking care of necessary paperwork and calculations.]]
}

CLASS_REPLIKA_ADLR = CLASS.index

function CLASS:OnSet(client)
end

function CLASS:OnCharacterCreated(client, character)
	local inventory = character:GetInventory()

	inventory:Add("id_adlr", 1, {
		skin = 13,
		name = character:GetName(),
		charId = character:GetID(),
		issued = Schema:GetSignalisDate()
	})

end