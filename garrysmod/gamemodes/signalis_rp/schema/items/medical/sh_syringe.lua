ITEM.name = "Syringe"
ITEM.model = Model("models/eternalis/items/medical/syringe.mdl")
ITEM.description = "A sterile syringe with a secured needle. Holds up to 20 mL."
ITEM.category = "Medical"
ITEM.price = 5

ITEM.weight = 0.01
ITEM.addHealth = 0
ITEM.functions.Apply = nil

ITEM.isThermoContainer = true
ITEM.fluidCapacity = 0.02
ITEM.canStore = {"blood", "oxidant", "misc_fluid", "medicine"}
ITEM.canPourOut = false
ITEM.canThermoConsume = false
ITEM.thermoDefaultFullOnPrivilegedSpawn = false

ITEM.organizationenabled = true

ITEM.exRender = true
ITEM.iconCam = {
	pos = Vector(2, -200, 0),
	ang = Angle(0, 90, 270),
	fov = 6,
}
ITEM.bodygroup = {
	needle = 1,
	syringe_part = 1,
}

local function canUse(item)
	return not IsValid(item.entity)
end

local function hasNeedle(item)
	return ix.syringe.HasNeedleAttached(item)
end

function ITEM:OnInstanced()
	if self:GetData("needleAttached") == nil then
		self:SetData("needleAttached", false)
		self:SetData("syringePart", 1)
		self:SetData("currentVolume", 0)
		self:SetData("currentlyStored", nil)
		self:SetData("syringeHistory", {})
	end
end

function ITEM:GetSkin()
	local substance = ix.syringe.GetStoredSubstanceID(self)

	if not substance or ix.syringe.IsEmpty(self) then
		return 0
	end

	return ix.syringe.SUBSTANCE_SKIN[substance] or 3
end

function ITEM:GetBodygroups()
	local needle = ix.syringe.HasNeedleAttached(self) and 1 or 0
	local part = math.floor(tonumber(self:GetData("syringePart", 1)) or 0)

	return tostring(needle) .. tostring(part)
end

