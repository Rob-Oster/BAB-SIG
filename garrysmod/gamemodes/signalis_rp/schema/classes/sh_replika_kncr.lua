CLASS.name = "KNCR Replika"
CLASS.shortName = "KNCR"
CLASS.faction = FACTION_REPLIKA
CLASS.isDefault = false
CLASS.availableByDefault = false

CLASS.isAdministration = false
CLASS.isProtektor = true

CLASS.isBioresonant = true
CLASS.defaultBioresonance = "pianist"
CLASS.defaultBioresonanceTraits = {"bio_telepathic_broadcast_t5"}

CLASS.models = {
	{
		mdl = "models/bbls_kncr/kncr2.mdl",
		hullMins = Vector(-16, -16, 0),
		hullMaxs = Vector(16, 16, 82),
		gender = "female",
        bodygroups = "01",
	}
}
CLASS.health = 135 -- they are a bit more robust
CLASS.physical_damage_taken = 0.87 -- replikas take less physical damage by default
CLASS.bullet_damage_taken = 0.72 -- replikas take less bullet damage by default
CLASS.mental_strength = 1.05 -- calm yet stern; ruthless when enforcing discipline
CLASS.hunger = 0.9
CLASS.thirst = 0.9
-- they TALL and STRONK
CLASS.speed = 0.97
CLASS.ladder_speed = 1.15
CLASS.jump_power = 1.22
CLASS.max_stamina = 1.9

CLASS.add_max_weight = 9
CLASS.add_inventory_width = 1
CLASS.add_inventory_height = 0

CLASS.talkPitch = 90
CLASS.talkSpeed = 0.8
CLASS.death_sounds = {
	{
		snd = "eternalis/player/death/death_stcr.wav",
		volume = 1,
		sndLevel = 110,
		pitch = 92
	}
}
CLASS.breathing_sound = {
	snd = "eternalis/player/breathing/breathing_female.wav",
	volume = 1,
	sndLevel = 65,
	pitch = 87
}

-- attributes
CLASS.remove_attributes = true

-- Haven RPG: Kranich factory defaults only (sums 10 / 40 / 70). Free pools = FACTION_REPLIKA (2 / 12 / 20).
CLASS.havenRpgCharGen = {
	defaultAttributes = {
		mind = 4,
		logic = 3,
		vigor = 2,
		reflex = 1,
		empathy = 0,
	},

	defaultSkills = {
		leadership = 6,
		intellectual = 5,
		perception = 5,
		will = 4,
		shooting = 4,
		grit = 4,
		social = 3,
		melee = 3,
		stamina = 2,
		tech = 2,
		art = 2,
		speed = 2,
		dexterity = 1,
	},

	defaultSubskills = {
		-- command & field intelligence (24)
		oratory = 5,
		mentoring = 4,
		insight = 4,
		investigation = 5,
		signal = 6,

		-- oversight & records (11)
		awareness = 4,
		systems = 3,
		electronics = 2,
		research = 2,

		-- elite controller combat (15)
		handguns = 4,
		reloading = 3,
		defense = 3,
		longarms = 2,
		unarmed = 3,

		-- persona / discipline (11)
		lucidity = 4,
		resolve = 4,
		focus = 3,

		-- off-duty origami (6)
		illustration = 4,
		engraving = 2,

		-- misc command support (3)
		writing = 2,
		deception = 1,
	},
}

CLASS.weapon_knowledge = 3
CLASS.min_weapon_knowledge = 2
CLASS.max_weapon_knowledge = 5
CLASS.weapon_noStartBonus = true
CLASS.medical_knowledge = 0
CLASS.min_medical_knowledge = 0
CLASS.max_medical_knowledge = 2
CLASS.medical_noStartBonus = true

CLASS.description = {
	[[Kommando-Netzwerk Controller Replika
- 'Kranich' -
(Command Network Controller Replika 'Crane')
Type: Generation 5 Bioresonant Commando Controller
Frame: Biomechanical with Polyethylene Shell and Bullet-Resistant Armor Plating
Height: 210 cm]],

	[[KNCR units serve the Nation as command and control units, much like their Kolibri counterparts, but typically outrank the average Elite Protektor or Blockwart Officer. Labelled Elite Controllers, they operate as Field Intelligence Officers, Facility Overseers, Wartime Captains, and Kommissar Instructors — falling directly beneath a Falke unit in the chain of command.
When not overseeing a facility, they handle the affairs of Storch units. Their bioresonance module is an early, brutish design suited to long-range communications with FKLR units rather than reading minds or influencing consciousness — roles they leave to the Kolibri.]]
}

CLASS_REPLIKA_KNCR = CLASS.index

function CLASS:OnSet(client)
end

function CLASS:OnCharacterCreated(client, character)
	local inventory = character:GetInventory()

	inventory:Add("ration_k4", 1)
	inventory:Add("id_kncr", 1, {
		skin = 12, 
		name = character:GetName(),
		charId = character:GetID(),
		issued = Schema:GetSignalisDate()
	})
	inventory:Add("armor_kncr", 1, {
		equip = true
	})
end