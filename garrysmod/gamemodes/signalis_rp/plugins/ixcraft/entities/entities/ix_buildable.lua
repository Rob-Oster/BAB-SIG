AddCSLuaFile()

ENT.Type = "anim"
ENT.PrintName = "Player Buildable"
ENT.Category = "Helix"
ENT.Spawnable = false
ENT.AdminOnly = true
ENT.bNoPersist = true

function ENT:SetupDataTables()
	self:NetworkVar("String", 0, "RecipeID")
	self:NetworkVar("String", 1, "DisplayName")
	self:NetworkVar("String", 2, "BuilderSteamID")
	self:NetworkVar("Float", 0, "BuildTime")
	self:NetworkVar("Bool", 0, "Deconstructing")
end

-- Ephemeral reveal progress / effort points (NW2 so hot-reload / pre-existing ents still work).
function ENT:SetDeconstructProgress(progress)
	self:SetNW2Float("ixDeconProgress", math.Clamp(tonumber(progress) or 0, 0, 1))
end

function ENT:GetDeconstructProgress()
	return self:GetNW2Float("ixDeconProgress", 0)
end

function ENT:SetDeconstructPoints(points)
	self:SetNW2Float("ixDeconPoints", math.max(0, tonumber(points) or 0))
end

function ENT:GetDeconstructPoints()
	return self:GetNW2Float("ixDeconPoints", 0)
end

function ENT:SetDeconstructRequired(points)
	self:SetNW2Float("ixDeconRequired", math.max(0, tonumber(points) or 0))
end

function ENT:GetDeconstructRequired()
	return self:GetNW2Float("ixDeconRequired", 0)
end

if (SERVER) then
	function ENT:Initialize()
		local mdl = self:GetModel()

		if (!isstring(mdl) or mdl == "" or mdl == "models/error.mdl") then
			self:SetModel("models/props_junk/wood_crate001a.mdl")
		end

		if (self:GetDisplayName() == "") then
			self:SetDisplayName("Buildable")
		end

		self:SetDeconstructing(false)
		self:SetDeconstructProgress(0)
		self:SetDeconstructPoints(0)
		self:SetDeconstructRequired(0)
		self:SetSolid(SOLID_VPHYSICS)
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetMoveType(MOVETYPE_VPHYSICS)
		self:SetUseType(SIMPLE_USE)
		self:SetRenderMode(RENDERMODE_TRANSCOLOR)
		self.ixDeconstructReturns = self.ixDeconstructReturns or {}
		self.ixDeconstructRequirements = self.ixDeconstructRequirements or {}

		local phys = self:GetPhysicsObject()

		if (IsValid(phys)) then
			phys:Wake()
		end
	end

	--- Called after spawn from build completion (or manually).
	function ENT:SetupFromBuildRecipe(recipe, client, freeze)
		if (!istable(recipe)) then
			return
		end

		local model = ix.buildmode and ix.buildmode.GetBuildModel(recipe) or recipe.model
		local skin = ix.buildmode and ix.buildmode.GetBuildSkin(recipe) or 0

		if (isstring(model) and model != "") then
			self:SetModel(model)
			self:PhysicsInit(SOLID_VPHYSICS)
		end

		self:SetSkin(tonumber(skin) or 0)
		self:SetRecipeID(tostring(recipe.uniqueID or ""))
		self:SetDisplayName(tostring(recipe.name or "Buildable"))
		self:SetBuildTime(tonumber(recipe.craftingTime) or 0)
		self:SetBuilderSteamID(IsValid(client) and client:SteamID64() or "")
		self:SetDeconstructing(false)
		self:SetDeconstructProgress(0)
		self:SetDeconstructPoints(0)
		self:SetDeconstructRequired(ix.buildable.GetRequiredDeconstructPoints(recipe))

		self.ixDeconstructReturns = ix.buildable.GetDeconstructReturns(recipe)
		self.ixDeconstructRequirements = ix.buildable.GetDeconstructRequirements(recipe)

		local snapPoints = ix.buildmode and ix.buildmode.GetRecipeSnapPoints(recipe)

		if (istable(snapPoints)) then
			self.ixBuildSnapPoints = snapPoints
		end

		local phys = self:GetPhysicsObject()

		if (IsValid(phys)) then
			phys:EnableMotion(freeze != true)

			if (freeze) then
				phys:Sleep()
			else
				phys:Wake()
			end
		end

		if (ix.buildable.QueueSave) then
			ix.buildable.QueueSave()
		end
	end

	function ENT:OnOptionSelected(client, option, data)
		if (ix.ore and ix.ore.IsOreEntity and ix.ore.IsOreEntity(self)) then
			if (option == "Survey" or option == "Mine") then
				if (ix.ore.BeginMining) then
					ix.ore.BeginMining(client, self)
				end
			elseif (option == "Cancel Survey") then
				if (ix.buildable.CancelDeconstructMode) then
					ix.buildable.CancelDeconstructMode(client, self)
				end
			end

			return
		end

		if (option == "Deconstruct") then
			ix.buildable.BeginDeconstruct(client, self)
		elseif (option == "Deconstruct (Hands LMB / RMB)" or option == "Deconstruct (Hands LMB)") then
			if (IsValid(client)) then
				client:Notify("Hands LMB dismantles, RMB rebuilds progress. Higher Construction skill works faster. Others with tools can help.")
			end
		elseif (option == "Cancel Deconstruction") then
			if (ix.buildable.CancelDeconstructMode) then
				ix.buildable.CancelDeconstructMode(client, self)
			end
		end
	end

	function ENT:OnRemove()
		if (ix.buildable and ix.buildable.ClearDeconstructProgress) then
			ix.buildable.ClearDeconstructProgress(self)
		end

		if (!self.ixLoadingFromSave and !self.ixBuildableNoPersist and ix.buildable and ix.buildable.QueueSave) then
			ix.buildable.QueueSave()
		end
	end

	function ENT:PersistNow()
		if (ix.buildable and ix.buildable.QueueSave) then
			ix.buildable.QueueSave()
		end
	end
