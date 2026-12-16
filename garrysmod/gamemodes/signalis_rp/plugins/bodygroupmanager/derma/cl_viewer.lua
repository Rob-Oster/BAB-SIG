
local PLUGIN = PLUGIN

local PANEL = {}

local function shouldShowBodygroup(group)
	if (!group or (group.num or 0) <= 1) then
		return false
	end

	local name = string.lower(group.name or "")

	if (name == "model") then
		return false
	end

	return true
end

local function getBodygroupValueText(group, value)
	if (value == 0 and string.find(string.lower(group.name or ""), "skin", 1, true)) then
		return "None"
	end

	return tostring(value)
end

local function getSkinValueText(value)
	return tostring(value)
end

function PANEL:Init()
	local pWidth, pHeight = ScrW() * 0.75, ScrH() * 0.75
	self:SetSize(pWidth, pHeight)
	self:Center()
	self:SetBackgroundBlur(true)
	self:SetDeleteOnClose(true)

	self:MakePopup()
	self:SetTitle("Bodygroup Manager")

	self.bodygroups = self:Add("DScrollPanel")
	self.bodygroups:Dock(RIGHT)
end

function PANEL:AddOptionRow(name, currentValue, maxValue, getValueText, onChange)
	local row = self.bodygroups:Add("DPanel")
	row:Dock(TOP)
	row:DockMargin(8, 8, 8, 0)
	row:SetTall(50)

	local label = row:Add("DLabel")
	label:SetText(name:gsub("^%l", string.upper))
	label:SetFont("ixMediumFont")
	label:Dock(LEFT)
	label:DockMargin(30, 0, 0, 0)
	label:SetWidth(200)

	local nextButton = row:Add("DButton")
	local valueLabel = row:Add("DLabel")
	local previousButton = row:Add("DButton")

	nextButton:Dock(RIGHT)
	nextButton:SetText("Next")

	valueLabel:SetText(getValueText(currentValue.value))
	valueLabel:SetFont("ixMediumFont")
	valueLabel:Dock(RIGHT)
	valueLabel:SetContentAlignment(5)
	valueLabel:SetWidth(64)

	previousButton:Dock(RIGHT)
	previousButton:SetText("Previous")

	nextButton.DoClick = function()
		if (currentValue.value >= maxValue) then
			return
		end

		currentValue.value = currentValue.value + 1
		valueLabel:SetText(getValueText(currentValue.value))
		onChange(currentValue.value)
	end

	previousButton.DoClick = function()
		if (currentValue.value <= 0) then
			return
		end

		currentValue.value = currentValue.value - 1
		valueLabel:SetText(getValueText(currentValue.value))
		onChange(currentValue.value)
	end

	return currentValue
end

