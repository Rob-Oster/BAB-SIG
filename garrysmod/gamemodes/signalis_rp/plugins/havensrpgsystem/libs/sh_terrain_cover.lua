-- Difficult terrain volumes + soft-cover grade suggestions (Pass 2).

ix.haven = ix.haven or {}
ix.haven.rpg = ix.haven.rpg or {}

local rpg = ix.haven.rpg

function rpg.GetTerrainMoveMult(pos)
	if (!pos) then
		return 1
	end

	local best = 1

	for _, ent in ipairs(ents.FindByClass("ix_sf2e_terrain")) do
		if (!IsValid(ent)) then
			continue
		end

		local mult = 2

		if (isfunction(ent.GetTerrainMultiplier)) then
			mult = ent:GetTerrainMultiplier() or 2
		end

		local inside = false

		if (isfunction(ent.ContainsPoint)) then
			inside = ent:ContainsPoint(pos) == true
		else
			local mins, maxs = ent:WorldSpaceAABB()
			inside = pos:WithinAABox(mins, maxs)
		end

		if (inside) then
			best = math.max(best, mult)
		end
	end

	return best
end

--- Suggest a cover grade from a quick LOS / world-trace assist (Foundry still confirms).
function rpg.SuggestCoverGrade(attacker, target)
	if (!IsValid(attacker) or !IsValid(target)) then
		return "none"
	end

	local startPos = isfunction(attacker.EyePos) and attacker:EyePos() or attacker:WorldSpaceCenter()
	local endPos = isfunction(target.EyePos) and target:EyePos() or target:WorldSpaceCenter()

	local tr = util.TraceLine({
		start = startPos,
		endpos = endPos,
		filter = {attacker, target},
		mask = MASK_SHOT
	})

	if (!tr.Hit or tr.Entity == target) then
		-- Clear LOS: maybe partial soft cover from nearby props.
		local mid = (startPos + endPos) * 0.5
		local soft = util.TraceHull({
			start = startPos,
			endpos = endPos,
			mins = Vector(-12, -12, -12),
			maxs = Vector(12, 12, 12),
			filter = {attacker, target},
			mask = MASK_SHOT
		})

		if (soft.Hit and soft.Entity != target) then
			return "lesser"
		end

		return "none"
	end

	-- Solid world hit between them.
	if (tr.HitWorld) then
		local frac = tonumber(tr.Fraction) or 1

		if (frac < 0.45) then
			return "greater"
		end

		if (frac < 0.75) then
			return "standard"
		end

		return "lesser"
	end

	if (IsValid(tr.Entity)) then
		return "standard"
	end

	return "lesser"
end