function ITEM:GetDescription()
	local lines = {"A sterile syringe with a secured needle. Holds up to 20 mL."}

	if ix.syringe.ShouldShowTooltipField("needle") then
		if ix.syringe.HasNeedleAttached(self) then
			lines[#lines + 1] = "Needle: attached."
		else
			lines[#lines + 1] = "Needle: stowed."
		end
	end

	if ix.syringe.ShouldShowTooltipField("contents") then
		local substance = ix.syringe.GetStoredSubstanceID(self)
		local volume = ix.syringe.GetStoredVolume(self)

		if substance and volume > 1e-6 then
			local subDef = ix.thermo and ix.thermo.GetSubstance and ix.thermo.GetSubstance(substance)
			local label = subDef and subDef.name or substance
			lines[#lines + 1] = string.format("Contents: %.0f mL %s.", volume * 1000, label)
		else
			lines[#lines + 1] = "Contents: empty."
		end
	end

	if ix.syringe.ShouldShowTooltipField("sampleSource") then
		local sourceName = self:GetData("syringeSourceName", nil)

		if isstring(sourceName) and sourceName ~= "" then
			lines[#lines + 1] = "Sample source: " .. sourceName .. "."
		end
	end

	local writtenName = self:GetData("syringeWrittenName", nil)

	if isstring(writtenName) and writtenName ~= "" then
		lines[#lines + 1] = "Written label: " .. writtenName .. "."
	end

	if ix.syringe.ShouldShowTooltipField("priorSubjects") then
		local historyCount = ix.syringe.GetUniqueHistoryCount(self)

		if historyCount > 0 then
			lines[#lines + 1] = string.format("Prior subjects: %d.", historyCount)
		end
	end

	return table.concat(lines, "\n")
end

ITEM.functions.AttachNeedle = {
	name = "Attach Needle",
	icon = "icon16/attach.png",
	OnCanRun = function(item)
		return canUse(item) and not hasNeedle(item)
	end,
	OnRun = function(item)
		local client = item.player

		ix.syringe.SetNeedleAttached(item, true)

		if ix.syringe.IsEmpty(item) then
			ix.syringe.SetSyringePart(item, 1)
		end

		if IsValid(client) then
			client:Notify("You attach the needle to the syringe.")
		end

		return false
	end,
}

ITEM.functions.StowNeedle = {
	name = "Stow Needle",
	icon = "icon16/lock.png",
	OnCanRun = function(item)
		return canUse(item) and hasNeedle(item)
	end,
	OnRun = function(item)
		local client = item.player

		ix.syringe.SetNeedleAttached(item, false)

		if IsValid(client) then
			client:Notify("You stow the needle against the syringe barrel.")
		end

		return false
	end,
}

ITEM.functions.TakeBloodSelf = {
	name = "Self: Take Blood Sample",
	icon = "icon16/user.png",
	OnCanRun = function(item)
		return canUse(item) and hasNeedle(item) and not ix.syringe.IsFull(item)
	end,
	OnRun = function(item)
		local client = item.player

		if not IsValid(client) then
			return false
		end

		local ok, result, substance = ix.syringe.FillFromPlayer(item, client, client)

		if not ok then
			client:Notify(result or "You could not draw a sample.")
			return false
		end

		client:Notify(string.format("You drew a %s sample from yourself.", substance == "oxidant" and "oxidant" or "blood"))

		return false
	end,
}

ITEM.functions.TakeBloodTarget = {
	name = "Target: Take Blood Sample",
	icon = "icon16/group.png",
	OnCanRun = function(item)
		return canUse(item) and hasNeedle(item) and not ix.syringe.IsFull(item)
	end,
	OnRun = function(item)
		local client = item.player

		if not IsValid(client) then
			return false
		end

		local target = ix.syringe.GetTraceTarget(client)

		if not IsValid(target) then
			client:Notify("You need to look at a valid target in range.")
			return false
		end

		local ok, result, substance = ix.syringe.FillFromPlayer(item, client, target)

		if not ok then
			client:Notify(result or "You could not draw a sample.")
			return false
		end

		client:Notify(string.format("You drew a %s sample from %s.", substance == "oxidant" and "oxidant" or "blood", result))

		return false
	end,
}

ITEM.functions.InjectSelf = {
	name = "Self: Inject",
	icon = "icon16/heart.png",
	OnCanRun = function(item)
		return canUse(item) and hasNeedle(item) and ix.syringe.IsFull(item)
	end,
	OnRun = function(item)
		local client = item.player

		if not IsValid(client) then
			return false
		end

		local ok, message = ix.syringe.InjectIntoPlayer(item, client, client)

		if not ok then
			client:Notify(message or "You could not inject yourself.")
			return false
		end

		client:Notify(message)

		return false
	end,
}

ITEM.functions.InjectTarget = {
	name = "Target: Inject",
	icon = "icon16/heart_add.png",
	OnCanRun = function(item)
		return canUse(item) and hasNeedle(item) and ix.syringe.IsFull(item)
	end,
	OnRun = function(item)
		local client = item.player

		if not IsValid(client) then
			return false
		end

		local target = ix.syringe.GetTraceTarget(client)

		if not IsValid(target) then
			client:Notify("You need to look at a valid target in range.")
			return false
		end

		local ok, message = ix.syringe.InjectIntoPlayer(item, client, target)

		if not ok then
			client:Notify(message or "You could not inject your target.")
			return false
		end

		client:Notify(message)

		return false
	end,
}

ITEM.functions.WriteNameSelf = {
	name = "Self: Write Name",
	icon = "icon16/pencil.png",
	OnCanRun = function(item)
		return canUse(item) and hasNeedle(item)
	end,
	OnRun = function(item)
		local client = item.player

		if not IsValid(client) then
			return false
		end

		if not ix.functionality or not ix.functionality.PlayerHasPen(client) then
			client:Notify("You need a pen or pencil in your inventory to write a name.")
			return false
		end

		local character = client:GetCharacter()

		if not character then
			return false
		end

		item:SetData("syringeWrittenName", character:GetName())
		client:Notify("You label the syringe with your name.")

		return false
	end,
}

ITEM.functions.WriteNameTarget = {
	name = "Target: Write Name",
	icon = "icon16/pencil_add.png",
	OnCanRun = function(item)
		return canUse(item) and hasNeedle(item)
	end,
	OnRun = function(item)
		local client = item.player

		if not IsValid(client) then
			return false
		end

		if not ix.functionality or not ix.functionality.PlayerHasPen(client) then
			client:Notify("You need a pen or pencil in your inventory to write a name.")
			return false
		end

		local target = ix.syringe.GetTraceTarget(client)

		if not IsValid(target) then
			client:Notify("You need to look at a valid target in range.")
			return false
		end

		local targetChar = target:GetCharacter()
		local targetName = targetChar and targetChar:GetName() or target:Name()

		item:SetData("syringeWrittenName", targetName)
		client:Notify("You label the syringe with " .. targetName .. "'s name.")

		return false
	end,
}

ITEM.functions.ClearName = {
	name = "Clear Name",
	icon = "icon16/eraser.png",
	OnCanRun = function(item)
		if not canUse(item) then
			return false
		end

		local writtenName = item:GetData("syringeWrittenName", nil)

		return isstring(writtenName) and writtenName ~= ""
	end,
	OnRun = function(item)
		local client = item.player

		if not IsValid(client) then
			return false
		end

		if not ix.functionality or not ix.functionality.PlayerHasEraser(client) then
			client:Notify("You need an eraser in your inventory to clear the written name.")
			return false
		end

		item:SetData("syringeWrittenName", nil)
		client:Notify("You clear the written name from the syringe.")

		return false
	end,
}
