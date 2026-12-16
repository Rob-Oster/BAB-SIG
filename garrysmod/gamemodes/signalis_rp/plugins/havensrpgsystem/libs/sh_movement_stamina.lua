-- Out-of-combat movement from Helix walk/run config; stamina from Constitution.
-- SF2e Speed is combat movement budget only.

local rpg = ix.haven.rpg

function rpg.ResolveClass(character)
	if (!character) then return nil end
	local classId = character.vars and character.vars.class
	if (isstring(classId) and classId != "") then
		return ix.class.GetClass(classId)
	end
	return nil
end

--- Class speed multipliers no longer apply out of combat.
function rpg.ClassSpeedMultiplier(character)
	return 1
end

--- Out-of-combat: Helix walkSpeed only. SF2e Speed is a combat budget, not world move rate.
function rpg.ComputeWalkSpeed(character)
	return math.max(75, math.Round(tonumber(ix.config.Get("walkSpeed", 130)) or 130))
end

--- Out-of-combat: Helix runSpeed only.
function rpg.ComputeRunSpeed(character)
	local walk = rpg.ComputeWalkSpeed(character)
	local run = math.max(75, math.Round(tonumber(ix.config.Get("runSpeed", 225)) or 225))

	return math.max(walk + 10, run)
end

function rpg.ClassStaminaMaximum(character)
	local con = rpg.GetAttributeModifier and rpg.GetAttributeModifier(character, "con") or 0
	local level = rpg.GetLevel and rpg.GetLevel(character) or 1
	return math.max(50, 80 + con * 15 + level * 2)
end

function rpg.ApplyMovementSpeeds(client, character)
	if (!IsValid(client) or !character) then return end
	client:SetWalkSpeed(rpg.ComputeWalkSpeed(character))
	client:SetRunSpeed(rpg.ComputeRunSpeed(character))
end

function rpg.RefreshMovementSpeeds(client)
	if (!IsValid(client)) then return end
	local character = client:GetCharacter()
	if (character) then
		rpg.ApplyMovementSpeeds(client, character)
	end
end

--- Per-tick stamina delta the HUD bars use to predict drain, mirroring
--- `rpg.AdjustStaminaOffset`. Returns nil when there is nothing to predict.
function rpg.ComputeHelixStaminaOffset(client)
	if (!IsValid(client)) then return nil end
	local character = client:GetCharacter()
	if (!character) then return nil end

	local base = client:KeyDown(IN_SPEED) and client:OnGround() and client:GetVelocity():Length2D() > 40
		and -ix.config.Get("staminaDrain", 1)
		or ix.config.Get("staminaRegeneration", 1.75)

	return rpg.AdjustStaminaOffset(client, base)
end

function rpg.AdjustStaminaOffset(client, offset)
	if (!IsValid(client)) then return offset end
	local character = client:GetCharacter()
	if (!character) then return offset end
	local con = rpg.GetAttributeModifier(character, "con")
	-- Positive recovery bonus from CON; sprint drain slightly reduced
	if (offset > 0) then
		return offset * (1 + con * 0.05)
	end
	return offset * math.max(0.5, 1 - con * 0.03)
end

function rpg.ApplyCharacterMaxHealth(client, character)
	if (rpg.RefreshPhysicalStats and character) then
		rpg.RefreshPhysicalStats(character)
	end
end

function rpg.IsSkillEffectEnabled()
	return true
end
