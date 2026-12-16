CLASS.name = "KLBR Replika"
CLASS.shortName = "KLBR"
CLASS.faction = FACTION_REPLIKA
CLASS.isDefault = false
CLASS.availableByDefault = false

CLASS.isAdministration = false
CLASS.isProtektor = true

CLASS.isBioresonant = true
CLASS.defaultBioresonance = "musiker"

CLASS.models = {
	{
		mdl = "models/bbls_klbr/kolibri_pm.mdl",
		hullMins = Vector(-10, -10, 0),
		hullMaxs = Vector(10, 10, 60),
		gender = "female"
	}
}
CLASS.health = 115
CLASS.physical_damage_taken = 0.9
CLASS.bullet_damage_taken = 0.75
CLASS.mental_strength = 0.8 -- definitely the least strong mentally replika...
CLASS.hunger = 0.9
CLASS.thirst = 0.9
-- they short and agile
CLASS.speed = 1.1
CLASS.ladder_speed = 1.35
CLASS.jump_power = 0.87
CLASS.max_stamina = 2.15

CLASS.add_max_weight = 3
CLASS.add_inventory_width = 1
CLASS.add_inventory_height = 0

CLASS.talkPitch = 106
CLASS.talkSpeed = 0.88
CLASS.death_sounds = {
	{
		snd = "eternalis/player/death/death_klbr.wav",
		volume = 1,
		sndLevel = 100,
		pitch = 100
	}
}
CLASS.breathing_sound = {
	snd = "eternalis/player/breathing/breathing_female.wav",
	volume = 1,
	sndLevel = 60,
	pitch = 110
}

-- attributes
CLASS.remove_attributes = true

-- Haven RPG: Kolibri factory defaults only (sums 10 / 40 / 70). Free pools = FACTION_REPLIKA (2 / 12 / 20).
CLASS.havenRpgCharGen = {
	defaultAttributes = {
		mind = 4,
		empathy = 3,
		reflex = 3,
		logic = 0,
		vigor = 0,
	},

	defaultSkills = {
		leadership = 6,
		will = 5,
		perception = 5,
		shooting = 4,
		melee = 3,
		grit = 3,
		stamina = 3,
		speed = 3,
		dexterity = 3,
		social = 2,
		intellectual = 2,
		art = 1,
	},

	defaultSubskills = {
		-- protektor adjutant command (14)
		oratory = 5,
		mentoring = 4,
		insight = 3,
		diplomacy = 2,

		-- firearms & close protection (14)
		handguns = 5,
		reloading = 4,
		defense = 3,
		evasion = 2,

		-- persona / bioresonance strain (10)
		lucidity = 4,
		focus = 3,
		resolve = 3,

		-- field mobility (10)
		sprinting = 4,
		gait = 3,
		acrobatics = 2,
		conditioning = 1,

		-- awareness (8)
		awareness = 4,
		stealth = 2,
		investigation = 2,

		-- light melee (6)
		unarmed = 3,
		shortblade = 2,
		throwing = 1,

		-- misc support (8)
		systems = 2,
		signal = 2,
		electronics = 2,
		repair = 2,
	},
}

CLASS.weapon_knowledge = 4
CLASS.min_weapon_knowledge = 1
CLASS.max_weapon_knowledge = 5
CLASS.medical_knowledge = 0
CLASS.min_medical_knowledge = 0
CLASS.max_medical_knowledge = 4

CLASS.description = {
	[[Kommando-Leiteinheit Bioresonanztechnik-Replika
- 'Kolibri' -
(Command Control Unit Bioresonance Technology Replika 'Hummingbird')
Type: Generation 6 High-Tech Bioresonance Specialist
Frame: Biomechanical with Polyethylene Shell and Bullet-Resistant Armor Plating
Height: 152 cm]],

	[[A Marvel of modern technology, the Kolibri is the most capable Bioresonance unit ever produced. 
Every Protektor Fuhrungskommando's Falke unit is aided by a cadre of KLBR unit adjutants, which can amplify her bioresonant signals, as well as produce their own. 
Despite their diminutive build, Kolibris are one of the most effective Protektor units.]]
}

CLASS_REPLIKA_KLBR = CLASS.index

function CLASS:OnSet(client)
end

function CLASS:OnCharacterCreated(client, character)
	local inventory = character:GetInventory()

	inventory:Add("ration_k4", 1)
	inventory:Add("id_klbr", 1, {
		skin = 11,
		name = character:GetName(),
		charId = character:GetID(),
		issued = Schema:GetSignalisDate()
	})
	inventory:Add("armor_klbr", 1, {
		equip = true
	})
end