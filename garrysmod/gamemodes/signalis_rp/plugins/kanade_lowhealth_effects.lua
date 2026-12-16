
PLUGIN.name = "Low health effects system"
PLUGIN.author = "Kanade"
PLUGIN.description = "Adds screen effects when the player has low health."
PLUGIN.license = [[meow]]

ix.lang.AddTable("english", {
	optLowHealthEffectsEnabled = "Enable low health effects.",
})

ix.config.Add("lowHealthEffectsSystemEnabled", true, "Enable the low health effects system", nil, {
	category = "Visual Effects"
})

ix.config.Add("lowHealthEffectsHealthThreshold", 25, "Low health effects threshold as percent of max health", nil, {
	data = {min = 1, max = 100},
	category = "Visual Effects"
})

ix.config.Add("lowHealthEffectsEnableHeartbeat", true, "Enable heartbeat on low health", nil, {
	category = "Visual Effects"
})

ix.config.Add("lowHealthEffectsEnableVignette", true, "Enable vignette on low health", nil, {
	category = "Visual Effects"
})

ix.config.Add("lowHealthEffectsEnableMuffleEffect", true, "Enable effect of sounds becoming muffled when low health", nil, {
	category = "Visual Effects"
})

ix.option.Add("lowHealthEffectsEnabled", ix.type.bool, true, {
	category = "Visual Effects"
})

if SERVER then
	resource.AddFile("materials/vgui/vignette_w.vmt")
	resource.AddFile("sound/lowhp/hbeat.wav")
end

if CLIENT then
	local intensity = 0
	local hpwait = 0
	local vig = surface.GetTextureID("vgui/vignette_w")

	local clr = {
		[ "$pp_colour_addr" ] = 0,
		[ "$pp_colour_addg" ] = 0,
		[ "$pp_colour_addb" ] = 0,
		[ "$pp_colour_brightness" ] = 0,
		[ "$pp_colour_contrast" ] = 1,
		[ "$pp_colour_colour" ] = 1,
		[ "$pp_colour_mulr" ] = 0,
		[ "$pp_colour_mulg" ] = 0,
		[ "$pp_colour_mulb" ] = 0
	}

	local function LowHP_HUDPaint()
		if !(ix.config.Get("lowHealthEffectsSystemEnabled", true)) or !(ix.option.Get("lowHealthEffectsEnabled", true)) then return end

		local ply = LocalPlayer()
		local hp = ply:Health()
		local maxHp = math.max(ply:GetMaxHealth(), 1)
		local hpFrac = math.Clamp(hp / maxHp, 0, 1)
		local thresholdFrac = math.Clamp(ix.config.Get("lowHealthEffectsHealthThreshold", 25) / 100, 0.01, 1)
		local x, y = ScrW(), ScrH()
		local FT = FrameTime()
		local belowThreshold = ply:Alive() and ply:Team() != TEAM_SPECTATOR and hpFrac <= thresholdFrac

		if ix.config.Get("lowHealthEffectsEnableMuffleEffect", true) then
			if belowThreshold then
				if not ply.lastDSP then
					ply:SetDSP(14)
					ply.lastDSP = 14
				end
			else
				if ply.lastDSP then
					ply:SetDSP(0)
					ply.lastDSP = nil
				end
			end
		end

		-- 0 at/above threshold, approaches 1 as HP goes toward 0
		local target = belowThreshold and math.Clamp(1 - (hpFrac / thresholdFrac), 0, 1) or 0
		intensity = math.Approach(intensity, target, FT * 3)

		if intensity > 0 then
			if ix.config.Get("lowHealthEffectsEnableVignette", true) then
				surface.SetDrawColor(0, 0, 0, 200 * intensity)
				surface.SetTexture(vig)
				surface.DrawTexturedRect(0, 0, x, y)
			end

			clr[ "$pp_colour_colour" ] = 1 - intensity
			DrawColorModify(clr)

			if ply:Alive() and ix.config.Get("lowHealthEffectsEnableHeartbeat", true) then
				local CT = CurTime()

				if CT > hpwait then
					ply:EmitSound("lowhp/hbeat.wav", 45 * intensity, 100 + 20 * intensity)
					hpwait = CT + 0.5
				end
			end
		end
	end

	hook.Add("HUDPaint", "LowHP_HUDPaint", LowHP_HUDPaint)
end
