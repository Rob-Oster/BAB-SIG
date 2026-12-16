CLASS.name = "TUBR Replika"
CLASS.shortName = "TUBR"
CLASS.faction = FACTION_REPLIKA
CLASS.isDefault = false
CLASS.availableByDefault = false

CLASS.isAdministration = false
CLASS.isProtektor = false
CLASS.isBioresonant = true
CLASS.defaultBioresonance = "aufmerksam"

CLASS.models = {
	{
		mdl = "models/babylon/habs/tubr/tubr.mdl",
        skin = "0",
		gender = "female"
	}
}
CLASS.health = 80
CLASS.physical_damage_taken = 1
CLASS.bullet_damage_taken = 0.80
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

-- Haven RPG: Taube factory defaults only (sums 10 / 40 / 70). Free pools = FACTION_REPLIKA (2 / 12 / 20).
CLASS.havenRpgCharGen = {
	defaultAttributes = {
		empathy = 4,
		mind = 4,
		logic = 1,
		vigor = 0,
		reflex = 1,
	},

	defaultSkills = {
		medical = 6,
		social = 6,
		will = 5,
		intellectual = 4,
		perception = 3,
		art = 3,
		dexterity = 2,
		stamina = 2,
		crafting = 2,
		leadership = 2,
		grit = 2,
		plants = 1,
		animals = 1,
		cooking = 1,
	},

	defaultSubskills = {
		-- therapy & care (21)
		firstaid = 6,
		neurosurgery = 5,
		biomechanicalrepair = 4,
		nutrition = 4,
		generalsurgery = 2,

		-- counseling & diplomacy (14)
		diplomacy = 5,
		mentoring = 4,
		insight = 3,
		oratory = 2,

		-- persona stability (12)
		lucidity = 5,
		focus = 4,
		resolve = 3,

		-- creative coping (8)
		music = 3,
		illustration = 3,
		photography = 2,

		-- research & records (8)
		research = 3,
		writing = 3,
		history = 2,

		-- domestic support (6)
		catering = 2,
		horticulture = 2,
		textiles = 2,

		-- pacifist offsets (net -10)
		handguns = -2,
		longarms = -2,
		heavyweapons = -2,
		unarmed = -1,
		defense = -1,
		demolitions = -1,
		stealth = -1,
	},
}

CLASS.weapon_knowledge = 0
CLASS.min_weapon_knowledge = 0
CLASS.max_weapon_knowledge = 1
CLASS.medical_knowledge = 3
CLASS.min_medical_knowledge = 0
CLASS.max_medical_knowledge = 4

CLASS.description = {
	[[Therapie und Unterrichtsbesserungs Replika
- 'Taube' -
Type: Generation 5 Therapy Replikas
Frame: Biomechanical with Polyethylene Shell
Height: 175 cm]],

	[[TUBR units are designated therapists for Replikas in need of emotional stabilization.
These curly-haired Replikas are often assigned to a Storch in-order to help them process their temperament.
Taubes are social and play a diplomatic role amongst Replikas, per their namesake 'Dove'.
Unfit for combat, with no weapon knowledge whatsoever, these Replikas are pacifist by design.
Under no circumstance should a TUBR meet another TUBR.]]
}


CLASS_REPLIKA_TUBR = CLASS.index

function CLASS:OnSet(client)
end

function CLASS:OnCharacterCreated(client, character)
	local inventory = character:GetInventory()

	inventory:Add("ration_k4", 1)
	inventory:Add("id_tubr", 1, {
		skin = 19,
		name = character:GetName(),
		charId = character:GetID(),
		issued = Schema:GetSignalisDate()
	})
	inventory:Add("pilotka", 1, {
		equip = true
	})
end