function PANEL:Display(target)
	local pWidth, pHeight = ScrW() * 0.75, ScrH() * 0.75

	self.saveButton = self:Add("DButton")
	self.saveButton:Dock(BOTTOM)
	self.saveButton:DockMargin(0, 4, 0, 0)
	self.saveButton:SetText("Save Changes")
	self.saveButton.DoClick = function()
		local bodygroups = {}

		for index, entry in pairs(self.bodygroupIndex or {}) do
			bodygroups[index] = entry.value
		end

		local skin = self.skinValue and self.skinValue.value or self.target:GetSkin() or 0

		net.Start("ixBodygroupTableSet")
			net.WriteEntity(self.target)
			net.WriteTable(bodygroups)
			net.WriteUInt(skin, 8)
		net.SendToServer()
	end

	self.bodygroups:SetWide(pWidth * 0.5)

	self.model = self:Add("DAdjustableModelPanel")
	self.model:SetSize(pWidth * 0.5, pHeight)
	self.model:Dock(LEFT)
	self.model:SetModel(target:GetModel())
	self.model:SetLookAng(Angle(10, 225, 0))
	self.model:SetCamPos(Vector(40, 40, 50))

	function self.model:FirstPersonControls()
		local x, y = self:CaptureMouse()

		local scale = self:GetFOV() / 180
		x = x * -0.5 * scale
		y = y * 0.5 * scale

		self.aLookAngle = self.aLookAngle + Angle(y, x, 0)

		local movement = Vector(0, 0, 0)

		if (input.IsKeyDown(KEY_W) or input.IsKeyDown(KEY_UP)) then movement = movement + self.aLookAngle:Forward() end
		if (input.IsKeyDown(KEY_S) or input.IsKeyDown(KEY_DOWN)) then movement = movement - self.aLookAngle:Forward() end
		if (input.IsKeyDown(KEY_A) or input.IsKeyDown(KEY_LEFT)) then movement = movement - self.aLookAngle:Right() end
		if (input.IsKeyDown(KEY_D) or input.IsKeyDown(KEY_RIGHT)) then movement = movement + self.aLookAngle:Right() end
		if (input.IsKeyDown(KEY_SPACE)) then movement = movement + self.aLookAngle:Up() end
		if (input.IsKeyDown(KEY_LCONTROL)) then movement = movement - self.aLookAngle:Up() end

		local speed = input.IsShiftDown() and 4 or 0.5
		self.vCamPos = self.vCamPos + movement * speed
	end

	self.target = target
	self:PopulateBodygroupOptions()
	self:SetTitle(target:GetName())

	function self.model:LayoutEntity(entity)
		entity:SetAngles(Angle(0, 45, 0))

		local sequence = entity:SelectWeightedSequence(ACT_IDLE)

		if (sequence <= 0) then
			sequence = entity:LookupSequence("idle_unarmed")
		end

		if (sequence > 0) then
			entity:ResetSequence(sequence)
		else
			local found = false

			for _, v in ipairs(entity:GetSequenceList()) do
				if ((v:lower():find("idle") or v:lower():find("fly")) and v != "idlenoise") then
					entity:ResetSequence(v)
					found = true
					break
				end
			end

			if (!found) then
				entity:ResetSequence(4)
			end
		end
	end
end

function PANEL:PopulateBodygroupOptions()
	if (self.bBodygroupsPopulated) then
		return
	end

	self.bodygroupIndex = {}
	self.skinValue = nil
	self.bodygroups:Dock(RIGHT)

	local entity = IsValid(self.model) and self.model.Entity

	if (!IsValid(entity)) then
		timer.Simple(0, function()
			if (!IsValid(self) or !IsValid(self.model)) then
				return
			end

			self:PopulateBodygroupOptions()
		end)

		return
	end

	self.bBodygroupsPopulated = true

	local character = self.target:GetCharacter()
	local savedSkin = tonumber(character and character:GetData("skin", self.target:GetSkin()) or self.target:GetSkin()) or 0
	local skinCount = entity:SkinCount()

	if (skinCount > 1) then
		local skinValue = {
			value = math.Clamp(savedSkin, 0, skinCount - 1)
		}

		self.skinValue = self:AddOptionRow("Skin", skinValue, skinCount - 1, getSkinValueText, function(value)
			entity:SetSkin(value)
		end)

		entity:SetSkin(skinValue.value)
	end

	for _, group in ipairs(self.target:GetBodyGroups()) do
		if (!shouldShowBodygroup(group)) then
			continue
		end

		local index = group.id
		local currentValue = {
			value = self.target:GetBodygroup(index)
		}

		self.bodygroupIndex[index] = self:AddOptionRow(
			group.name,
			currentValue,
			entity:GetBodygroupCount(index) - 1,
			function(value)
				return getBodygroupValueText(group, value)
			end,
			function(value)
				entity:SetBodygroup(index, value)
			end
		)

		entity:SetBodygroup(index, currentValue.value)
	end
end

vgui.Register("ixBodygroupView", PANEL, "DFrame")
