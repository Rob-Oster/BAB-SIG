CLASS.name = "SPTR Replika"
CLASS.shortName = "SPTR"
CLASS.faction = FACTION_REPLIKA
CLASS.isDefault = false
CLASS.availableByDefault = false

CLASS.isAdministration = false
CLASS.isProtektor = false

CLASS.isBioresonant = true

CLASS.models = {
	{
		mdl = "models/atukanuva/sptr/sptr_pm.mdl",
		hullMins = Vector(-10, -10, 0),
		hullMaxs = Vector(10, 10, 60),
		gender = "female"
	}
}
CLASS.health = 110
CLASS.physical_damage_taken = 0.9
CLASS.bullet_damage_taken = 0.8
CLASS.mental_strength = 0.75 -- shy, sensitive; destabilizes under scrutiny
CLASS.hunger = 0.9
CLASS.thirst = 0.9
CLASS.speed = 1.1
CLASS.ladder_speed = 1.35
CLASS.jump_power = 0.87
CLASS.max_stamina = 2.1

CLASS.add_max_weight = 3
CLASS.add_inventory_width = 1
CLASS.add_inventory_height = 0

CLASS.talkPitch = 108
CLASS.talkSpeed = 0.9
CLASS.death_sounds = {
	{
		snd = "eternalis/player/death/death_klbr.wav",
		volume = 1,
		sndLevel = 100,
		pitch = 105
	}
}
CLASS.breathing_sound = {
	snd = "eternalis/player/breathing/breathing_female.wav",
	volume = 1,
	sndLevel = 60,
	pitch = 112
}

-- attributes
CLASS.remove_attributes = true

-- Haven RPG: Sptr factory defaults only (sums 10 / 40 / 70). Free pools = FACTION_REPLIKA (2 / 12 / 20).
CLASS.havenRpgCharGen = {
	defaultAttributes = {
		mind = 4,
		reflex = 3,
		empathy = 2,
		logic = 1,
		vigor = 0,
	},

	defaultSkills = {
		perception = 6,
		dexterity = 5,
		will = 4,
		shooting = 4,
		social = 3,
		speed = 3,
		tech = 3,
		grit = 2,
		stamina = 2,
		intellectual = 3,
		art = 2,
		melee = 3,
	},

	defaultSubskills = {
		-- stealth & recon (18)
		stealth = 7,
		awareness = 5,
		evasion = 3,
		lockpicking = 3,

		-- persona stability (10)
		lucidity = 4,
		focus = 3,
		resolve = 3,

		-- light combat (10)
		handguns = 4,
		reloading = 3,
		shortblade = 2,
		defense = 1,

		-- counter-intel support (8)
		deception = 3,
		insight = 3,
		investigation = 2,

		-- off-duty coping (8)
		music = 3,
		illustration = 3,
		linguistics = 2,

		-- mobility (6)
		sprinting = 3,
		gait = 2,
		acrobatics = 1,

		-- misc (10)
		sleightofhand = 3,
		systems = 2,
		electronics = 2,
		signal = 2,
		conditioning = 1,
	},
}

CLASS.weapon_knowledge = 3
CLASS.min_weapon_knowledge = 1
CLASS.max_weapon_knowledge = 5
CLASS.medical_knowledge = 0
CLASS.min_medical_knowledge = 0
CLASS.max_medical_knowledge = 2

CLASS.description = {
	[[Storer-Pionier-Tarnung-Replika
- 'Spottdrossel' -
(Storer Pioneer Camouflage Replica 'Mockingbird')
Type: Generation 6 Special Operations Replika
Frame: Kolibri Biomechanical Frame with Basilisk and Songbird Modules
Height: 152 cm]],

	[[A Generation 6 special operations Replika constructed on the Kolibri frame and only recently pushed into early field-testing trials.
Through a highly specialized Basilisk module, Spottdrossels bend light around themselves to conceal under the visible spectrum — a high-risk, high-reward capability that requires active concentration and fails the moment they enter combat.
They are additionally equipped with a Songbird module, enabling them to collate and replicate voices they are exposed to.]]
}

CLASS_REPLIKA_SPTR = CLASS.index

function CLASS:OnSet(client)
end

function CLASS:OnCharacterCreated(client, character)
	local inventory = character:GetInventory()

	inventory:Add("ration_k4", 1)
	inventory:Add("id_sptr", 1, {
		skin = 21,
		name = character:GetName(),
		charId = character:GetID(),
		issued = Schema:GetSignalisDate()
	})
end
