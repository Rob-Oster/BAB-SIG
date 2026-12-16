
ix.sanity.Register({
	id = "death_fog",
	name = "Death fog",
	category = "Visual",
	order = 20,
})

if (!CLIENT) then return end

--- World fog from `SetupWorldFog` runs only on **this** machine’s render path. Combined with
--- `ix.sanity.IsLocalEffectActive` (driven by **LocalPlayer**’s character flags in `cl_state.lua`),
--- only the player who has the effect enabled sees it — not other clients, not the server.

local HOOK_FOG = "ixSanity.DeathFogWorldFog"

local MAT_FOG_LINEAR = MATERIAL_FOG_LINEAR or 1

local function deathFogSetupWorldFog()
	if (!ix.sanity.IsLocalEffectActive("death_fog")) then return end

	local ply = LocalPlayer()
	if (!IsValid(ply) or !ply:GetCharacter()) then return end

	local t = CurTime()
	--- Silent Hill–style cold ash / industrial grey; distances breathe slightly.
	local fogStart = 12 + math.sin(t * 0.31) * 18
	local fogEnd = 720 + math.sin(t * 0.19) * 140

	render.FogMode(MAT_FOG_LINEAR)
	render.FogStart(fogStart)
	render.FogEnd(fogEnd)
	render.FogMaxDensity(1)
	--- Desaturated blue-grey haze
	render.FogColor(118, 122, 128)

	return true
end

ix.sanity.HookLocalEffect("death_fog", {
	OnEnabled = function()
		hook.Add("SetupWorldFog", HOOK_FOG, deathFogSetupWorldFog)
	end,
	OnDisabled = function()
		hook.Remove("SetupWorldFog", HOOK_FOG)
	end,
})
