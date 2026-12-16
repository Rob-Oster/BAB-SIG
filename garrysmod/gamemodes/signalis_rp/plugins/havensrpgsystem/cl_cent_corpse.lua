-- Client bindings for dead CENT ragdolls (tooltip + E-menu). Living ix_haven_cent is removed on KillCent.

ix.haven = ix.haven or {}
ix.haven.rpg = ix.haven.rpg or {}

local rpg = ix.haven.rpg

local PERSISTENT_ACTION_COLOR = Color(255, 140, 0)
local EMERGENT_ACTION_COLOR = Color(255, 0, 0)

local function styleActionRow(row, tooltip, color, maxWidth)
	if (!IsValid(row)) then
		return
	end

	row:SetFont("ixSmallFont")
	row:SetTextColor(color)

	if (!(tooltip.IsMinimal and tooltip:IsMinimal())) then
		row:SetBackgroundColor(Color(0, 0, 0, 0))
	end

	if (maxWidth) then
		row:SetMaxWidth(maxWidth)
	end
end

local function ensureCentCorpseBindings(ent)
	if (!rpg.IsCentCorpse or !rpg.IsCentCorpse(ent)) then
		return false
	end

	ent.PopulateEntityInfo = true

	if (!ent.OnPopulateEntityInfo) then
		ent.OnPopulateEntityInfo = function(self, tooltip)
			local client = LocalPlayer()
			local maxWidth = math.floor(ScrW() * 0.5)
			local style = ix.haven and ix.haven.rpgUI and ix.haven.rpgUI.StyleHelixTooltip

			if (isfunction(style)) then
				style(tooltip)
			elseif (tooltip.SetBackgroundColor) then
				tooltip:SetBackgroundColor(Color(18, 22, 30, 252))
			end

			local name = tooltip:AddRow("name")
			name:SetImportant()
			name:SetText(rpg.GetCentCorpseDisplayName(self, client))
			name:SetBackgroundColor(ix.config.Get("color"))
			name:SetMaxWidth(maxWidth)
			name:SizeToContents()

			local anchor = "name"
			local emergent = self:GetNW2String("ixCentEmergentAction", "")
			local persistent = self:GetNW2String("ixCentPersistentAction", "")

			if (emergent != "") then
				local row = tooltip:AddRowAfter(anchor, "havenEmergentAction")
				row:SetText(emergent)
				styleActionRow(row, tooltip, EMERGENT_ACTION_COLOR, maxWidth)
				row:SizeToContents()
				anchor = "havenEmergentAction"
			end

			if (persistent != "") then
				local row = tooltip:AddRowAfter(anchor, "havenPersistentAction")
				row:SetText(persistent)
				styleActionRow(row, tooltip, PERSISTENT_ACTION_COLOR, maxWidth)
				row:SizeToContents()
				anchor = "havenPersistentAction"
			end

			local custom = self:GetNW2String("ixCentCustomInfo", "")

			if (custom != "") then
				local row = tooltip:AddRowAfter(anchor, "centCustomInfo")
				row:SetFont("ixSmallFont")
				row:SetText(custom)
				row:SetMaxWidth(maxWidth)
				row:SizeToContents()
				anchor = "centCustomInfo"
			end

			local descriptionText = self:GetNW2String("ixCentDesc", "")

			if (descriptionText != "") then
				local description = tooltip:AddRowAfter(anchor, "description")
				description:SetFont("ixSmallFont")
				description:SetText(descriptionText)
				description:SetMaxWidth(math.floor(ScrW() * 0.25))
				description:SizeToContents()
			end

			local dead = tooltip:AddRowAfter(anchor, "centDead")
			dead:SetFont("ixSmallFont")
			dead:SetText("Dead")
			dead:SetTextColor(Color(192, 57, 43))
			dead:SetMaxWidth(maxWidth)
			dead:SizeToContents()
		end
	end

	if (!ent.GetEntityMenu) then
		ent.GetEntityMenu = function(self, client)
			local options = {}

			-- Same rule as living CENTs: only when Allow Inspect is on.
			if (rpg.CentCorpseAllowInspect(self)) then
				options["Inspect Sheet"] = function() end
			end

			-- Admins can revive the corpse (full HP + gun restored from death snapshot).
			if (IsValid(client) and client:IsAdmin()) then
				options["Heal CENT"] = function() end
			end

			return options
		end
	end

	return true
end

hook.Add("ShouldPopulateEntityInfo", "ixHavenCentCorpseInfo", function(entity)
	ensureCentCorpseBindings(entity)
end)

hook.Add("NetworkEntityCreated", "ixHavenCentCorpseBind", function(entity)
	timer.Simple(0, function()
		if (IsValid(entity)) then
			ensureCentCorpseBindings(entity)
		end
	end)
end)
