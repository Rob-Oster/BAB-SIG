TOOL.Tab = "Main"
TOOL.Category = "Haven's Tools"
TOOL.Name = "#tool.haven_mass_insanity.name"
TOOL.Command = "gmod_tool haven_mass_insanity"
TOOL.ConfigName = "haven_mass_insanity"
TOOL.AddToMenu = false

TOOL.ClientConVar = {
	radius = "512",
	effects = ""
}

TOOL.Information = {
	{name = "left"},
	{name = "right"}
}

local RADIUS_MIN = 32
local RADIUS_MAX = 64000

local function isAdmin(ply)
	return IsValid(ply) and ply:IsAdmin()
end

local function getRadius(tool)
	return math.Clamp(tonumber(tool:GetClientNumber("radius", 512)) or 512, RADIUS_MIN, RADIUS_MAX)
end

local function getSelectedEffects(tool)
	local raw = ""

	if (CLIENT) then
		local cv = GetConVar("haven_mass_insanity_effects")
		raw = cv and cv:GetString() or ""
	else
		raw = tool:GetClientInfo("effects") or ""
	end

	if (ix.sanity and ix.sanity.SerializeEnabled and ix.sanity.ParseEnabled) then
		return ix.sanity.SerializeEnabled(ix.sanity.ParseEnabled(raw))
	end

	return tostring(raw or ""):Trim()
end

