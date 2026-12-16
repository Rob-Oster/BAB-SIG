-- BLACKWALL sanity toggles. One checkbox per default colorway; enabling one
-- switches the addon's palette and powers the renderer on. Disabling falls
-- back to another active BLACKWALL checkbox before shutting the effect down.

local COLORWAYS = {
	{ id = "lidar_cyan",  name = "LIDAR CYAN",  order = 30, index = 0 }, -- classic cyan
	{ id = "lidar_red",   name = "LIDAR RED",   order = 31, index = 1 }, -- Blackwall red
	{ id = "lidar_green", name = "LIDAR GREEN", order = 32, index = 2 }, -- matrix green
}

for _, cw in ipairs(COLORWAYS) do
	ix.sanity.Register({
		id = cw.id,
		name = cw.name,
		category = "Visual",
		order = cw.order,
	})
end

if (!CLIENT) then return end

local function blackwallReady()
	return BLACKWALL and isfunction(BLACKWALL.SetEnabled)
end

-- OnDisabled runs before the flag clears, so callers pass the effect being
-- disabled and it is skipped here.
local function activeColorwayIndex(excludeId)
	for _, cw in ipairs(COLORWAYS) do
		if (cw.id != excludeId and ix.sanity.IsLocalEffectActive(cw.id)) then
			return cw.index
		end
	end
end

local function blackwallApply(index, enable)
	if (!blackwallReady()) then return end

	local cv = GetConVar("blackwall_colorway")

	if (cv and tonumber(cv:GetInt()) ~= index) then
		cv:SetInt(index) -- fires the addon's palette/geometry reset callback
	end

	BLACKWALL.SetEnabled(enable and true or false)
end

local function blackwallEnable(cw)
	blackwallApply(cw.index, true)
end

local function blackwallDisable(excludeId)
	-- Another BLACKWALL checkbox still on? Just switch to its colorway.
	local other = activeColorwayIndex(excludeId)

	if (other ~= nil) then
		blackwallApply(other, true)
		return
	end

	blackwallApply(0, false)
end

for _, cw in ipairs(COLORWAYS) do
	ix.sanity.HookLocalEffect(cw.id, {
		OnEnabled = function()
			blackwallEnable(cw)
		end,
		OnDisabled = function()
			blackwallDisable(cw.id)
		end,
	})
end
