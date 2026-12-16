AddCSLuaFile()

ENT.Type = "anim"
ENT.Base = "base_gmodentity"
ENT.PrintName = "TeleDoor"
ENT.Category = "Helix"
ENT.Spawnable = false
ENT.AdminOnly = true
ENT.RenderGroup = RENDERGROUP_BOTH

function ENT:SetupDataTables()
	self:NetworkVar("String", 0, "TDName")
	self:NetworkVar("String", 1, "TDDesc")
	self:NetworkVar("String", 2, "TDNetwork")
	self:NetworkVar("String", 3, "TDNoun")
	-- Was String 5; compacted after moving access message off DT (SetNWString) to avoid slot aliasing.
	self:NetworkVar("String", 4, "TDMaterial")
	-- Access message: server ent.TeleAccessMsg + SetNWString("ix_td_accessmsg") — not a DT string.
	-- Entrance/exit: ent.TeleEntranceSound / ent.TeleExitSound (server lua only).
	self:NetworkVar("Bool", 0, "TDAccessible")
	self:NetworkVar("Bool", 1, "TDHasPassword")
	-- Hidden is SetNWBool (ix_td_hidden), not a 3rd DT bool — some bases fail to expose extra bool accessors and break Apply/Save.
	self:NetworkVar("Float", 0, "TDAlpha")
	self:NetworkVar("Float", 1, "TDVolEntrance")
	self:NetworkVar("Float", 2, "TDVolExit")
	self:NetworkVar("Float", 3, "TDFadeOut")
	self:NetworkVar("Float", 4, "TDFadeHold")
	self:NetworkVar("Float", 5, "TDFadeIn")
	self:NetworkVar("Vector", 0, "TDColorVec")
end

local NW_ACCESS = "ix_td_accessmsg"
local NW_HIDDEN = "ix_td_hidden"

function ENT:GetTDHidden()
	return self:GetNWBool(NW_HIDDEN, false)
end

function ENT:SetTDHidden(b)
	if SERVER then
		self:SetNWBool(NW_HIDDEN, b and true or false)
	end
end

--- Source of truth on server is TeleAccessMsg; clients read replicated SetNWString (DT string slots were corrupting this field).
function ENT:TD_GetAccessMsg()
	if SERVER then
		return self.TeleAccessMsg or ""
	end
	return self:GetNWString(NW_ACCESS, "")
end

function ENT:TD_SetAccessMsg(str)
	str = str or ""
	if SERVER then
		self.TeleAccessMsg = str
		self:SetNWString(NW_ACCESS, str)
	end
end

