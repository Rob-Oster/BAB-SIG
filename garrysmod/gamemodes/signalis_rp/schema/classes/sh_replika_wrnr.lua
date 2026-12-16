CLASS.name = "WRNR Replika"
CLASS.shortName = "WRNR"
CLASS.faction = FACTION_REPLIKA
CLASS.isDefault = false
CLASS.availableByDefault = false

CLASS.isAdministration = false
CLASS.isProtektor = false

CLASS.isBioresonant = false

CLASS.models = {
	{
		mdl = "models/babylon/habs/wren/wren.mdl",
		hullMins = Vector(-14, -14, 0),
		hullMaxs = Vector(14, 14, 72),
		gender = "female"
	}
}
CLASS.health = 140
CLASS.physical_damage_taken = 0.85 -- stocky, durable; built to survive falls
CLASS.bullet_damage_taken = 0.9
CLASS.mental_strength = 1.1 -- social; distressed by bioresonance discussion
CLASS.hunger = 0.92
CLASS.thirst = 0.92
CLASS.speed = 1.05
CLASS.ladder_speed = 1.2
CLASS.jump_power = 1.1
CLASS.max_stamina = 2

CLASS.add_max_weight = 12
CLASS.add_inventory_width = 1
CLASS.add_inventory_height = 0

CLASS.talkPitch = 102
CLASS.talkSpeed = 0.9
CLASS.death_sounds = {
	{
		snd = "eternalis/player/death/death_arar.wav",
		volume = 1,
		sndLevel = 100,
		pitch = 98
	}
}
CLASS.breathing_sound = {
	snd = "eternalis/player/breathing/breathing_female.wav",
	volume = 1,
	sndLevel = 60,
	pitch = 100
}

-- attributes
CLASS.remove_attributes = true

-- Haven RPG: Wrnr factory defaults only (sums 10 / 40 / 70). Free pools = FACTION_REPLIKA (2 / 12 / 20).
CLASS.havenRpgCharGen = {
	defaultAttributes = {
		vigor = 4,
		reflex = 2,
		empathy = 2,
		mind = 1,
		logic = 1,
	},

	defaultSkills = {
		labor = 6,
		crafting = 6,
		social = 4,
		grit = 4,
		stamina = 3,
		perception = 3,
		dexterity = 3,
		speed = 2,
		tech = 2,
		intellectual = 1,
		will = 1,
		plants = 1,
	},

	defaultSubskills = {
		-- construction & metalwork (23)
		construction = 7,
		metalworking = 7,
		blacksmithing = 5,
		carpentry = 4,

		-- industrial labor (18)
		mechanics = 6,
		hauling = 5,
		strength = 4,
		mining = 3,

		-- facility upkeep (14)
		repair = 5,
		systems = 4,
		demolitions = 3,
		electronics = 2,

		-- worker mobility (9)
		sprinting = 4,
		gait = 3,
		conditioning = 2,

		-- social cadre (6)
		insight = 3,
		diplomacy = 2,
		mentoring = 1,

		-- persona (6)
		lucidity = 3,
		focus = 2,
		resolve = 1,

		-- off-role offsets (net −6)
		handguns = -1,
		longarms = -1,
		oratory = -1,
		music = -1,
		deception = -1,
		stealth = -1,
	},
}

CLASS.weapon_knowledge = 0
CLASS.min_weapon_knowledge = 0
CLASS.max_weapon_knowledge = 2
CLASS.medical_knowledge = 0
CLASS.min_medical_knowledge = 0
CLASS.max_medical_knowledge = 1

CLASS.description = {
	[[Werkstoff-Rohbau-Nutz-Replika
- 'Zaunkönig' -
(Structural Material & Framing Utility Replika 'Wren')
Type: Generation 4 Industrial Construction Specialist
Frame: Biomechanical with Reinforced Industrial Servoshell
Height: 172 cm]],

	[[WRNR units handle the Nation's construction work — blue-collar labour, metalworking, shipbuilding, and general manual work that does not require engineering knowledge. They also act as assistants to MNHR units in mining facilities.
Hypermobile with extraordinarily strong hands and fingers, Wrens are brawny and stocky in build, designed to be durable enough to fall from height and get back up. They can operate in toxic or low-oxygen environments for extended periods without a breathing apparatus, though not nearly as long as their larger coworkers.]]
}

CLASS_REPLIKA_WRNR = CLASS.index

function CLASS:OnSet(client)
end

function CLASS:OnCharacterCreated(client, character)
	local inventory = character:GetInventory()

	inventory:Add("ration_k4", 1)
	inventory:Add("id_wrnr", 1, {
		skin = 22,
		name = character:GetName(),
		charId = character:GetID(),
		issued = Schema:GetSignalisDate()
	})
end
