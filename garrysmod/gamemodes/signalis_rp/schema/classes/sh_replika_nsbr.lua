CLASS.name = "NSBR Replika"
CLASS.shortName = "NSBR"
CLASS.faction = FACTION_REPLIKA
CLASS.isDefault = false
CLASS.availableByDefault = false

CLASS.isAdministration = false
CLASS.isProtektor = false

CLASS.isBioresonant = false

-- Catch-all prototype frames may wear any mass-production shell except FKLR, KNCR, and Imperial variants.
CLASS.models = {
	-- ADLR
	{
		mdl = "models/bbls_adlr/adler_pm.mdl",
		hullMins = Vector(-11, -11, 0),
		hullMaxs = Vector(11, 11, 73),
		gender = "male"
	},
	-- ALKR
	{
		mdl = "models/replika/bbls_alkr/alkr_pm.mdl",
		hullMins = Vector(-12, -12, 0),
		hullMaxs = Vector(12, 12, 75),
		gender = "female"
	},
	-- ARAR
	{
		mdl = "models/bbls_arar/arar_pm.mdl",
		hullMins = Vector(-12, -12, 0),
		hullMaxs = Vector(12, 12, 75),
		gender = "female"
	},
	-- EULR
	{
		mdl = "models/bbls_eulr/eule_pm.mdl",
		skin = "0",
		gender = "female"
	},
	{
		mdl = "models/bbls_eulr/eule_pm.mdl",
		skin = "5",
		gender = "female"
	},
	-- KLBR
	{
		mdl = "models/bbls_klbr/kolibri_pm.mdl",
		hullMins = Vector(-10, -10, 0),
		hullMaxs = Vector(10, 10, 60),
		gender = "female"
	},
	-- LSTR
	{
		mdl = "models/psou_lstr/elster_pm.mdl",
		hullMins = Vector(-12, -12, 0),
		hullMaxs = Vector(12, 12, 70),
		skin = "0",
		bodygroups = "00001",
		gender = "female"
	},
	-- MNHR
	{
		mdl = "models/voxaid/signalis_mynah/mynah_no_armor.mdl",
		hullMins = Vector(-20, -20, 0),
		hullMaxs = Vector(20, 20, 100),
		gender = "female"
	},
	-- SAPR
	{
		mdl = "models/bbls_mnhr/mynah_pm.mdl",
		hullMins = Vector(-20, -20, 0),
		hullMaxs = Vector(20, 20, 100),
		skin = "5",
		gender = "female"
	},
	-- SGLR
	{
		mdl = "models/babylon/habs/sglr/sglr.mdl",
		hullMins = Vector(-12, -12, 0),
		hullMaxs = Vector(12, 12, 73),
		gender = "female"
	},
	-- SPTR
	{
		mdl = "models/atukanuva/sptr/sptr_pm.mdl",
		hullMins = Vector(-10, -10, 0),
		hullMaxs = Vector(10, 10, 60),
		gender = "female"
	},
	-- STAR
	{
		mdl = "models/bbls_star/star_pm.mdl",
		hullMins = Vector(-12, -12, 0),
		hullMaxs = Vector(12, 12, 86),
		gender = "female"
	},
	-- STCR
	{
		mdl = "models/bbls_stcr/stcr_pm.mdl",
		hullMins = Vector(-13, -13, 0),
		hullMaxs = Vector(13, 13, 92),
		skin = "0",
		gender = "female"
	},
	-- TUBR
	{
		mdl = "models/babylon/habs/tubr/tubr.mdl",
		skin = "0",
		gender = "female"
	},
	-- ABTR
	{
		mdl = "models/babylon/habs/abtr/abtr.mdl",
		hullMins = Vector(-12, -12, 0),
		hullMaxs = Vector(12, 12, 75),
		gender = "male"
	},
	-- WRNR
	{
		mdl = "models/babylon/habs/wren/wren.mdl",
		hullMins = Vector(-14, -14, 0),
		hullMaxs = Vector(14, 14, 72),
		gender = "male"
	},
}

CLASS.health = 110
CLASS.physical_damage_taken = 0.9
CLASS.bullet_damage_taken = 0.85
CLASS.mental_strength = 1
CLASS.hunger = 0.9
CLASS.thirst = 0.9
CLASS.speed = 1
CLASS.ladder_speed = 1.15
CLASS.jump_power = 1
CLASS.max_stamina = 2

CLASS.add_max_weight = 6
CLASS.add_inventory_width = 1
CLASS.add_inventory_height = 0

CLASS.talkPitch = 100
CLASS.talkSpeed = 0.9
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
	sndLevel = 60,
	pitch = 100
}

-- attributes
CLASS.remove_attributes = true

-- Haven RPG: NSBR factory defaults only (sums 10 / 40 / 70). Free pools = FACTION_REPLIKA (2 / 12 / 20).
-- Balanced prototype baseline — individual units diverge heavily from dossier to dossier.
CLASS.havenRpgCharGen = {
	defaultAttributes = {
		vigor = 2,
		reflex = 2,
		logic = 2,
		mind = 2,
		empathy = 2,
	},

	defaultSkills = {
		perception = 4,
		grit = 4,
		stamina = 3,
		will = 3,
		dexterity = 3,
		speed = 3,
		tech = 3,
		shooting = 3,
		crafting = 3,
		social = 2,
		intellectual = 2,
		melee = 2,
		piloting = 2,
		medical = 2,
		labor = 1,
	},

	defaultSubskills = {
		-- general competence (18)
		awareness = 5,
		investigation = 4,
		focus = 3,
		lucidity = 3,
		resolve = 3,

		-- field craft (16)
		systems = 4,
		repair = 4,
		mechanics = 4,
		electronics = 4,

		-- basic combat (14)
		handguns = 4,
		reloading = 3,
		defense = 4,
		fortitude = 3,

		-- mobility (12)
		sprinting = 4,
		gait = 3,
		conditioning = 3,
		evasion = 2,

		-- people & paperwork (10)
		insight = 3,
		diplomacy = 3,
		oratory = 2,
		deception = 2,
	},
}

CLASS.weapon_knowledge = 2
CLASS.min_weapon_knowledge = 0
CLASS.max_weapon_knowledge = 6
CLASS.medical_knowledge = 1
CLASS.min_medical_knowledge = 0
CLASS.max_medical_knowledge = 5

CLASS.description = {
	[[Nichtserienbau-Replika
- 'Nachtschwalbe' -
(Non-Serial Prototype Replika 'Night Swallow')
Type: Unique / Prototype Designation
Frame: Variable
Height: Variable]],

	[[NSBR is AEON's catch-all designation for Replika units that are not in mass production: field prototypes and the like.]]
}

CLASS_REPLIKA_NSBR = CLASS.index

function CLASS:OnSet(client)
end

function CLASS:OnCharacterCreated(client, character)
	local inventory = character:GetInventory()

	inventory:Add("ration_k4", 1)
	inventory:Add("id_nsbr", 1, {
		skin = 23,
		name = character:GetName(),
		charId = character:GetID(),
		issued = Schema:GetSignalisDate()
	})
end
