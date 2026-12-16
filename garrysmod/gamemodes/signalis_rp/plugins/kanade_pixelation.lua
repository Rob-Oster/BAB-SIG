PLUGIN.name = "Pixelation effect"
PLUGIN.author = "Kanade"
PLUGIN.description = "Adds a pixelation effect to the screen"
PLUGIN.license = [[meow]]

ix.lang.AddTable("english", {
	optPixelationEffectPixelSize = "Pixelation size",
})

-- Server-only on/off. Players can only adjust intensity (min 1).
ix.config.Add("pixelationEffectEnable", true, "Whether the pixelation effect is enabled on this server", nil, {
	category = "Visual Effects"
})

if (CLIENT) then
	ix.option.Add("pixelationEffectPixelSize", ix.type.number, 2, {
		category = "Visual Effects", min = 1, max = 16
	})

	local post_process = {
		Materials = {
			RT = nil,
			Mat = nil
		},
		Wait = 0
	}

	post_process.RebuildMaterials = function()
		if (post_process.Wait > SysTime()) then return end

		local w, h = ScrW(), ScrH()

		post_process.Materials.RT = GetRenderTarget("pixelation_rt", w, h, RT_SIZE_NO_CHANGE, MATERIAL_RT_DEPTH_SEPARATE, 1, 0, IMAGE_FORMAT_BGRA8888)
		post_process.Materials.Mat = CreateMaterial("pixelation_material", "UnlitGeneric", {
			["$basetexture"] = post_process.Materials.RT:GetName()
		})
		post_process.Materials.Mat:SetInt("$flags", bit.bor(post_process.Materials.Mat:GetInt("$flags"), 32768))
		post_process.Wait = SysTime() + 1
	end

	post_process.Draw = function()
		local mat, rt = post_process.Materials.Mat, post_process.Materials.RT

		if (not mat or not rt) then
			return post_process.RebuildMaterials()
		end

		-- Size 1 is a true 1:1 pass (softest allowed); 2+ downscales.
		local pixelLevel = math.max(1, math.floor(ix.option.Get("pixelationEffectPixelSize", 2) or 2))
		local w, h = ScrW(), ScrH()

		if (pixelLevel < 2) then return end

		render.CopyRenderTargetToTexture(render.GetScreenEffectTexture())

		local wDiv, hDiv = math.ceil(w / pixelLevel), math.ceil(h / pixelLevel)
		render.PushRenderTarget(post_process.Materials.RT, 0, 0, wDiv, hDiv)
			render.DrawTextureToScreenRect(render.GetScreenEffectTexture(), 0, 0, wDiv, hDiv)
		render.PopRenderTarget()

		surface.SetDrawColor(255, 255, 255)
		surface.SetMaterial(post_process.Materials.Mat)

		render.PushFilterMag(1)
			surface.DrawTexturedRect(0, 0, math.ceil(w * pixelLevel), math.ceil(h * pixelLevel))
		render.PopFilterMag()
	end

	--- Draw sharp world/HUD text after pixelation so it is not baked into the RT.
	--- Always fires (even when the effect is off) so listeners only need one hook.
	--- Runs in a 2D context — wrap 3D2D in cam.Start3D() / cam.End3D().
	--- Prefer PostDrawHUD for overhead text if other screenspace effects also run;
	--- use this hook when you specifically need to paint immediately after the pixel pass.
	function PLUGIN:RenderScreenspaceEffects()
		if (ix.config.Get("pixelationEffectEnable", true) == true) then
			post_process.Draw()
		end

		hook.Run("PostPixelationEffect")
	end
end

-- Addon: https://steamcommunity.com/sharedfiles/filedetails/?id=2874593084&searchtext=pixel
-- Creator: https://steamcommunity.com/id/NotSoKodya
