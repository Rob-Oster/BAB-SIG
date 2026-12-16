
ix.sanity.Register({
	id = "vision_blur",
	name = "Vision blur",
	category = "Visual",
	order = 12,
})

if (!CLIENT) then return end

local function visionBlurRenderPP()
	if (!ix.sanity.IsLocalEffectActive("vision_blur")) then return end
	if (!isfunction(ix.sanity.MovementStress)) then return end

	local norm, stress = ix.sanity.MovementStress()

	if (isfunction(DrawMotionBlur)) then
		local addA = math.Clamp(0.36 - stress * 0.3, 0.05, 0.4)
		local drawA = math.Clamp(0.5 + stress * 0.44, 0.5, 0.97)
		local delay = math.Clamp(0.038 - norm * 0.031, 0.003, 0.042)
		DrawMotionBlur(addA, drawA, delay)
	end

	if (isfunction(DrawToyTown) and stress > 0.08) then
		local passes = math.Clamp(math.floor(1 + stress * 3.2), 1, 5)
		local band = math.Clamp(48 + stress * ScrH() * 0.42, 48, ScrH() * 0.48)
		DrawToyTown(passes, band)
	end
end

ix.sanity.HookLocalEffect("vision_blur", {
	OnEnabled = function()
		--- Lower priority runs earlier so tunnel / vignette can draw after blur.
		hook.Add("RenderScreenspaceEffects", "ixSanity.VisionBlurPP", visionBlurRenderPP, -20)
	end,
	OnDisabled = function()
		hook.Remove("RenderScreenspaceEffects", "ixSanity.VisionBlurPP")
	end,
})
