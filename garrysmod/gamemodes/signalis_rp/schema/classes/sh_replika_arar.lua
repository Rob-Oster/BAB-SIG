CLASS.name = "ARAR Replika"
CLASS.shortName = "ARAR"
CLASS.faction = FACTION_REPLIKA
CLASS.isDefault = false
CLASS.availableByDefault = false

CLASS.isAdministration = false
CLASS.isProtektor = false

CLASS.isBioresonant = false

CLASS.models = {
	{
		mdl = "models/bbls_arar/arar_pm.mdl",
		hullMins = Vector(-12, -12, 0),
		hullMaxs = Vector(12, 12, 75),
		gender = "female"
	}
}
CLASS.health = 120
CLASS.physical_damage_taken = 0.7 -- titanium reinforced shell
CLASS.bullet_damage_taken = 0.7 -- titanium reinforced shell
CLASS.mental_strength = 0.92 -- arars are a bit more unstable...
CLASS.hunger = 0.9
CLASS.thirst = 0.9
-- titanium shell makes them less mobile
CLASS.speed = 0.9
CLASS.ladder_speed = 1.15
CLASS.jump_power = 0.9 -- not as bad because they are tall
CLASS.max_stamina = 1.87

CLASS.add_max_weight = 7
CLASS.add_inventory_width = 1
CLASS.add_inventory_height = 0

CLASS.talkPitch = 98
CLASS.talkSpeed = 0.8
CLASS.death_sounds = {
	{
		snd = "eternalis/player/death/death_arar.wav",
		volume = 0.95,
		sndLevel = 100,
		pitch = 100
	}
}
CLASS.breathing_sound = {
	snd = "eternalis/player/breathing/breathing_female.wav",
	volume = 1,
	sndLevel = 60,
	pitch = 95
}

-- attributes
CLASS.remove_attributes = true

-- Haven RPG: Ara factory defaults only (sums 10 / 40 / 70). Free pools = FACTION_REPLIKA (2 / 12 / 20).
-- Baselines leave room for primary attr 6, two skills at 6, and pool spend to push key subskills toward 20.
CLASS.havenRpgCharGen = {
	defaultAttributes = {
		logic = 4,
		vigor = 2,
		mind = 4,
		reflex = 1,
		empathy = -1,
	},

	defaultSkills = {
		crafting = 6,
		tech = 6,
		labor = 5,
		plants = 4,
		intellectual = 4,
		perception = 3,
		grit = 2,
		stamina = 2,
		dexterity = 2,
		will = 2,
		social = 1,
	},

	defaultSubskills = {
		-- primary specialties (40)
		electronics = 10,
		repair = 10,
		horticulture = 10,
		cultivation = 10,

		-- mechanical / facility manufacture (30)
		mechanics = 10,
		systems = 6,
		metalworking = 6,
		construction = 5,
		carpentry = 3,

		-- worker / upkeep (6)
		hauling = 2,
		strength = 2,
		mining = 1,
		textiles = 1,

		-- quiet ara cadre (6)
		stealth = 2,
		awareness = 2,
		lucidity = 1,
		focus = 1,

		-- off-role offsets (net −12)
		handguns = -1,
		longarms = -1,
		heavyweapons = -1,
		reloading = -1,
		oratory = -1,
		diplomacy = -1,
		deception = -1,
		mentoring = -1,
		unarmed = -1,
		defense = -1,
		acrobatics = -1,
		music = -1,
	},
}

CLASS.weapon_knowledge = 0
CLASS.min_weapon_knowledge = 0
CLASS.max_weapon_knowledge = 3
CLASS.medical_knowledge = 0
CLASS.min_medical_knowledge = 0
CLASS.max_medical_knowledge = 3

CLASS.description = {
	[[Allzweck-Reparatur-Arbeiter Replika
- 'Ara' -
(All-Purpose Repair Worker Replika 'Macaw')
Type: Generation 2 Low-Cost General Purpose
Frame: Biomechanical with Titanium-Reinforced Polyethylene Shell
Height: 185 cm]],

	[[The tough 'worker bees' of the construction and repair industry.
One of the earlier Replika designs, the simple but efficient Aras are actually the most-produced Replika type to date.
These strong and heavy worker units are a perfect fit for work in construction and production of industrial goods.
In many places throughout our Nation, Aras have already replaced all Gestalt workers in fields like Klimaforming and explosive ordnance disposal.]]
}

CLASS_REPLIKA_ARAR = CLASS.index

function CLASS:OnSet(client)
end

function CLASS:OnCharacterCreated(client, character)
	local inventory = character:GetInventory()

	inventory:Add("ration_k4", 1)
	inventory:Add("id_arar", 1, {
		skin = 3,
		name = character:GetName(),
		charId = character:GetID(),
		issued = Schema:GetSignalisDate()
	})
	inventory:Add("helmet_arar", 1, {
		equip = true
	})
end