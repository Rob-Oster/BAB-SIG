CLASS.name = "LSTR Replika"
CLASS.shortName = "LSTR"
CLASS.faction = FACTION_REPLIKA
CLASS.isDefault = false
CLASS.availableByDefault = false

CLASS.isAdministration = false
CLASS.isProtektor = false

CLASS.isBioresonant = false

CLASS.models = {
	{
		mdl = "models/psou_lstr/elster_pm.mdl",
		hullMins = Vector(-12, -12, 0),
		hullMaxs = Vector(12, 12, 70),
        skin = "0",
        bodygroups = "00001",
		gender = "female"
	},
}
CLASS.health = 115
CLASS.physical_damage_taken = 0.7 -- carbon fiber-reinforced shell
CLASS.bullet_damage_taken = 0.7 -- carbon fiber-reinforced shell
CLASS.mental_strength = 1.4 -- "tough and stoic loners"
CLASS.hunger = 0.76
CLASS.thirst = 0.76
-- titanium skeleton makes them more agile
-- carbon fiber-reinforced Polyethylene Shell is lighter than regular Polyethylene Shell
CLASS.speed = 1.1
CLASS.ladder_speed = 1.25
CLASS.jump_power = 1.15
CLASS.max_stamina = 2.15

CLASS.add_max_weight = 7
CLASS.add_inventory_width = 1
CLASS.add_inventory_height = 0

CLASS.talkPitch = 98
CLASS.talkSpeed = 0.97
CLASS.death_sounds = {
	{
		snd = "eternalis/player/death/death_lstr.wav",
		volume = 1,
		sndLevel = 100,
		pitch = 100
	}
}
CLASS.breathing_sound = {
	snd = "eternalis/player/breathing/breathing_female.wav",
	volume = 1,
	sndLevel = 62,
	pitch = 96
}

-- attributes
CLASS.remove_attributes = true

-- Haven RPG: Elster factory defaults only (sums 10 / 40 / 70). Free pools = FACTION_REPLIKA (2 / 12 / 20).
CLASS.havenRpgCharGen = {
	defaultAttributes = {
		vigor = 3,
		reflex = 3,
		logic = 3,
		mind = 1,
		empathy = 0,
	},

	defaultSkills = {
		shooting = 5,
		tech = 5,
		crafting = 5,
		grit = 4,
		perception = 4,
		stamina = 3,
		melee = 3,
		dexterity = 2,
		speed = 2,
		intellectual = 2,
		will = 2,
		medical = 2,
		piloting = 1,
	},

	defaultSubskills = {
		-- sapper & demolitions (16)
		demolitions = 6,
		repair = 5,
		mechanics = 3,
		systems = 2,

		-- firearms & survival (14)
		handguns = 4,
		longarms = 4,
		reloading = 3,
		fortitude = 3,

		-- scout mobility (12)
		stealth = 4,
		awareness = 4,
		evasion = 2,
		sprinting = 2,

		-- kosmo pioneer (10)
		navigation = 4,
		pilotingendurance = 3,
		control = 2,
		prowess = 1,

		-- field medicine (6)
		firstaid = 4,
		immunity = 2,

		-- loner persona (8)
		lucidity = 4,
		resolve = 3,
		focus = 1,

		-- misc (4)
		defense = 2,
		conditioning = 2,
	},
}

CLASS.weapon_knowledge = 4
CLASS.min_weapon_knowledge = 2
CLASS.max_weapon_knowledge = 6
CLASS.medical_knowledge = 1
CLASS.min_medical_knowledge = 0
CLASS.max_medical_knowledge = 5

CLASS.description = {
	[[Landvermessungs-/Schiff-Techniker Replika
- 'Elster' -
(Land Survey/Ship Technician Replika 'Magpie')
Type: Generation 5 Kosmo-Pioneer Specialist
Frame: Biomechanical with carbon fiber-reinforced Polyethylene Shell and Titanium Skeleton
Height: 178 cm]],

	[[A versatile combat engineer unit primarily designed for orbital service.
These tough and stoic loners are best suited as specialist Sappers and Scouts.
Their technical knowledge and combat capabilities make these units true survivalists, especially when in their iconic white-and-blue heavy combat configuration, which sports bullet-resistant armor plating on their chest and forearms.
Since the original neural pattern for this unit was lost with the destruction of the central Neural Archive on Vineta, new LSTR units have been produced based on a decommissioned unit from the Penrose Program.]]
}

CLASS_REPLIKA_LSTR = CLASS.index

function CLASS:OnSet(client)
end

function CLASS:OnCharacterCreated(client, character)
	local inventory = character:GetInventory()
	
	inventory:Add("ration_k4", 1)
	inventory:Add("id_lstr", 1, {
		skin = 6,
		name = character:GetName(),
		charId = character:GetID(),
		issued = Schema:GetSignalisDate()
	})
	inventory:Add("pilotka", 1, {
		equip = true
	})
end