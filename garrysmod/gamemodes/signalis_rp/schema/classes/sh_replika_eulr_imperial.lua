CLASS.name = "EULR Imperial Replika"
CLASS.shortName = "EULRI"
CLASS.faction = FACTION_EMPIRE
CLASS.isDefault = false
CLASS.availableByDefault = false

CLASS.isAdministration = false
CLASS.isProtektor = false
CLASS.isBioresonant = false

CLASS.models = {
	{
		mdl = "models/voxaid/signalis_eule/eule_pm.mdl",
        skin = "9",
		gender = "female"
	}
}
CLASS.health = 100
CLASS.physical_damage_taken = 0.9
CLASS.bullet_damage_taken = 0.75
CLASS.mental_strength = 1
CLASS.hunger = 0.9
CLASS.thirst = 0.9
-- eules are regular in their mobility
CLASS.speed = 1
CLASS.ladder_speed = 1.2
CLASS.jump_power = 1
CLASS.max_stamina = 2

CLASS.add_max_weight = 5
CLASS.add_inventory_width = 1
CLASS.add_inventory_height = 0

CLASS.talkPitch = 110
CLASS.talkSpeed = 0.88
CLASS.death_sounds = {
	{
		snd = "eternalis/player/death/death_eulr.wav",
		volume = 0.95,
		sndLevel = 100,
		pitch = 100
	}
}
CLASS.breathing_sound = {
	snd = "eternalis/player/breathing/breathing_female.wav",
	volume = 1,
	sndLevel = 60,
	pitch = 105
}

-- attributes
CLASS.remove_attributes = true

-- Mirrors nation EULR factory defaults (sums 10 / 40 / 70).
CLASS.havenRpgCharGen = {
	defaultAttributes = {
		empathy = 4,
		mind = 3,
		logic = 2,
		vigor = 0,
		reflex = 1,
	},

	defaultSkills = {
		social = 6,
		medical = 5,
		cooking = 5,
		plants = 4,
		crafting = 4,
		intellectual = 3,
		perception = 3,
		will = 2,
		art = 2,
		dexterity = 2,
		labor = 2,
		animals = 1,
		stamina = 1,
		tech = 1,
	},

	defaultSubskills = {
		catering = 6,
		baking = 5,
		nutrition = 4,
		textiles = 3,
		firstaid = 6,
		horticulture = 5,
		cultivation = 3,
		biomechanicalrepair = 2,
		diplomacy = 4,
		mentoring = 3,
		insight = 3,
		oratory = 2,
		lucidity = 3,
		focus = 3,
		resolve = 2,
		music = 3,
		illustration = 3,
		photography = 2,
		repair = 3,
		writing = 2,
		research = 2,
		tailoring = 2,
		handguns = -2,
		longarms = -2,
		defense = -1,
		stealth = -1,
		demolitions = -1,
		heavyweapons = -1,
		unarmed = -1,
	},
}

CLASS.weapon_knowledge = 0
CLASS.min_weapon_knowledge = 0
CLASS.max_weapon_knowledge = 2
CLASS.medical_knowledge = 2
CLASS.min_medical_knowledge = 0
CLASS.max_medical_knowledge = 4

CLASS.description = {
	[[Einfache Universelle Leichte Replika
- 'Eule' -
(Simple Universal Light Replika 'Owl')
Type: Generation 4 Low-Cost General Purpose
Frame: Biomechanical with Polyethylene Shell
Height: 175 cm]],

	[[EULR units are the backbone of the Eusan Nation's workforce.
These elegant multi-purpose worker units are suited for all kinds of domestic tasks like cleaning, cooking, and simple medical and office work.
Eules are highly social and get along well with each other as well as most other Replika Models.
While unfit for combat, their lightweight frame makes them a prime choice for distant facilities where supplies are limited.]]
}

CLASS_REPLIKA_EULR_IMPERIAL = CLASS.index

function CLASS:OnSet(client)
end

function CLASS:OnCharacterCreated(client, character)
	local inventory = character:GetInventory()

	inventory:Add("ration_k4", 1)
	inventory:Add("id_eulr", 1, {
		skin = 5,
		name = character:GetName(),
		charId = character:GetID(),
		issued = Schema:GetSignalisDate()
	})
	inventory:Add("pilotka", 1, {
		equip = true
	})
end
