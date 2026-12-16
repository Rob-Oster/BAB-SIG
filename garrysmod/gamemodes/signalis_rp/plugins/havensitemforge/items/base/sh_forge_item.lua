-- base for all forge-created items. keeps width/height and quality/tooltip stuff in one place.

ITEM.name = "Forge Item"
ITEM.description = "Custom item from the forge."
ITEM.width = 1
ITEM.height = 1
ITEM.category = "Miscellaneous"

function ITEM:GetWidth()
    return self.width or 1
end

function ITEM:GetHeight()
    return self.height or 1
end

-- return number or nil so weight plugin and others can safely compare/display (no string)
function ITEM:GetWeight()
    local w = self.weight
    return (w ~= nil and w ~= "") and tonumber(w) or nil
end

function ITEM:GetQuality()
	-- Instance overrides live in data.quality (spawn / persistence). Without this, `self.quality`
	-- falls through the metatable to ITEM.quality (template default) and tooltips ignore data.
	if self.GetData and type(self.GetData) == "function" then
		local q = self:GetData("quality", nil)
		if q ~= nil and q ~= "" then
			return tostring(q)
		end
	end
	if istable(self.data) and self.data.quality ~= nil and self.data.quality ~= "" then
		return tostring(self.data.quality)
	end
	local rq = rawget(self, "quality")
	if rq ~= nil and rq ~= "" then
		return tostring(rq)
	end
	return nil
end

-- tooltip quality/desc is handled in the hook (needs the qualities table there)
function ITEM:PopulateTooltip(tooltip)
    -- base just leaves it to the hook for quality + rich desc. items can override to add more rows.
end

-- Do not define Drop/Take here. Helix adds item.functions.drop and item.functions.take (lowercase)
-- in sh_item.lua. We only merge custom forge functions in applyTemplateToItem.
