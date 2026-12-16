CLASS.name = "SAPR Replika"
CLASS.shortName = "SAPR"
CLASS.faction = FACTION_REPLIKA
CLASS.isDefault = false
CLASS.availableByDefault = false

CLASS.isAdministration = false
CLASS.isProtektor = false

CLASS.isBioresonant = false

CLASS.models = {
	{
		mdl = "models/bbls_mnhr/mynah_pm.mdl",
		hullMins = Vector(-20, -20, 0),
		hullMaxs = Vector(20, 20, 100),
		skin = "5",
		gender = "female"
	}
}
CLASS.health = 220
CLASS.physical_damage_taken = 1 -- titanium reinforced shell
CLASS.bullet_damage_taken = 1 -- titanium reinforced shell
CLASS.mental_strength = 0.65 -- arars are a bit more unstable...
CLASS.hunger = 0.9
CLASS.thirst = 0.9

CLASS.speed = 0.6
CLASS.ladder_speed = 1.02
CLASS.jump_power = 0.8 -- not as bad because they are tall
CLASS.max_stamina = 1.87

CLASS.add_max_weight = 10
CLASS.add_inventory_width = 1
CLASS.add_inventory_height = 0

CLASS.talkPitch = 68
CLASS.talkSpeed = 0.6
CLASS.death_sounds = {
    {
        snd = "eternalis/player/death/death_mnhr.wav",
        volume = 0.90,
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

-- Haven RPG: Schnapper factory defaults only (sums 10 / 40 / 70). Free pools = FACTION_REPLIKA (2 / 12 / 20).
CLASS.havenRpgCharGen = {
	defaultAttributes = {
		vigor = 5,
		mind = 2,
		reflex = 1,
		logic = 1,
		empathy = 1,
	},

	defaultSkills = {
		shooting = 6,
		grit = 6,
		stamina = 5,
		melee = 5,
		labor = 4,
		perception = 3,
		will = 3,
		speed = 2,
		dexterity = 2,
		tech = 2,
		leadership = 1,
		intellectual = 1,
	},

	defaultSubskills = {
		-- anti-armor (18)
		heavyweapons = 7,
		longarms = 5,
		reloading = 4,
		throwing = 2,

		-- walking tank durability (16)
		fortitude = 6,
		immunity = 4,
		paintolerance = 4,
		strength = 2,

		-- heavy melee (10)
		longblunt = 5,
		longblade = 3,
		defense = 2,

		-- field labor (10)
		hauling = 4,
		mechanics = 3,
		demolitions = 2,
		repair = 1,

		-- combat support (8)
		handguns = 3,
		awareness = 3,
		evasion = 2,

		-- persona (8)
		lucidity = 3,
		resolve = 3,
		focus = 2,
	},
}

CLASS.weapon_knowledge = 1
CLASS.min_weapon_knowledge = 0
CLASS.max_weapon_knowledge = 3
CLASS.medical_knowledge = 0
CLASS.min_medical_knowledge = 0
CLASS.max_medical_knowledge = 3

CLASS.description = {
    [[Schwere Anti-Panzer Replika 
- 'Schnapper' -
(Schwere Anti-Panzer Replika)
Type: Generation 3 Heavy Combatant
Frame: High-Security Reinforced Armor-Plated Servoshell Frame
Height: 260 cm]],

    [[SAPR units, much like the MNHR, is a Generation-3 heavy duty unit encased in a High-Security Reinforced Armor-Plated Servoshell Frame with a key difference of an altered persona. Just like the ALKR units, SAPR units can be either retrofitted from a MNHR unit, or built in a factory, manufactured with their combat personas already installed. These walking tanks are capable of taking some serious damage before expiring on the battlefield.]]
}

CLASS_REPLIKA_SAPR = CLASS.index

function CLASS:OnSet(client)
end

function CLASS:OnCharacterCreated(client, character)
    local inventory = character:GetInventory()

    inventory:Add("ration_k4", 1)
    inventory:Add("id_sapr", 1, {
        skin = 18,
        name = character:GetName(),
        charId = character:GetID(),
        issued = Schema:GetSignalisDate()
    })

    if (SERVER) then
        local plugin = ix.plugin.Get("mnhrsuitrack")

        if (plugin and plugin.ApplySAPRChargenData) then
            plugin:ApplySAPRChargenData(character)
        end
    end
end