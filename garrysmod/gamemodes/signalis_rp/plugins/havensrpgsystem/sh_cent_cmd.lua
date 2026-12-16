-- Shared CENT commands + recognition helpers. Register commands on both realms for Helix autocomplete.

local rpg = ix.haven.rpg
local RECOG_DATA = "haven_cent_recog"

function rpg.CentIsRecognized(character, persistId)
	if (!character or !isstring(persistId) or persistId == "") then
		return false
	end

	local recog = character:GetData(RECOG_DATA, {})

	return istable(recog) and recog[persistId] == true
end

if (SERVER) then
	function rpg.CentRecognize(character, persistId)
		if (!character or !isstring(persistId) or persistId == "") then
			return false
		end

		local recog = rpg.CopyTable(character:GetData(RECOG_DATA, {}), {})
		recog[persistId] = true
		character:SetData(RECOG_DATA, recog)

		return true
	end
end

local function aimedCent(client)
	local ent = client:GetEyeTrace().Entity

	if (IsValid(ent) and ent:GetClass() == "ix_haven_cent") then
		return ent
	end
end

local function parseBool(value)
	value = string.lower(string.Trim(tostring(value or "")))

	return value == "1" or value == "true" or value == "yes" or value == "on"
end

local function parseColor(value)
	local r, g, b, a = string.match(value, "(%d+)%s+(%d+)%s+(%d+)%s*(%d*)")

	if (!r) then
		return nil
	end

	return Color(tonumber(r), tonumber(g), tonumber(b), tonumber(a) != nil and tonumber(a) or 255)
end

ix.command.Add("CentEditor", {
	description = "Open the CENT creator UI for a new draft or the aimed CENT.",
	adminOnly = true,
	OnRun = function(self, client)
		if (CLIENT) then
			return
		end

		local ent = rpg.GetAimedCent and rpg.GetAimedCent(client) or nil

		if (rpg.OpenCentEditor) then
			rpg.OpenCentEditor(client, ent)
		end
	end
})

ix.command.Add("CentSpawn", {
	description = "Spawn a CENT from a preset id.",
	adminOnly = true,
	arguments = ix.type.string,
	OnRun = function(self, client, presetId)
		if (CLIENT) then
			return
		end

		local tr = client:GetEyeTrace()
		local spawnPos = (rpg.SnapCentGroundPos and rpg.SnapCentGroundPos(tr.HitPos, nil, 0)) or tr.HitPos
		local ent = rpg.SpawnCentFromPreset(presetId, spawnPos, Angle(0, client:EyeAngles().y, 0))

		if (!IsValid(ent)) then
			return "Unknown preset or spawn failed. Try /CentListPresets."
		end

		undo.Create("CENT")
		undo.AddEntity(ent)
		undo.SetPlayer(client)
		undo.Finish()

		return "Spawned CENT preset " .. presetId
	end
})

