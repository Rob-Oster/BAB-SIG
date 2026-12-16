
local PLUGIN = PLUGIN

ENT.Type = "anim"
ENT.PrintName = "Station"
ENT.Category = "Helix: Crafting"
ENT.Spawnable = false

function ENT:SetupDataTables()
	self:NetworkVar("String", 0, "StationID")

	if (SERVER) then
		self:NetworkVarNotify("StationID", self.OnVarChanged)
	end
end

if (SERVER) then
	local function getStationIDFromClass(class)
		if (!isstring(class) or class:sub(1, 11) != "ix_station_") then
			return nil
		end

		local stationID = class:sub(12)

		return (stationID != "") and stationID or nil
	end

	function ENT:Initialize()
		local stationID = self.uniqueID or getStationIDFromClass(self:GetClass())

		if (!stationID) then
			self:Remove()

			return
		end

		self:SetStationID(stationID)
		self:SetMoveType(MOVETYPE_NONE)
		self:SetSolid(SOLID_VPHYSICS)
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetUseType(SIMPLE_USE)

		local physObj = self:GetPhysicsObject()

		if (IsValid(physObj)) then
			physObj:EnableMotion(false)
			physObj:Sleep()
		end
	end

	function ENT:Use(activator)
		if (!IsValid(activator) or !activator:IsPlayer()) then
			return
		end

		if (!(PLUGIN.OpenWaterFillMenu and PLUGIN.IsWaterSourceStation)) then
			return
		end

		local meta = self:GetStationTable()

		if (!(meta and PLUGIN:IsWaterSourceStation(meta))) then
			return
		end

		if ((activator.ixNextWaterFill or 0) > CurTime()) then
			return
		end

		activator.ixNextWaterFill = CurTime() + 0.75
		PLUGIN:OpenWaterFillMenu(activator, self)
	end

	function ENT:OnVarChanged(name, oldID, newID)
		local stationTable = PLUGIN.craft.stations[newID]

		if (stationTable) then
			self:SetModel(stationTable:GetModel())
		end
	end

	function ENT:UpdateTransmitState()
		return TRANSMIT_PVS
	end
else
	ENT.PopulateEntityInfo = true

	function ENT:OnPopulateEntityInfo(tooltip)
		local stationTable = self:GetStationTable()

		if (stationTable) then
			PLUGIN:PopulateStationTooltip(tooltip, stationTable)
		end
	end

	function ENT:Draw()
		self:DrawModel()
	end
end

function ENT:GetStationTable()
	return PLUGIN.craft.stations[self:GetStationID()]
end
