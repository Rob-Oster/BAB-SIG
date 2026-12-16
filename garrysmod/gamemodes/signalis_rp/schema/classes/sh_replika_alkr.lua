CLASS.name = "ALKR Replika"
CLASS.shortName = "ALKR"
CLASS.faction = FACTION_REPLIKA
CLASS.isDefault = false
CLASS.availableByDefault = false

CLASS.isAdministration = false
CLASS.isProtektor = false

CLASS.isBioresonant = false

CLASS.models = {
    {
        mdl = "models/replika/bbls_alkr/alkr_pm.mdl",
        hullMins = Vector(-12, -12, 0),
        hullMaxs = Vector(12, 12, 75),
        gender = "female"
    }
}
CLASS.health = 120
CLASS.physical_damage_taken = 0.8 -- titanium reinforced shell
CLASS.bullet_damage_taken = 0.8 -- titanium reinforced shell
CLASS.mental_strength = 0.85 -- arars are a bit more unstable...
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

-- Haven RPG: Alk factory defaults only (sums 10 / 40 / 70). Free pools = FACTION_REPLIKA (2 / 12 / 20).
CLASS.havenRpgCharGen = {
	defaultAttributes = {
		vigor = 3,
		reflex = 4,
		mind = 2,
		empathy = 2,
		logic = -1,
	},

	defaultSkills = {
		shooting = 6,
		melee = 5,
		grit = 5,
		stamina = 4,
		speed = 4,
		dexterity = 4,
		leadership = 3,
		will = 3,
		perception = 3,
		social = 2,
		art = 2,
		intellectual = 1,
	},

	defaultSubskills = {
		-- firearms (16)
		handguns = 6,
		reloading = 4,
		longarms = 3,
		heavyweapons = 3,

		-- melee & sparring (13)
		defense = 5,
		unarmed = 4,
		shortblade = 2,
		evasion = 2,

		-- infantry mobility (10)
		sprinting = 4,
		gait = 4,
		conditioning = 2,

		-- persona / PTSD (9)
		lucidity = 4,
		resolve = 3,
		focus = 2,

		-- squad / offizier (6)
		oratory = 3,
		mentoring = 2,
		insight = 1,

		-- doodling / trauma coping (6)
		illustration = 4,
		engraving = 2,

		-- field awareness (5)
		awareness = 3,
		stealth = 2,

		-- line infantry (5)
		fortitude = 3,
		immunity = 2,
	},
}

CLASS.weapon_knowledge = 1
CLASS.min_weapon_knowledge = 0
CLASS.max_weapon_knowledge = 3
CLASS.medical_knowledge = 0
CLASS.min_medical_knowledge = 0
CLASS.max_medical_knowledge = 3

CLASS.description = {
    [[Allzweck-Leichte-Kampf-Replika
- 'Alk' -
(Allzweck-Leichte-Kampf-Replika)
Type: Generation 2 Low-Cost General Purpose
Frame: Biomechanical with Titanium-Reinforced Polyethylene Shell
Height: 185 cm]],

    [[ALKR units are the backbone of the Eusan Nation People’s Army. They are mass produced, low cost infantry units most typically found on the frontlines or combat zones during wartime. They are a retrofitted branch of the ARAR unit, given physical upgrades and a persona adjustment. These units are well trained soldiers, loyal to the Nation and its commands.]]
}

CLASS_REPLIKA_ALKR = CLASS.index

function CLASS:OnSet(client)
end

function CLASS:OnCharacterCreated(client, character)
    local inventory = character:GetInventory()

    inventory:Add("ration_k4", 1)
    inventory:Add("id_alkr", 1, {
        skin = 17,
        name = character:GetName(),
        charId = character:GetID(),
        issued = Schema:GetSignalisDate()
    })
end