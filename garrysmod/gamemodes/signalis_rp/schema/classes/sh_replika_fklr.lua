CLASS.name = "FKLR Replika"
CLASS.shortName = "FKLR"
CLASS.faction = FACTION_REPLIKA
CLASS.isDefault = false
CLASS.availableByDefault = false

CLASS.isAdministration = true
CLASS.isProtektor = false

CLASS.isBioresonant = true
CLASS.defaultBioresonance = "goett"

CLASS.models = {
	{
		mdl = "models/bbls_flkr/falke_pm.mdl",
		hullMins = Vector(-13, -13, 0),
		hullMaxs = Vector(13, 13, 95),
		gender = "female"
	}
}
CLASS.health = 150
CLASS.physical_damage_taken = 0.75
CLASS.bullet_damage_taken = 0.65
CLASS.mental_strength = 1.35
CLASS.hunger = 0.87
CLASS.thirst = 0.87
-- SUPER TALL
CLASS.speed = 1.1
CLASS.ladder_speed = 1.4
CLASS.jump_power = 1.36
CLASS.max_stamina = 2.15

CLASS.add_max_weight = 12
CLASS.add_inventory_width = 1
CLASS.add_inventory_height = 0

CLASS.talkPitch = 93
CLASS.talkSpeed = 0.7
CLASS.death_sounds = {
	{
		snd = "eternalis/player/death/death_fklr.wav",
		volume = 1,
		sndLevel = 110,
		pitch = 100
	}
}
CLASS.breathing_sound = {
	snd = "eternalis/player/breathing/breathing_female.wav",
	volume = 1,
	sndLevel = 65,
	pitch = 93
}

-- attributes
CLASS.remove_attributes = true

-- Haven RPG: Falke factory defaults only (sums 10 / 40 / 70). Free pools = FACTION_REPLIKA (2 / 12 / 20).
CLASS.havenRpgCharGen = {
	defaultAttributes = {
		mind = 4,
		empathy = 3,
		logic = 2,
		vigor = 1,
		reflex = 0,
	},

	defaultSkills = {
		leadership = 6,
		will = 5,
		intellectual = 5,
		perception = 4,
		shooting = 3,
		melee = 3,
		grit = 3,
		social = 3,
		stamina = 2,
		speed = 2,
		dexterity = 2,
		art = 1,
		tech = 1,
	},

	defaultSubskills = {
		-- operational command (16)
		oratory = 6,
		diplomacy = 4,
		insight = 3,
		mentoring = 3,

		-- bioresonance strain (10)
		lucidity = 4,
		focus = 3,
		resolve = 3,

		-- officer combat (10)
		handguns = 4,
		reloading = 3,
		defense = 2,
		longarms = 1,

		-- intelligence (10)
		investigation = 4,
		research = 3,
		signal = 2,
		history = 1,

		-- field command (8)
		awareness = 4,
		navigation = 2,
		systems = 2,

		-- melee tradition (6)
		longblade = 3,
		longblunt = 2,
		evasion = 1,

		-- mobility (6)
		sprinting = 3,
		gait = 2,
		conditioning = 1,

		-- creative coping (4)
		illustration = 2,
		music = 2,
	},
}

CLASS.weapon_knowledge = 3
CLASS.min_weapon_knowledge = 2
CLASS.max_weapon_knowledge = 6
CLASS.medical_knowledge = 0
CLASS.min_medical_knowledge = 0
CLASS.max_medical_knowledge = 4

CLASS.description = {
	[[Führungskommando-Leiteinheit-Replika
- 'Falke' -
(Operational Command Control Unit Replika 'Falcon')
Type: Generation 6 High-Tech Bioresonance Command Unit
Frame: Biomechanical with Polyethylene Shell and Bullet-Resistant Armor Plating
Height: 250 cm]],

	[[The Falke is the operational command unit at the heart of every Protektor Führungskommando.
These towering bioresonance officers coordinate cadres of Protektor units in the field, directing security operations with a combination of tactical authority and resonant command capability.
Their iconic armor and ceremonial armaments mark them as both battlefield leaders and symbols of the Nation's order.]]
}

CLASS_REPLIKA_FKLR = CLASS.index

function CLASS:OnSet(client)
end

function CLASS:OnCharacterCreated(client, character)
	local inventory = character:GetInventory()
	
	inventory:Add("ration_k4", 1)
	inventory:Add("id_fklr", 1, {
		skin = 7,
		name = character:GetName(),
		charId = character:GetID(),
		issued = Schema:GetSignalisDate()
	})
	inventory:Add("armor_fklr", 1, {
		equip = true
	})
	inventory:Add("fklr_halo", 1)
	inventory:Add("fklr_spear", 1)
	inventory:Add("fklr_sword", 1)
end