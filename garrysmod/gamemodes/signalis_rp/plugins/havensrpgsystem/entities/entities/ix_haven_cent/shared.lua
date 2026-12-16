ENT.Type = "anim"
ENT.Base = "base_gmodentity"
ENT.PrintName = "Haven CENT"
ENT.Author = "Haven"
ENT.Category = "Haven RPG"
ENT.Spawnable = true
ENT.AdminOnly = true
-- Needed so idle sequences advance and hand attachments (weapon prop) track the bones.
ENT.AutomaticFrameAdvance = true
-- Helix Persistence only stores visuals; we save full CENT state ourselves.
ENT.bNoPersist = true

function ENT:SetupDataTables()
	-- GMod only allows 4 NetworkVar strings (slots 0-3). Extra string fields MUST
	-- use NW2String or they alias into these and overwrite each other on save/apply.
	self:NetworkVar("String", 0, "CentName")
	self:NetworkVar("String", 1, "CentDesc")
	self:NetworkVar("String", 2, "Allegiance")
	self:NetworkVar("String", 3, "PersistID")
	self:NetworkVar("Int", 0, "CombatId")
	self:NetworkVar("Int", 1, "SheetLevel")
	self:NetworkVar("Int", 2, "SheetAC")
	self:NetworkVar("Int", 3, "SheetMaxHP")
	self:NetworkVar("Bool", 0, "AllowInspect")
	self:NetworkVar("Bool", 1, "KnownPublicly")
end

local function nw2Str(ent, key, fallback)
	local value = ent:GetNW2String(key, fallback or "")

	if (!isstring(value) or value == "") then
		return fallback or ""
	end

	return value
end

function ENT:SetUnrecognizedName(value)
	self:SetNW2String("ixCentUnrecognizedName", tostring(value or ""))
end

function ENT:GetUnrecognizedName()
	return nw2Str(self, "ixCentUnrecognizedName", "Unknown Figure")
end

function ENT:SetPersistentAction(value)
	self:SetNW2String("ixCentPersistentAction", tostring(value or ""))
end

function ENT:GetPersistentAction()
	return nw2Str(self, "ixCentPersistentAction", "")
end

function ENT:SetEmergentAction(value)
	self:SetNW2String("ixCentEmergentAction", tostring(value or ""))
end

function ENT:GetEmergentAction()
	return nw2Str(self, "ixCentEmergentAction", "")
end

function ENT:SetCustomInfo(value)
	self:SetNW2String("ixCentCustomInfo", tostring(value or ""))
end

function ENT:GetCustomInfo()
	return nw2Str(self, "ixCentCustomInfo", "")
end

--- Persistent CENT squad id (survives preset serialize). Empty = no party.
function ENT:SetPartyId(value)
	local rpg = ix.haven and ix.haven.rpg
	local id = ""

	if (rpg and rpg.party and rpg.party.NormalizeId) then
		id = rpg.party.NormalizeId(value)
	else
		id = string.lower(string.Trim(tostring(value or "")))
	end

	self:SetNW2String("ixCentPartyId", id)
	self.ExtraData = istable(self.ExtraData) and self.ExtraData or {}
	self.ExtraData.partyId = id
end

function ENT:GetPartyId()
	return nw2Str(self, "ixCentPartyId", "")
end

--- True name if the viewer knows this CENT (or it is public / they are admin).
function ENT:IsRecognizedBy(client)
	if (self:GetKnownPublicly()) then
		return true
	end

	if (!IsValid(client)) then
		return false
	end

	if (client:IsAdmin()) then
		return true
	end

	local character = client:GetCharacter()
	local persistId = self:GetPersistID()

	if (!character or !isstring(persistId) or persistId == "") then
		return false
	end

	local rpg = ix.haven and ix.haven.rpg

	if (rpg and rpg.CentIsRecognized) then
		return rpg.CentIsRecognized(character, persistId)
	end

	local recog = character:GetData("haven_cent_recog", {})

	return istable(recog) and recog[persistId] == true
end

function ENT:GetDisplayNameFor(client)
	if (self:IsRecognizedBy(client)) then
		local name = self:GetCentName()

		return (isstring(name) and name != "" and name) or "CENT"
	end

	local cover = self:GetUnrecognizedName()

	if (isstring(cover) and cover != "") then
		return cover
	end

	return "Unknown Figure"
end

function ENT:IsDead()
	local rpg = ix.haven and ix.haven.rpg

	if (rpg and rpg.IsCentDead) then
		return rpg.IsCentDead(self)
	end

	return self:GetNW2Bool("ixCentDead", false) or self:Health() <= 0
end

--- "Allow inspect" only — admins use Edit CENT for sheet access, not this E-menu entry.
function ENT:CanInspect(client)
	if (!IsValid(client)) then
		return false
	end

	return self:GetAllowInspect() == true
end

--- Helix calls this client-side from GM:ShowEntityMenu, so it has to live in shared.lua.
--- Values must be functions; an empty one lets ix.menu network the label to the server,
--- where ENT:OnOptionSelected handles it.
function ENT:GetEntityMenu(client)
	-- Possessing this CENT: you ARE it — no look-at menu / Start Combat on yourself.
	local rpg = ix.haven and ix.haven.rpg

	if (rpg and rpg.GetPossessedCent and rpg.GetPossessedCent(client) == self) then
		return {}
	end

	local options = {}

	if (self:CanInspect(client)) then
		options["Inspect Sheet"] = function() end
	end

	-- Dead CENTs stay lookable (tooltip) but cannot be pulled into a fight.
	if (!self:IsDead()) then
		-- CombatId must be cleared when fights end; treat dead/missing encounters as not in combat.
		local combatId = self:GetCombatId() or 0
		local inLiveCombat = combatId > 0

		if (CLIENT and inLiveCombat) then
			local payload = ix.haven and ix.haven.rpg and ix.haven.rpg._combatState
			local liveId = payload and tonumber(payload.id) or 0

			-- If we have no matching live sync, prefer Start (server still validates).
			if (!istable(payload) or payload.status == "ended" or liveId != combatId) then
				-- Still show Pull if the local player is actively in that combat id.
				inLiveCombat = IsValid(client) and client:GetNWInt("ixSf2eCombatId", 0) == combatId
					and client:GetNWBool("ixSf2eInCombat", false)
			end
		end

		if (inLiveCombat) then
			options["Pull Into Combat"] = function() end
		else
			options["Start Combat"] = function() end
		end
	end

	-- Inspect/public/speak/remove live in the CENT editor or toolgun — keep E lean.
	if (IsValid(client) and client:IsAdmin() and !self:IsDead()) then
		options["Edit CENT"] = function() end
		options["Heal CENT"] = function() end
	end

	return options
end