--- Sphere is centered on the aim point (where you're looking), not your body.
local function rangeOrigin(ply, trace)
	if (istable(trace) and isvector(trace.HitPos)) then
		return trace.HitPos
	end

	if (IsValid(ply)) then
		local tr = ply:GetEyeTrace()

		if (tr and isvector(tr.HitPos)) then
			return tr.HitPos
		end

		return ply:EyePos()
	end

	return vector_origin
end

local function playersInRadius(origin, radius)
	local r2 = radius * radius
	local hits = {}

	for _, ply in ipairs(player.GetAll()) do
		if (IsValid(ply) and ply:GetCharacter() and ply:GetPos():DistToSqr(origin) <= r2) then
			hits[#hits + 1] = ply
		end
	end

	return hits
end

function TOOL:LeftClick(trace)
	if (CLIENT) then
		return true
	end

	local owner = self:GetOwner()

	if (!isAdmin(owner)) then
		return false
	end

	local raw = getSelectedEffects(self)
	local radius = getRadius(self)
	local targets = playersInRadius(rangeOrigin(owner, trace), radius)
	local count = 0

	for _, ply in ipairs(targets) do
		if (ply == owner) then
			continue
		end

		local char = ply:GetCharacter()

		if (char and char.SetHavenSanityEffects) then
			char:SetHavenSanityEffects(raw)
			count = count + 1
		end
	end

	if (raw == "") then
		owner:Notify(string.format("Applied empty sanity set to %d player(s).", count))
	else
		owner:Notify(string.format("Applied selected sanity effects to %d player(s).", count))
	end

	return true
end

function TOOL:RightClick(trace)
	if (CLIENT) then
		return true
	end

	local owner = self:GetOwner()

	if (!isAdmin(owner)) then
		return false
	end

	local radius = getRadius(self)
	local targets = playersInRadius(rangeOrigin(owner, trace), radius)
	local count = 0

	for _, ply in ipairs(targets) do
		if (ply == owner) then
			continue
		end

		local char = ply:GetCharacter()

		if (char and char.SetHavenSanityEffects) then
			char:SetHavenSanityEffects("")
			count = count + 1
		end
	end

	owner:Notify(string.format("Cleared sanity effects on %d player(s).", count))

	return true
end

function TOOL:DrawHUD()
end

if (CLIENT) then
	language.Add("tool.haven_mass_insanity.name", "The Mass Insanity Gun")
	language.Add("tool.haven_mass_insanity.desc", "A toolgun for applying sanity effects to a large group of people at the same time, as well as clearing them.")
	language.Add("tool.haven_mass_insanity.left", "Left click to apply the selected sanity effects to everyone within range.")
	language.Add("tool.haven_mass_insanity.right", "Right click to clear the sanity effects of everyone within range.")

	local function toolIsActive()
		local ply = LocalPlayer()

		if (!IsValid(ply) or !ply:IsAdmin()) then
			return false
		end

		local wep = ply:GetActiveWeapon()

		if (!IsValid(wep) or wep:GetClass() != "gmod_tool") then
			return false
		end

		return wep:GetMode() == "haven_mass_insanity"
	end

	local function activeRadius()
		local cv = GetConVar("haven_mass_insanity_radius")

		return math.Clamp(cv and cv:GetFloat() or 512, RADIUS_MIN, RADIUS_MAX)
	end

	local function effectsConVar()
		return GetConVar("haven_mass_insanity_effects")
	end

	local function readEffectSet()
		local cv = effectsConVar()
		local raw = cv and cv:GetString() or ""

		if (ix.sanity and ix.sanity.ParseEnabled) then
			return ix.sanity.ParseEnabled(raw)
		end

		return {}
	end

	local function writeEffectSet(set)
		local cv = effectsConVar()

		if (!cv) then
			return
		end

		local raw = ""

		if (ix.sanity and ix.sanity.SerializeEnabled) then
			raw = ix.sanity.SerializeEnabled(set)
		end

		cv:SetString(raw)
	end

	hook.Add("PostDrawTranslucentRenderables", "ixHavenMassInsanityRange", function()
		if (!toolIsActive()) then
			return
		end

		local ply = LocalPlayer()
		local radius = activeRadius()
		local pos = rangeOrigin(ply)
		local fill = Color(80, 0, 100, 28)
		local wire = Color(40, 0, 50, 70)

		render.SetColorMaterial()
		render.DrawSphere(pos, -radius, 32, 32, fill)
		render.DrawWireframeSphere(pos, radius, 32, 32, wire, true)
	end)

	hook.Add("PreDrawHalos", "ixHavenMassInsanityHalo", function()
		if (!toolIsActive()) then
			return
		end

		local ply = LocalPlayer()
		local radius = activeRadius()
		local r2 = radius * radius
		local origin = rangeOrigin(ply)
		local targets = {}

		for _, target in ipairs(player.GetAll()) do
			if (IsValid(target) and target != ply and target:GetCharacter() and target:GetPos():DistToSqr(origin) <= r2) then
				targets[#targets + 1] = target
			end
		end

		if (#targets > 0) then
			halo.Add(targets, Color(180, 40, 220), 2, 2, 2, true, true)
		end
	end)

	function TOOL.BuildCPanel(panel)
		panel:Help("A toolgun for applying sanity effects to a large group of people at the same time, as well as clearing them.")
		panel:Help("Left click applies the toggled effects below. Right click clears everyone in range.")
		panel:NumSlider("Radius", "haven_mass_insanity_radius", RADIUS_MIN, RADIUS_MAX, 0)

		panel:Help("Sanity effects to apply:")

		local defs = (ix.sanity and ix.sanity.GetSortedList and ix.sanity.GetSortedList()) or {}

		if (#defs == 0) then
			panel:Help("No sanity effects are registered.")
			return
		end

		local enabled = readEffectSet()
		local lastCat = nil

		local clearBtn = panel:Button("Clear selection")
		clearBtn.DoClick = function()
			enabled = {}
			writeEffectSet(enabled)

			for _, child in ipairs(panel:GetChildren()) do
				if (IsValid(child) and child._havenMassInsanityCheck) then
					child:SetChecked(false)
				end
			end
		end

		for _, def in ipairs(defs) do
			local cat = def.category != "" and def.category or "General"

			if (cat != lastCat) then
				panel:Help(cat)
				lastCat = cat
			end

			local check = vgui.Create("DCheckBoxLabel", panel)
			check:SetText(def.name or def.id)
			check:SetValue(enabled[def.id] == true)
			check:SizeToContents()
			check._havenMassInsanityCheck = true
			check._havenEffectId = def.id
			check.OnChange = function(_, val)
				local set = readEffectSet()

				if (val) then
					set[def.id] = true
				else
					set[def.id] = nil
				end

				writeEffectSet(set)
			end

			panel:AddItem(check)
		end
	end
end
