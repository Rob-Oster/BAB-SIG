CLASS.name = "STAR Replika"
CLASS.shortName = "STAR"
CLASS.faction = FACTION_REPLIKA
CLASS.isDefault = false
CLASS.availableByDefault = false

CLASS.isAdministration = false
CLASS.isProtektor = true
CLASS.isBioresonant = false

CLASS.models = {
	{
		mdl = "models/bbls_star/star_pm.mdl",
		hullMins = Vector(-12, -12, 0),
		hullMaxs = Vector(12, 12, 86),
		gender = "female"
	}
}
CLASS.health = 120 -- they are a bit more robust
CLASS.physical_damage_taken = 0.9
CLASS.bullet_damage_taken = 0.75
CLASS.mental_strength = 1.2 -- They definitely have a bit higher mental strength
CLASS.hunger = 0.9
CLASS.thirst = 0.9
-- they TALL and STRONK
CLASS.speed = 1.05
CLASS.ladder_speed = 1.25
CLASS.jump_power = 1.25
CLASS.max_stamina = 2.07

CLASS.add_max_weight = 8
CLASS.add_inventory_width = 1
CLASS.add_inventory_height = 0

CLASS.talkPitch = 95
CLASS.talkSpeed = 0.8
CLASS.death_sounds = {
	{
		snd = "eternalis/player/death/death_star.wav",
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

-- Haven RPG: Starling factory defaults only (sums 10 / 40 / 70). Free pools = FACTION_REPLIKA (2 / 12 / 20).
CLASS.havenRpgCharGen = {
	defaultAttributes = {
		vigor = 3,
		reflex = 3,
		mind = 2,
		logic = 2,
		empathy = 0,
	},

	defaultSkills = {
		shooting = 5,
		melee = 5,
		grit = 5,
		leadership = 4,
		stamina = 4,
		perception = 3,
		will = 3,
		speed = 3,
		dexterity = 3,
		social = 2,
		art = 1,
		intellectual = 1,
		tech = 1,
	},

	defaultSubskills = {
		-- riot & sidearm (16)
		handguns = 6,
		reloading = 4,
		defense = 4,
		evasion = 2,

		-- close control (14)
		unarmed = 5,
		shortblunt = 4,
		longblunt = 3,
		throwing = 2,

		-- squad lead (12)
		oratory = 4,
		mentoring = 4,
		insight = 2,
		diplomacy = 2,

		-- field awareness (10)
		awareness = 5,
		investigation = 3,
		stealth = 2,

		-- protektor durability (10)
		fortitude = 4,
		immunity = 3,
		paintolerance = 3,

		-- mobility (8)
		sprinting = 4,
		gait = 3,
		conditioning = 1,
	},
}

CLASS.weapon_knowledge = 4
CLASS.min_weapon_knowledge = 2
CLASS.max_weapon_knowledge = 6
CLASS.medical_knowledge = 0
CLASS.min_medical_knowledge = 0
CLASS.max_medical_knowledge = 3

CLASS.description = {
	[[Sicherheitstechniker-Aufseher-Replika
- 'Star' -
(Security Technician Guard Replika 'Starling')
Type: Generation 4 Low-Cost Combat Unit
Frame: Biomechanical with Polyethylene Shell and Bullet-Resistant Armor Plating
Height: 220cm]],

	[[The Standard model of the Protektor Security Technicians.
Fitted with extended legs, STAR units gracefully tower over most Gestalts.
Despite their heavy armor, they can move swiftly with their long stride.
Their cool and detached demeanor allows them to analyze situations with objectivity and deploy force as required.
Trained in close combat and riot control techniques, they operate best in small squads led by an officer STAR unit equipped with a ballistic shield.]]
}

CLASS_REPLIKA_STAR = CLASS.index

function CLASS:OnSet(client)
end

function CLASS:OnCharacterCreated(client, character)
	local inventory = character:GetInventory()
	
	inventory:Add("ration_k4", 1)
	inventory:Add("id_star", 1, {
		skin = 5,
		name = character:GetName(),
		charId = character:GetID(),
		issued = Schema:GetSignalisDate()
	})
	inventory:Add("armor_star", 1, {
		equip = true
	})
	inventory:Add("baton", 1)
	inventory:Add("cigarette", 1)
end