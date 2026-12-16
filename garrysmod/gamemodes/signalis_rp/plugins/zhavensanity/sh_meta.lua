
local CHAR = ix.meta.character

function CHAR:GetSanityEffectSet()
	return ix.sanity.ParseEnabled(self.GetHavenSanityEffects and self:GetHavenSanityEffects() or "")
end

if (SERVER) then
	--- @param set table<string, boolean>
	function CHAR:SetSanityEffectSet(set)
		self:SetHavenSanityEffects(ix.sanity.SerializeEnabled(set))
	end

	--- @param id string
	--- @param enabled boolean
	function CHAR:SetSanityEffectEnabled(id, enabled)
		id = tostring(id or ""):lower():Trim()
		if (id == "" or !ix.sanity.Get(id)) then return false end
		local set = self:GetSanityEffectSet()
		if (enabled) then
			set[id] = true
		else
			set[id] = nil
		end
		self:SetSanityEffectSet(set)
		return true
	end
end
