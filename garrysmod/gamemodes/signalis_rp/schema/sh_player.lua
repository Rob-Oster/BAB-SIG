
local meta = FindMetaTable("Player")

local FEMALE_MODELS = {
	["models/replika/signalis_fg2/f_geshtalt.mdl"] = true,
	["models/female/f_geshtalt.mdl"] = true,
}

local MALE_MODELS = {
	["models/male/m_geshtalt.mdl"] = true,
}

local function IsFemaleModel(model)
	if (!isstring(model) or model == "") then
		return
	end

	if (FEMALE_MODELS[model]) then
		return true
	end

	if (MALE_MODELS[model]) then
		return false
	end
end

--- Helix `PlayerLoadout` uses this when restoring `client.sleepiness` (see `helix/.../sv_hooks.lua`).
--- `kanade_sleep` defined this; keep a stub when that plugin is disabled so loadout can finish (keys, items, etc.).
function meta:GetMaxSleepiness()
	return 0
end

function meta:IsFemale()
	local character = self:GetCharacter()

	if character then
		local modelGender = IsFemaleModel(self:GetModel())

		if (modelGender != nil) then
			return modelGender
		end

		local class = ix.class.GetClass(character.vars.class)

		if self:IsReplika() then
			return character.vars.class != "replika_adlr"
		end

		if class then
			for k,v in pairs(class.models) do
				if v.mdl == self:GetModel() then
					if v.gender then
						return v.gender == "female"
					end
					break
				end
			end
		end
	end

	return false
end

function meta:IsReplika()
	return self:Team() == FACTION_REPLIKA or string.find(self:GetCharacter().vars.class:lower(), "replika")
end

function meta:GetPitch()
	local character = self:GetCharacter()
	if character then
		local class = ix.class.GetClass(character.vars.class)

		if character.vars.faction == "replika" then
			return class.talkPitch or 100
		end

		if character.vars.faction == "gestalt" then
			return character.vars.pitch or 100
		end
	end

	return 100
end

function meta:GetTalkPitchAndSpeed()
	local character = self:GetCharacter()
	if character then
		local class = ix.class.GetClass(character.vars.class)

		if character.vars.faction == "replika" then
			return class.talkPitch, class.talkSpeed or 1
		end

		if character.vars.faction == "gestalt" then
			return character.vars.pitch or 100, character.vars.talkspeed or 1
		end
	end

	return 100, 1
end

function meta:IsBioresonant()
	local character = self:GetCharacter()

	if (!character) then
		return false
	end

	local rpg = ix.haven and ix.haven.rpg

	if (rpg and rpg.GetCharacterBioresonanceTier) then
		if (rpg.GetCharacterBioresonanceTier(character) >= 1) then
			return true
		end
	end

	local classTable = ix.class.GetClass(character.vars.class)

	if (classTable and classTable.isBioresonant) then
		return true
	end

	return false
end

function meta:IsReplika()
	return self:Team() == FACTION_REPLIKA or string.find(self:GetCharacter().vars.class:lower(), "replika")
end

function meta:IsStaff()
	return self:IsAdmin() || self:IsUserGroup("operator") || self:IsUserGroup("moderator") || self:IsUserGroup("gamemaster")
end
