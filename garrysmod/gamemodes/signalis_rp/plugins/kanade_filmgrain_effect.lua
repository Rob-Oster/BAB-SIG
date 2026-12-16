
PLUGIN.name = "Filmgrain effect"
PLUGIN.author = "Kanade"
PLUGIN.description = "Adds a filmgrain effect."
PLUGIN.license = [[meow]]

ix.lang.AddTable("english", {
	optFilmgrainEffectEnabled = "Enable filmgrain",
	optFilmgrainEffectAlpha = "Filmgrain noise transparency",
	optFilmgrainEffectAddAlpha = "Filmgrain noise addition",
	optFilmgrainEffectHealthScale = "Filmgrain low-HP intensity",
})

ix.config.Add("filmgrainEffectEnabled", true, "Whether or to enable the filmgrain effect", nil, {
	category = "Visual Effects"
})

if CLIENT then
	ix.option.Add("filmgrainEffectEnabled", ix.type.bool, true, {
		category = "Visual Effects"
	})

	ix.option.Add("filmgrainEffectAlpha", ix.type.number, 5, {
		category = "Visual Effects", min = 1, max = 25
	})

	ix.option.Add("filmgrainEffectAddAlpha", ix.type.number, 5, {
		category = "Visual Effects", min = 1, max = 25
	})

	-- 0 = grain never ramps with missing HP; 1 = full current hurt ramp.
	ix.option.Add("filmgrainEffectHealthScale", ix.type.number, 1, {
		category = "Visual Effects", min = 0, max = 1, decimals = 2
	})

	-- Debug command to list all RenderScreenspaceEffects hooks (finds duplicate grain renderers)
	concommand.Add("ix_filmgrain_debug", function()
		print("=== RenderScreenspaceEffects hooks ===")
		for name, fn in pairs(hook.GetTable().RenderScreenspaceEffects or {}) do
			local info = debug.getinfo(fn)
			print(string.format("  %s - %s:%d", name, info.short_src or "?", info.linedefined or 0))
		end
		print("=== Convars ===")
		print("  pp_filmgrain:", GetConVar("pp_filmgrain") and GetConVar("pp_filmgrain"):GetInt() or "N/A")
		print("  pp_filmgrain_alpha:", GetConVar("pp_filmgrain_alpha") and GetConVar("pp_filmgrain_alpha"):GetInt() or "N/A")
		print("  pp_filmgrain_addalpha:", GetConVar("pp_filmgrain_addalpha") and GetConVar("pp_filmgrain_addalpha"):GetInt() or "N/A")
		print("=== Helix options ===")
		print("  filmgrainEffectEnabled:", ix.option.Get("filmgrainEffectEnabled", true))
		print("  filmgrainEffectAlpha:", ix.option.Get("filmgrainEffectAlpha", 5))
		print("  filmgrainEffectAddAlpha:", ix.option.Get("filmgrainEffectAddAlpha", 5))
		print("  filmgrainEffectHealthScale:", ix.option.Get("filmgrainEffectHealthScale", 1))
		print("=== Materials ===")
		print("  filmgrain/noise:", NoiseTexture and (NoiseTexture:IsError() and "ERROR" or "OK") or "nil")
		print("  filmgrain/noiseadd:", NoiseTexture2 and (NoiseTexture2:IsError() and "ERROR" or "OK") or "nil")
	end)

	local NoiseTexture = Material("filmgrain/noise")
	local NoiseTexture2 = Material("filmgrain/noiseadd")

	-- Hurt ramp baked into the old always-on feel: up to +6 alpha at 0 HP (scale 1).
	local HURT_ALPHA_BONUS = 6

	ix.filmgrain = ix.filmgrain or {}

	local function IsFilmgrainEnabled()
		if (ix.config.Get("filmgrainEffectEnabled", true) != true) then
			return false
		end

		-- Explicit != true so a stored false can never fall through as enabled.
		if (ix.option.Get("filmgrainEffectEnabled", true) != true) then
			return false
		end

		return true
	end

	local function GetHurtFactor()
		local scale = math.Clamp(ix.option.Get("filmgrainEffectHealthScale", 1) or 0, 0, 1)

		if (scale <= 0) then
			return 0
		end

		local ply = LocalPlayer()

		if (!IsValid(ply) or !ply:Alive()) then
			return 0
		end

		local maxHp = math.max(ply:GetMaxHealth(), 1)
		local missing = math.Clamp(1 - (ply:Health() / maxHp), 0, 1)

		return missing * scale
	end

	--- First-pass grain only (filmgrain/noise). Used by the Signalis menu plate.
	function ix.filmgrain.PaintNoise(x, y, w, h, alpha)
		if (!NoiseTexture or NoiseTexture:IsError()) then
			return
		end

		alpha = math.Clamp(math.floor(alpha or ix.option.Get("filmgrainEffectAlpha", 5)), 0, 255)

		if (alpha <= 0) then
			return
		end

		surface.SetMaterial(NoiseTexture)
		surface.SetDrawColor(255, 255, 255, alpha)
		surface.DrawTexturedRect(x or 0, y or 0, w or ScrW(), h or ScrH())
	end

	-- The workshop filmgrain addon(s) register the same "FilmGrain" hook name
	-- and ignore Helix options entirely (they read pp_filmgrain convars). Hook
	-- names are unique, so last writer wins — remove any addon registration
	-- before installing this option-driven version.
	hook.Remove("RenderScreenspaceEffects", "FilmGrain")

	-- Another workshop addon (healthtostatic.lua) adds HP-based grain that
	-- also ignores Helix options. Remove it so only this plugin controls grain.
	hook.Remove("RenderScreenspaceEffects", "HealthGrain")

	-- The addon version reads the saved pp_filmgrain client convar; force it off
	-- so a stale saved value can't keep grain alive behind the plugin's back.
	if (GetConVar("pp_filmgrain")) then
		RunConsoleCommand("pp_filmgrain", "0")
	end

	hook.Add("RenderScreenspaceEffects", "FilmGrain", function()
		if (!IsFilmgrainEnabled()) then
			return
		end

		local hurt = GetHurtFactor()
		local hurtBonus = hurt * HURT_ALPHA_BONUS
		local alpha = math.Clamp(ix.option.Get("filmgrainEffectAlpha", 5) + hurtBonus, 0, 255)
		-- The additive layer is the heavy one: base value keeps the x10 feel,
		-- but the hurt bonus only adds a fraction so low HP doesn't white out.
		local addalpha = math.Clamp(
			ix.option.Get("filmgrainEffectAddAlpha", 5) * 10 + hurtBonus * 4,
			0,
			255
		)

		if (NoiseTexture and !NoiseTexture:IsError() and alpha > 0) then
			surface.SetMaterial(NoiseTexture)
			surface.SetDrawColor(255, 255, 255, alpha)
			surface.DrawTexturedRect(0, 0, ScrW(), ScrH())
		end

		if (NoiseTexture2 and !NoiseTexture2:IsError() and addalpha > 0) then
			surface.SetMaterial(NoiseTexture2)
			surface.SetDrawColor(255, 255, 255, addalpha)
			surface.DrawTexturedRect(0, 0, ScrW(), ScrH())
		end
	end)
end

-- Addon: https://steamcommunity.com/sharedfiles/filedetails/?id=3188660391
-- Creator: https://steamcommunity.com/id/Arifuwu
