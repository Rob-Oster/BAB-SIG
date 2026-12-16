AddCSLuaFile()

ENT.Type = "anim"
ENT.PrintName = "Build Site"
ENT.Category = "Helix"
ENT.Spawnable = false
ENT.AdminOnly = true
ENT.bNoPersist = true

function ENT:SetupDataTables()
	self:NetworkVar("String", 0, "RecipeID")
	self:NetworkVar("String", 1, "BuilderSteamID")
	self:NetworkVar("Bool", 0, "WantFreeze")
	self:NetworkVar("Bool", 1, "Finishing")
	self:NetworkVar("String", 2, "DepositedJSON")
	self:NetworkVar("Float", 0, "BuildProgress")
	self:NetworkVar("Float", 1, "ConstructionPoints")
	self:NetworkVar("Float", 2, "ConstructionRequired")
end

function ENT:GetDepositedTable()
	local raw = self:GetDepositedJSON() or ""

	if (raw == "") then
		return {}
	end

	local ok, data = pcall(util.JSONToTable, raw)

	if (ok and istable(data)) then
		return data
	end

	return {}
end

function ENT:SetDepositedTable(tbl)
	self:SetDepositedJSON(util.TableToJSON(tbl or {}))
end

function ENT:HasAnyMaterials()
	for _, amt in pairs(self:GetDepositedTable()) do
		if ((tonumber(amt) or 0) > 0) then
			return true
		end
	end

	return false
end

function ENT:IsReadyToFinish()
	local recipe = ix.buildmode and ix.buildmode.GetRecipe(self:GetRecipeID())

	if (!recipe) then
		return false
	end

	local deposited = self:GetDepositedTable()
	local requirements = recipe.requirements or {}

	if (!next(requirements)) then
		return true
	end

	for uniqueID, need in pairs(requirements) do
		need = tonumber(need) or 0

		if ((tonumber(deposited[uniqueID]) or 0) < need) then
			return false
		end
	end

	return true
end

if (SERVER) then
	function ENT:Initialize()
		self:SetModel("models/props_junk/wood_crate001a.mdl")
		self:SetDepositedJSON("{}")
		self:SetFinishing(false)
		self:SetBuildProgress(0)
		self:SetConstructionPoints(0)
		self:SetConstructionRequired(25)
		self:SetWantFreeze(true)
		ix.buildmode.ConfigureBlueprintEntity(self)
	end

	function ENT:SetupFromRecipe(recipe)
		if (!recipe) then
			return
		end

		local model = ix.buildmode.GetBuildModel(recipe)
		local skin = ix.buildmode.GetBuildSkin(recipe)

		self:SetModel(model)
		self:SetSkin(skin)
		ix.buildmode.ConfigureBlueprintEntity(self)
		ix.buildmode.ApplyBlueprintAppearance(self)
		self:SetConstructionPoints(0)
		self:SetConstructionRequired(ix.buildmode.GetRequiredConstructionPoints(recipe))
		self:SetBuildProgress(0)

		local snaps = ix.buildmode.GetRecipeSnapPoints(recipe)

		if (istable(snaps)) then
			self.ixBuildSnapPoints = snaps
		end
	end

	-- Bullets should not stop on blueprint sites (damage/effects handled separately).
	function ENT:TraceAttack(dmgInfo, dir, trace)
	end

	function ENT:OnOptionSelected(client, option, data)
		if (option == "Cancel Construction") then
			ix.buildmode.CancelSite(client, self)
		elseif (option == "Add Materials") then
			ix.buildmode.AddMaterials(client, self)
		elseif (option == "Construct (Hands LMB / RMB)" or option == "Construct (Hands LMB)") then
			if (IsValid(client)) then
				client:Notify("Equip your hands: LMB builds progress, RMB removes it. Higher Construction skill works faster. Others can help.")
			end
		end
	end

	function ENT:OnRemove()
		if (ix.buildmode.OnSiteRemoved) then
			ix.buildmode.OnSiteRemoved(self)
		end
	end
else
	ENT.PopulateEntityInfo = true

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
		if (ix.buildmode and ix.buildmode.PopulateBuildSiteTooltip) then
			ix.buildmode.PopulateBuildSiteTooltip(tooltip, self)
		end
	end

	function ENT:EnsureSolidOverlay()
		if (IsValid(self.ixSolidOverlay)) then
			if (self.ixSolidOverlay:GetModel() != self:GetModel()) then
				self.ixSolidOverlay:SetModel(self:GetModel())
			end

			self.ixSolidOverlay:SetSkin(self:GetSkin())
			self.ixSolidOverlay:SetMaterial("")

			return self.ixSolidOverlay
		end

		local overlay = ClientsideModel(self:GetModel(), RENDERGROUP_OPAQUE)

		if (!IsValid(overlay)) then
			return nil
		end

		overlay:SetSkin(self:GetSkin())
		overlay:SetNoDraw(true)
		overlay:DrawShadow(false)
		overlay:SetMaterial("") -- use default model materials, not wireframe
		overlay:SetColor(color_white)
		overlay:SetRenderMode(RENDERMODE_NORMAL)
		overlay:SetModelScale(ix.buildmode.BLUEPRINT_OVERLAY_SCALE or 1.01, 0)

		self.ixSolidOverlay = overlay

		return overlay
	end

	function ENT:Draw()
		local progress = math.Clamp(tonumber(self:GetBuildProgress()) or 0, 0, 1)

		if (progress <= 0) then
			self:DrawModel()
			return
		end

		local minZ, maxZ = getWorldZBounds(self)
		-- Plane distance = normal:Dot(pointOnPlane).
		-- Wiki: everything *behind* the normal is clipped.
		local clipZ = Lerp(progress, minZ, maxZ)
		local pos, ang = self:GetPos(), self:GetAngles()
		local overlay = self:EnsureSolidOverlay()

		local bEnabled = render.EnableClipping(true)

		-- Wireframe remainder: normal up → clip below → keep upper unbuilt portion.
		render.PushCustomClipPlane(Vector(0, 0, 1), clipZ)
			self:DrawModel()
		render.PopCustomClipPlane()

		-- Finished material: normal down → clip above → solid grows from the bottom.
		if (IsValid(overlay)) then
			overlay:SetPos(pos)
			overlay:SetAngles(ang)
			overlay:SetColor(color_white)
			overlay:SetMaterial("")
			overlay:SetupBones()

			-- Parent blueprint uses a cyan SetColor; reset modulation so overlay is not tinted.
			render.SetColorModulation(1, 1, 1)
			render.SetBlend(1)
			render.PushCustomClipPlane(Vector(0, 0, -1), -clipZ)
				overlay:DrawModel()
			render.PopCustomClipPlane()
			render.SetColorModulation(1, 1, 1)
			render.SetBlend(1)
		end

		render.EnableClipping(bEnabled)
	end

	function ENT:OnRemove()
		if (IsValid(self.ixSolidOverlay)) then
			self.ixSolidOverlay:Remove()
			self.ixSolidOverlay = nil
		end
	end

	function ENT:GetEntityMenu(client)
		local options = {}

		if (!self:HasAnyMaterials()) then
			options["Cancel Construction"] = function()
				return true
			end
		end

		if (!self:IsReadyToFinish()) then
			options["Add Materials"] = function()
				return true
			end
		else
			options["Construct (Hands LMB / RMB)"] = function()
				return true
			end
		end

		return options
	end
end