if SERVER then
	function ENT:Initialize()
		-- SetModel may already be set before Spawn() (SpawnTeleDoor, LoadData, paste).
		local mdl = self:GetModel()
		if not mdl or mdl == "" or mdl == "models/error.mdl" then
			self:SetModel("models/props_interiors/door01.mdl")
		end
		self:SetSolid(SOLID_VPHYSICS)
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetUseType(SIMPLE_USE)

		self.ixTeleDoorID = self.ixTeleDoorID or ""
		self.TelePassword = self.TelePassword or ""
		self.TeleSessions = self.TeleSessions or {}
		self.TelePasswordAttempts = self.TelePasswordAttempts or {}
		self.TeleSubMaterials = self.TeleSubMaterials or {}
		self.TeleExitPos = self.TeleExitPos or nil
		self.TeleExitAng = self.TeleExitAng or nil
		self.TeleExitBackups = self.TeleExitBackups or {}
		self.TeleExitList = self.TeleExitBackups
		self.TeleFrozen = self.TeleFrozen ~= false
		self.TeleNoCollide = self.TeleNoCollide or false
		self.TeleWorldMaterial = self.TeleWorldMaterial or ""
		self.TeleEntranceSound = self.TeleEntranceSound or TELEDOOR.DEFAULT_ENTRANCE_SOUND or "doors/default_move.wav"
		self.TeleExitSound = self.TeleExitSound or TELEDOOR.DEFAULT_EXIT_SOUND or "doors/door1_stop.wav"

		self:SetTDName("TeleDoor")
		self:SetTDDesc("")
		self:SetTDNetwork("default")
		self:SetTDNoun("door")
		self:TD_SetAccessMsg("This door is inaccessible.")
		self:SetTDAccessible(true)
		self:SetTDHidden(false)
		self:SetTDMaterial("")
		self:SetTDAlpha(255)
		self:SetTDVolEntrance(75)
		self:SetTDVolExit(75)
		self:SetTDFadeOut(0.35)
		self:SetTDFadeHold(TELEDOOR.DEFAULT_FADE_HOLD or 1)
		self:SetTDFadeIn(0.45)
		self:SetTDColorVec(Vector(1, 1, 1))
		self:TD_UpdatePasswordNW()

		local p = self:GetPhysicsObject()
		if IsValid(p) then
			p:EnableMotion(not self.TeleFrozen)
			if self.TeleFrozen then p:Sleep() end
		end

		self:SetCollisionGroup(self.TeleNoCollide and COLLISION_GROUP_WORLD or COLLISION_GROUP_NONE)
		self:TD_ApplyVisuals()
	end

	function ENT:TD_UpdatePasswordNW()
		self:SetTDHasPassword(self.TelePassword and self.TelePassword ~= "")
	end

	function ENT:TD_ApplyVisuals()
		local v = self:GetTDColorVec()
		self:SetColor(Color(v.x * 255, v.y * 255, v.z * 255, math.Clamp(self:GetTDAlpha(), 0, 255)))
		local m = self:GetTDMaterial()
		if m and m ~= "" then
			self:SetMaterial(m)
		else
			self:SetMaterial("")
		end
		for idx, path in pairs(self.TeleSubMaterials or {}) do
			if isnumber(idx) and path and path ~= "" then
				self:SetSubMaterial(idx, path)
			end
		end
	end

	function ENT:Use(activator)
		if not IsValid(activator) or not activator:IsPlayer() then return end
		local pl = ix.plugin.Get("havensteledoors")
		if pl and pl.OnTeleDoorUse then
			pl:OnTeleDoorUse(self, activator)
		end
	end
end

if CLIENT then
	ENT.PopulateEntityInfo = true

	--- Dark maroon row band (Helix clamps row bg alpha to 100 in SetBackgroundColor).
	local function teledoorTooltipRowColor()
		local c = (ix and ix.config and ix.config.Get) and ix.config.Get("color") or Color(142, 68, 68)
		return Color(
			math.Clamp(math.floor(c.r * 0.52), 22, 100),
			math.Clamp(math.floor(c.g * 0.32), 8, 55),
			math.Clamp(math.floor(c.b * 0.36), 10, 58),
			255
		)
	end

	--- Locked / inaccessibility row text (explicit picker values).
	local TELEDOOR_ALERT_TEXT = Color(255, 0, 72, 255)

	function ENT:OnPopulateEntityInfo(tooltip)
		local title = tooltip:AddRow("name")
		title:SetImportant()
		title:SetText(self:GetTDName() ~= "" and self:GetTDName() or "TeleDoor")
		title:SizeToContents()

		local afterId = "name"
		local rowBg = teledoorTooltipRowColor()

		if self:GetTDHasPassword() then
			local noun = self:GetTDNoun()
			if noun == "" then noun = "door" end
			local lockedRow = tooltip:AddRowAfter(afterId, "locked")
			lockedRow:SetText("This " .. noun .. " is locked.")
			lockedRow:SetTextColor(TELEDOOR_ALERT_TEXT)
			lockedRow:SetBackgroundColor(rowBg)
			lockedRow:SizeToContents()
			afterId = "locked"
		end

		if not self:GetTDAccessible() then
			local msg = self:TD_GetAccessMsg()
			if msg == "" then
				msg = "This door is inaccessible."
			end
			local inRow = tooltip:AddRowAfter(afterId, "inaccess")
			inRow:SetText(msg)
			inRow:SetTextColor(TELEDOOR_ALERT_TEXT)
			inRow:SetBackgroundColor(rowBg)
			inRow:SizeToContents()
			afterId = "inaccess"
		end

		local desc = tooltip:AddRowAfter(afterId, "description")
		desc:SetText(self:GetTDDesc() or "")
		desc:SizeToContents()
	end
end