else
	ENT.PopulateEntityInfo = true

	local DECON_OVERLAY_COLOR = Color(220, 45, 45, 255)
	local DECON_OVERLAY_MATERIAL = "models/debug/debugwhite"

	local function getWorldZBounds(ent)
		local mins, maxs = ent:OBBMins(), ent:OBBMaxs()
		local corners = {
			Vector(mins.x, mins.y, mins.z),
			Vector(mins.x, mins.y, maxs.z),
			Vector(mins.x, maxs.y, mins.z),
			Vector(mins.x, maxs.y, maxs.z),
			Vector(maxs.x, mins.y, mins.z),
			Vector(maxs.x, mins.y, maxs.z),
			Vector(maxs.x, maxs.y, mins.z),
			Vector(maxs.x, maxs.y, maxs.z),
		}
		local minZ, maxZ = math.huge, -math.huge

		for _, corner in ipairs(corners) do
			local world = ent:LocalToWorld(corner)
			minZ = math.min(minZ, world.z)
			maxZ = math.max(maxZ, world.z)
		end

		if (minZ >= maxZ) then
			local pos = ent:GetPos()
			return pos.z - 8, pos.z + 8
		end

		return minZ, maxZ
	end

	function ENT:OnPopulateEntityInfo(tooltip)
		local isOre = ix.ore and ix.ore.IsOreEntity and ix.ore.IsOreEntity(self)
		local deconstructing = self.GetDeconstructing and self:GetDeconstructing()

		if (isOre) then
			local character = LocalPlayer():GetCharacter()
			local canDetect = ix.ore.CanDetectOre and ix.ore.CanDetectOre(character)

			-- Mining 10+: tooltip on look. Below that: only after E > Survey.
			if (!deconstructing and !canDetect) then
				return
			end
		elseif (!deconstructing) then
			return
		end

		if (ix.buildmode and ix.buildmode.PopulateBuildableDeconstructTooltip) then
			ix.buildmode.PopulateBuildableDeconstructTooltip(tooltip, self)
		end
	end

	function ENT:EnsureDeconstructOverlay()
		if (IsValid(self.ixDeconOverlay)) then
			if (self.ixDeconOverlay:GetModel() != self:GetModel()) then
				self.ixDeconOverlay:SetModel(self:GetModel())
			end

			self.ixDeconOverlay:SetSkin(self:GetSkin())

			for i = 0, (self:GetNumBodyGroups() - 1) do
				self.ixDeconOverlay:SetBodygroup(i, self:GetBodygroup(i))
			end

			self.ixDeconOverlay:SetMaterial(DECON_OVERLAY_MATERIAL)
			self.ixDeconOverlay:SetColor(DECON_OVERLAY_COLOR)

			return self.ixDeconOverlay
		end

		local overlay = ClientsideModel(self:GetModel(), RENDERGROUP_OPAQUE)

		if (!IsValid(overlay)) then
			return nil
		end

		overlay:SetSkin(self:GetSkin())
		overlay:SetNoDraw(true)
		overlay:DrawShadow(false)
		overlay:SetMaterial(DECON_OVERLAY_MATERIAL)
		overlay:SetColor(DECON_OVERLAY_COLOR)
		overlay:SetRenderMode(RENDERMODE_NORMAL)
		overlay:SetModelScale(ix.buildmode and ix.buildmode.BLUEPRINT_OVERLAY_SCALE or 1.01, 0)

		for i = 0, (self:GetNumBodyGroups() - 1) do
			overlay:SetBodygroup(i, self:GetBodygroup(i))
		end

		self.ixDeconOverlay = overlay

		return overlay
	end

	function ENT:Draw()
		local getProgress = self.GetDeconstructProgress
		local progress = 0

		if (isfunction(getProgress)) then
			progress = math.Clamp(tonumber(getProgress(self)) or 0, 0, 1)
		else
			progress = math.Clamp(tonumber(self:GetNW2Float("ixDeconProgress", 0)) or 0, 0, 1)
		end

		if (progress <= 0) then
			self:DrawModel()
			return
		end

		local minZ, maxZ = getWorldZBounds(self)
		-- Reverse of finish construction: clip descends so solid shrinks from the top
		-- while opaque red debugwhite grows downward (still solid / being torn down).
		local clipZ = Lerp(progress, maxZ, minZ)
		local pos, ang = self:GetPos(), self:GetAngles()
		local overlay = self:EnsureDeconstructOverlay()
		local bEnabled = render.EnableClipping(true)

		-- Remaining solid: normal down → clip above → keep below clipZ.
		render.PushCustomClipPlane(Vector(0, 0, -1), -clipZ)
			self:DrawModel()
		render.PopCustomClipPlane()

		-- Dismantled portion: opaque red debugwhite above clipZ.
		if (IsValid(overlay)) then
			overlay:SetPos(pos)
			overlay:SetAngles(ang)
			overlay:SetMaterial(DECON_OVERLAY_MATERIAL)
			overlay:SetColor(DECON_OVERLAY_COLOR)
			overlay:SetupBones()

			render.SetColorModulation(220 / 255, 45 / 255, 45 / 255)
			render.SetBlend(1)
			render.PushCustomClipPlane(Vector(0, 0, 1), clipZ)
				overlay:DrawModel()
			render.PopCustomClipPlane()
			render.SetColorModulation(1, 1, 1)
			render.SetBlend(1)
		end

		render.EnableClipping(bEnabled)
	end

	function ENT:OnRemove()
		if (IsValid(self.ixDeconOverlay)) then
			self.ixDeconOverlay:Remove()
			self.ixDeconOverlay = nil
		end

		if (IsValid(self.ixWireOverlay)) then
			self.ixWireOverlay:Remove()
			self.ixWireOverlay = nil
		end
	end

	function ENT:GetEntityMenu(client)
		local options = {}

		if (ix.ore and ix.ore.IsOreEntity and ix.ore.IsOreEntity(self)) then
			if (self:GetDeconstructing()) then
				local points = tonumber(self:GetDeconstructPoints()) or 0

				if (points <= 0) then
					options["Cancel Survey"] = true
				end
			else
				options["Survey"] = true
			end

			return options
		end

		if (self:GetDeconstructing()) then
			local points = tonumber(self:GetDeconstructPoints()) or 0

			if (points <= 0) then
				options["Cancel Deconstruction"] = true
			end

			options["Deconstruct (Hands LMB / RMB)"] = true

			return options
		end

		local recipe = ix.buildable and ix.buildable.GetRecipe(self:GetRecipeID())
		local tools = ix.buildable and ix.buildable.GetDeconstructTools(recipe) or {"clawhammer"}

		if (ix.buildable and ix.buildable.PlayerHasTools(client, tools)) then
			options["Deconstruct"] = true
		end

		return options
	end
end
