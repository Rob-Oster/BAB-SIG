CLASS.name = "ABTR Replika"
CLASS.shortName = "ABTR"
CLASS.faction = FACTION_REPLIKA
CLASS.isDefault = false
CLASS.availableByDefault = false

CLASS.isAdministration = false
CLASS.isProtektor = false

CLASS.isBioresonant = false

CLASS.models = {
	{
		mdl = "models/babylon/habs/abtr/abtr.mdl",
		hullMins = Vector(-12, -12, 0),
		hullMaxs = Vector(12, 12, 75),
		gender = "female"
	}
}
CLASS.health = 115
CLASS.physical_damage_taken = 0.85
CLASS.bullet_damage_taken = 0.85
CLASS.mental_strength = 1 -- calm on duty; fire exposure can trigger panic
CLASS.hunger = 0.9
CLASS.thirst = 0.9
CLASS.speed = 0.95
CLASS.ladder_speed = 1.1
CLASS.jump_power = 0.92
CLASS.max_stamina = 1.95

CLASS.add_max_weight = 8
CLASS.add_inventory_width = 1
CLASS.add_inventory_height = 0

CLASS.talkPitch = 100
CLASS.talkSpeed = 0.85
CLASS.death_sounds = {
	{
		snd = "eternalis/player/death/death_lstr.wav",
		volume = 0.95,
		sndLevel = 100,
		pitch = 100
	}
}
CLASS.breathing_sound = {
	snd = "eternalis/player/breathing/breathing_female.wav",
	volume = 1,
	sndLevel = 60,
	pitch = 98
}

-- attributes
CLASS.remove_attributes = true

-- Haven RPG: Abtr factory defaults only (sums 10 / 40 / 70). Free pools = FACTION_REPLIKA (2 / 12 / 20).
CLASS.havenRpgCharGen = {
	defaultAttributes = {
		logic = 3,
		reflex = 2,
		vigor = 2,
		mind = 2,
		empathy = 1,
	},

	defaultSkills = {
		piloting = 6,
		tech = 5,
		crafting = 4,
		shooting = 4,
		perception = 3,
		grit = 3,
		stamina = 3,
		social = 2,
		dexterity = 2,
		will = 2,
		speed = 2,
		intellectual = 2,
		melee = 1,
		labor = 1,
	},

	defaultSubskills = {
		-- vehicle operations (18)
		control = 6,
		prowess = 5,
		navigation = 4,
		pilotingendurance = 3,

		-- maintenance & field repair (16)
		mechanics = 6,
		repair = 5,
		systems = 3,
		electronics = 2,

		-- basic infantry (12)
		handguns = 4,
		reloading = 3,
		defense = 3,
		fortitude = 2,

		-- persona / fire stress (8)
		lucidity = 3,
		focus = 3,
		resolve = 2,

		-- off-duty hobbies (6)
		illustration = 3,
		engraving = 3,

		-- field awareness (5)
		awareness = 3,
		conditioning = 2,

		-- misc support (5)
		hauling = 2,
		strength = 2,
		insight = 1,
	},
}

CLASS.weapon_knowledge = 2
CLASS.min_weapon_knowledge = 0
CLASS.max_weapon_knowledge = 4
CLASS.medical_knowledge = 0
CLASS.min_medical_knowledge = 0
CLASS.max_medical_knowledge = 2

CLASS.description = {
	[[Atmosphärische und BodenTaktische Replika
- 'Albatros' -
(Atmosphere and Ground Tactical Replika 'Albatross')
Type: Generation 4 Vehicle Specialist
Frame: Biomechanical with Polyethylene Shell
Height: 178 cm]],

	[[ABTR units serve as the Volksmilitar's vehicle specialists. Designated to specific crafts, Albatrosses are trained to service the Nation's various vehicles in the battlefield — whether as drivers of assault craft, pilots of close air support vehicles, or logistics operators.
While also trained in basic infantry combat, survival skills, and general maintenance, they thrive in their element and rarely like to be torn from it.]]
}

CLASS_REPLIKA_ABTR = CLASS.index

function CLASS:OnSet(client)
end

function CLASS:OnCharacterCreated(client, character)
	local inventory = character:GetInventory()

	inventory:Add("ration_k4", 1)
	inventory:Add("id_abtr", 1, {
		skin = 20,
		name = character:GetName(),
		charId = character:GetID(),
		issued = Schema:GetSignalisDate()
	})
end
