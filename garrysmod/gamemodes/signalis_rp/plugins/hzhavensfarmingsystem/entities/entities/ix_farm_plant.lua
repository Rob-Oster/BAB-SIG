AddCSLuaFile()

ENT.Type = "anim"
ENT.Base = "base_gmodentity"
ENT.PrintName = "Farm Plant"
ENT.Category = "Helix: Farming"
ENT.Spawnable = false
ENT.AdminOnly = true
ENT.PopulateEntityInfo = true

function ENT:SetupDataTables()
	self:NetworkVar("String", 0, "CropId")
	self:NetworkVar("String", 1, "Stage")
	self:NetworkVar("String", 2, "FarmZoneId")
	self:NetworkVar("String", 3, "FarmPlantId")
end

if SERVER then
	function ENT:Initialize()
		self:SetModel(self:GetModel() or "models/props/de_inferno/largebush01.mdl")
		self:SetSolid(SOLID_BBOX)
		self:SetMoveType(MOVETYPE_NONE)
		self:SetUseType(SIMPLE_USE)
		self:DrawShadow(true)
		self:SetCollisionGroup(COLLISION_GROUP_WEAPON)

		local mins, maxs = self:GetModelBounds()
		self:SetCollisionBounds(mins, maxs)
	end

	function ENT:Use(activator)
		-- Interaction is handled by the Helix entity menu (E) and region menu.
	end

	function ENT:OnOptionSelected(client, option, data)
		if not IsValid(client) then
			return
		end

		local zone = ix.farm.GetZone(self.ixFarmZoneId)
		local plant = zone and zone.plants and zone.plants[self.ixFarmPlantId]

		if not zone or not plant then
			client:Notify("Plant data not found.")

			return
		end

		if option == "Harvest" then
			local ok, err = ix.farm.HarvestPlant(client, zone, plant)

			if not ok and err then
				client:Notify(err)
			end
		elseif option == "Water Plant" then
			ix.farm.HandlePlantInteract(client, "water", zone.id, plant.gx, plant.gy, plant.id, data)
		elseif option == "Remove Rotten Plant" then
			ix.farm.HandlePlantInteract(client, "remove_rotten", zone.id, plant.gx, plant.gy, plant.id)
		elseif option == "View Growth Status" then
			ix.farm.HandlePlantInteract(client, "status", zone.id, plant.gx, plant.gy, plant.id)
		elseif client:IsAdmin() then
			if option == "Fill Needs" then
				ix.farm.AdminFillPlantNeeds(client, zone, plant)
			elseif option == "Next Growth Stage" then
				ix.farm.AdminSkipPlantStage(client, zone, plant)
			elseif option == "Debug Info" then
				ix.farm.SendPlantDebugInfo(client, zone, plant)
			end
		end
	end
else
	local function buildPlayerInteractOptions(stage)
		local options = {}

		if stage == ix.farm.STAGE.ROTTEN then
			options["Remove Rotten Plant"] = function()
				return true
			end
		end

		if ix.farm.IsHarvestable(stage) then
			options["Harvest"] = function()
				return true
			end
		end

		options["Water Plant"] = function()
			return true
		end

		options["View Growth Status"] = function()
			return true
		end

		return options
	end

	function ENT:GetEntityMenu(client)
		if not IsValid(client) then
			return {}
		end

		return buildPlayerInteractOptions(self:GetStage())
	end

	function ENT:GetAdminEntityMenu(client)
		if not IsValid(client) or not client:IsAdmin() then
			return {}
		end

		return {
			["Fill Needs"] = function()
				return true
			end,
			["Next Growth Stage"] = function()
				return true
			end,
			["Debug Info"] = function()
				return true
			end,
		}
	end

	function ENT:OnPopulateEntityInfo(tooltip)
		local cropName = self:GetCropId()

		if cropName ~= "" and ix.farm.GetCrop then
			local crop = ix.farm.GetCrop(cropName)

			if crop then
				cropName = crop.name or cropName
			end
		end

		local title = tooltip:AddRow("name")
		title:SetImportant()
		title:SetText(cropName ~= "" and cropName or "Farm Plant")
		title:SizeToContents()

		local stage = tooltip:AddRow("stage")
		stage:SetText(ix.farm.StageDisplayName and ix.farm.StageDisplayName(self:GetStage()) or self:GetStage())
		stage:SizeToContents()
	end
end