ix.command.Add("CentListPresets", {
	description = "List saved CENT preset ids.",
	adminOnly = true,
	OnRun = function(self, client)
		if (CLIENT) then
			return
		end

		if (rpg.LoadCentPresets) then
			rpg.LoadCentPresets()
		end

		local ids = {}

		for id in pairs(rpg.centPresets or {}) do
			ids[#ids + 1] = id
		end

		table.sort(ids)

		if (#ids < 1) then
			return "No CENT presets saved yet."
		end

		return "Presets: " .. table.concat(ids, ", ")
	end
})

--- Look at a CENT, then: /CentSet ac 18
ix.command.Add("CentSet", {
	description = "Edit a field on the aimed CENT before /CentSavePreset.",
	adminOnly = true,
	arguments = {
		ix.type.string,
		ix.type.text
	},
	OnRun = function(self, client, field, value)
		if (CLIENT) then
			return
		end

		local ent = aimedCent(client)

		if (!IsValid(ent)) then
			return "Look at a CENT."
		end

		field = string.lower(string.Trim(field or ""))
		value = string.Trim(value or "")

		local sheet = ent:GetCombatSheet()

		if (field == "name") then
			ent:SetCentName(value)
		elseif (field == "description" or field == "desc") then
			ent:SetCentDesc(value)
		elseif (field == "unrecognized" or field == "unrecognizedname" or field == "cover") then
			ent:SetUnrecognizedName(value)
		elseif (field == "persistent" or field == "persistentaction") then
			ent:SetPersistentAction(value)
		elseif (field == "emergent" or field == "emergentaction") then
			ent:SetEmergentAction(value)
		elseif (field == "custom" or field == "custominfo" or field == "info") then
			ent:SetCustomInfo(value)
		elseif (field == "allowinspect" or field == "inspect") then
			ent:SetAllowInspect(parseBool(value))
		elseif (field == "knownpublicly" or field == "public" or field == "known") then
			ent:SetKnownPublicly(parseBool(value))
		elseif (field == "model") then
			if (!util.IsValidModel(value)) then
				return "Invalid model path."
			end

			ent:SetModel(value)
			ent.CentModel = value
		elseif (field == "material") then
			ent:SetMaterial(value)
		elseif (field == "color") then
			local col = parseColor(value)

			if (!col) then
				return "Color format: R G B [A]"
			end

			ent:SetColor(col)
		elseif (field == "skin") then
			ent:SetSkin(math.max(0, math.floor(tonumber(value) or 0)))
		elseif (field == "bodygroup") then
			local id, group = string.match(value, "(%S+)%s+(%d+)")

			if (!id) then
				return "Bodygroup format: id|name value"
			end

			local index = tonumber(id)

			if (!index and ent.FindBodygroupByName) then
				index = ent:FindBodygroupByName(id)
			end

			if (index == nil or index < 0) then
				return "Unknown bodygroup id/name on this model."
			end

			ent:SetBodygroup(index, tonumber(group) or 0)
		elseif (field == "submaterial") then
			local id, path = string.match(value, "(%d+)%s+(.+)")

			if (!id or !path) then
				return "Submaterial format: index path"
			end

			ent:SetSubMaterial(tonumber(id), string.Trim(path))
		elseif (field == "sequence") then
			local seq = ent:LookupSequence(value)

			if (!seq or seq < 0) then
				return "Unknown sequence on this model."
			end

			ent:ResetSequence(seq)
			ent:SetCycle(0)
			ent:SetPlaybackRate(1)
			ent.SequenceName = value
		elseif (field == "weapons") then
			local weapons = {}

			for token in string.gmatch(value, "([^,]+)") do
				token = string.Trim(token)

				if (token != "") then
					weapons[#weapons + 1] = token
				end
			end

			ent.SheetWeapons = weapons
		elseif (field == "allegiance") then
			ent:SetAllegiance(value)
		elseif (field == "level") then
			ent:SetSheetLevel(math.max(1, math.floor(tonumber(value) or 1)))
		elseif (field == "ac") then
			ent:SetSheetAC(math.floor(tonumber(value) or sheet.ac or 15))
		elseif (field == "maxhp" or field == "hp" or field == "max_hp") then
			local hp = math.max(1, math.floor(tonumber(value) or sheet.maxHp or 20))

			ent:SetSheetMaxHP(hp)
			ent:SetMaxHealth(hp)
			ent:SetHealth(hp)
		elseif (field == "speed") then
			ent.SheetSpeed = math.max(0, math.floor(tonumber(value) or sheet.speed or 25))
		elseif (field == "flyingspeed" or field == "flyspeed" or field == "flying_speed") then
			ent.SheetFlyingSpeed = math.max(0, math.floor(tonumber(value) or sheet.flyingSpeed or 0))
			ent:SetNWInt("ixCentFlyingSpeed", ent.SheetFlyingSpeed)

			if (ent.SheetFlyingSpeed <= 0) then
				ent:SetNWBool("ixCentFlightMode", false)
			end
		elseif (field == "rotatepitchfly" or field == "rotatepitchwhenflying" or field == "rotateyawfly" or field == "rotateyawwhenflying") then
			local on = !(value == "0" or value == "false" or value == "no" or value == "off")
			ent.SheetRotatePitchWhenFlying = on
			ent.SheetRotateYawWhenFlying = on
			ent:SetNWBool("ixCentRotatePitchFly", on)
			ent:SetNWBool("ixCentRotateYawFly", on)
		elseif (field == "perception") then
			ent.SheetPerception = math.floor(tonumber(value) or sheet.perception or 4)
		elseif (field == "attack" or field == "attackmod") then
			ent.SheetAttackMod = math.floor(tonumber(value) or sheet.attackMod or 5)
		else
			return "Unknown field. Try name, unrecognized, description, persistent, emergent, custom, allowinspect, knownpublicly, model, material, color, skin, bodygroup, submaterial, sequence, weapons, allegiance, level, ac, maxhp, speed, flyingspeed, rotatepitchfly, perception, attack."
		end

		ent.CombatSheet = nil
		ent:GetCombatSheet()

		local out = ent:GetCombatSheet()

		return string.format("CENT updated. %s / %s | L%d AC%d HP%d | inspect=%s public=%s",
			out.name, out.unrecognizedName or "?", out.level, out.ac, out.maxHp,
			tostring(ent:GetAllowInspect()), tostring(ent:GetKnownPublicly()))
	end
})

ix.command.Add("CentSavePreset", {
	description = "Save the aimed CENT as a named preset.",
	adminOnly = true,
	arguments = ix.type.string,
	OnRun = function(self, client, presetId)
		if (CLIENT) then
			return
		end

		local ent = aimedCent(client)

		if (!IsValid(ent)) then
			return "Look at a CENT."
		end

		presetId = string.gsub(string.lower(string.Trim(presetId or "")), "%s+", "_")

		if (presetId == "") then
			return "Give the preset an id, e.g. /CentSavePreset protektor_elite"
		end

		local state = ent:SerializeState()
		-- Presets are templates; each spawn gets a fresh PersistID.
		state.persistId = nil
		state.pos = nil
		state.angles = nil
		state.hp = state.maxHp

		rpg.SaveCentPreset(presetId, state)

		return "Saved preset " .. presetId .. " (database table ix_haven_cent_presets)"
	end
})

ix.command.Add("CentRecognize", {
	description = "Grant recognition of the aimed CENT to yourself or a target.",
	adminOnly = true,
	arguments = {bit.bor(ix.type.player, ix.type.optional)},
	OnRun = function(self, client, target)
		if (CLIENT) then
			return
		end

		local ent = aimedCent(client)

		if (!IsValid(ent)) then
			return "Look at a CENT."
		end

		target = IsValid(target) and target or client
		local character = target:GetCharacter()

		if (!character) then
			return "Target has no character."
		end

		rpg.CentRecognize(character, ent:GetPersistID())

		return string.format("%s now recognizes %s.", target:Name(), ent:GetCentName())
	end
})

ix.command.Add("CentPullCombat", {
	description = "Pull the aimed player or CENT into your current combat (or start one).",
	adminOnly = true,
	OnRun = function(self, client)
		if (CLIENT) then
			return
		end

		local tr = client:GetEyeTrace()
		local target = tr.Entity

		if (!IsValid(target)) then
			return "No target."
		end

		local enc = rpg.combat.Get(client:GetNWInt("ixSf2eCombatId", 0))

		if (!enc) then
			rpg.combat.Begin({
				{ent = client, allegiance = client:GetCharacter() and rpg.GetAllegiance(client:GetCharacter()) or rpg.DEFAULT_ALLEGIANCE_PLAYER},
				{ent = target, allegiance = target:IsPlayer() and (target:GetCharacter() and rpg.GetAllegiance(target:GetCharacter()) or rpg.DEFAULT_ALLEGIANCE_PLAYER) or rpg.DEFAULT_ALLEGIANCE_CENT}
			})

			return "Combat formed. Roll initiative, then Start Combat."
		end

		local alleg = rpg.DEFAULT_ALLEGIANCE_CENT

		if (target:IsPlayer() and target:GetCharacter()) then
			alleg = rpg.GetAllegiance(target:GetCharacter())
		end

		rpg.combat.AddCombatant(enc, target, alleg)

		if (target:IsPlayer()) then
			target:SetNWBool("ixSf2eInCombat", true)
			target:SetNWInt("ixSf2eCombatId", enc.id)
		end

		rpg.combat.SortInitiative(enc)

		if (rpg.combat.Sync) then
			rpg.combat.Sync(enc)
		end

		return "Pulled into combat."
	end
})
