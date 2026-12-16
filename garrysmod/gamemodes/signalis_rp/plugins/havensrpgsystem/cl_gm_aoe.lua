if (!CLIENT) then return end

-- GM AOE Effect: freeform burst/cone that deals damage, sets HP, or toggles conditions.

local rpg = ix.haven.rpg
local UI = ix.haven.sf2eUI
local C = (UI and UI.colors) or {}

local aoeFrame

local EFFECT_TYPES = {
	{id = "damage", label = "Deal Damage"},
	{id = "heal", label = "Heal"},
	{id = "set_hp", label = "Set HP"},
	{id = "condition_add", label = "Apply Condition"},
	{id = "condition_remove", label = "Remove Condition"}
}

local function closeAoeFrame()
	if (IsValid(aoeFrame)) then
		aoeFrame:Remove()
	end

	aoeFrame = nil
end

local function conditionChoices()
	local list = {}

	if (rpg.conditions and istable(rpg.conditions.list)) then
		for id, def in pairs(rpg.conditions.list) do
			if (istable(def) and !def.aliasOf) then
				list[#list + 1] = {
					id = tostring(id),
					label = tostring(def.name or id),
					wantsValue = def.value == true
				}
			end
		end
	end

	table.sort(list, function(a, b)
		return a.label < b.label
	end)

	return list
end

local function sendAoe(payload)
	net.Start("ixSf2eGmAoeEffect")
		net.WriteString(payload.shape or "burst")
		net.WriteUInt(math.max(5, math.floor(tonumber(payload.rangeFeet) or 30)), 10)
		net.WriteUInt(math.max(0, math.floor(tonumber(payload.burstFeet) or 10)), 10)
		net.WriteUInt(math.max(15, math.floor(tonumber(payload.coneDeg) or 90)), 9)
		net.WriteVector(payload.aimPos or vector_origin)
		net.WriteString(payload.effect or "damage")
		net.WriteString(payload.conditionId or "")
		net.WriteInt(math.floor(tonumber(payload.amount) or 0), 16)
		net.WriteBool(payload.nonlethal == true)
	net.SendToServer()
end

function rpg.OpenGmAoeEffectPrompt()
	closeAoeFrame()

	local ply = LocalPlayer()
	local row = rpg._combatState and rpg._combatState.combatants and rpg._combatState.combatants[ply:EntIndex()]

	if (!istable(row) or row.observer != true) then
		ply:Notify("Join combat as a GM to use AOE Effect.")
		return
	end

	if (!(ply:IsAdmin() or (ply.IsStaff and ply:IsStaff()))) then
		ply:Notify("Staff only.")
		return
	end

	local conditions = conditionChoices()
	local effectId = "damage"
	local shapeId = "burst"
	local selectedCondition = conditions[1] and conditions[1].id or "frightened"

	aoeFrame = vgui.Create("DFrame")
	UI.SkinFrame(aoeFrame, "AOE Effect", "Freeform GM area tool")
	aoeFrame:SetSize(440, 460)
	aoeFrame:Center()
	aoeFrame:MakePopup()
	aoeFrame:DockPadding(16, 70, 16, 14)

	local function addLabel(text)
		local lab = aoeFrame:Add("DLabel")
		lab:Dock(TOP)
		lab:DockMargin(0, 6, 0, 2)
		lab:SetTall(18)
		lab:SetFont("ixSf2eTiny")
		lab:SetTextColor(C.textDim or color_white)
		lab:SetText(text)
		return lab
	end

	addLabel("Effect")
	local effectBox = aoeFrame:Add("DComboBox")
	effectBox:Dock(TOP)
	effectBox:SetTall(28)

	for _, entry in ipairs(EFFECT_TYPES) do
		effectBox:AddChoice(entry.label, entry.id, entry.id == effectId)
	end

	effectBox.OnSelect = function(_, _, _, data)
		effectId = tostring(data or "damage")
	end

	addLabel("Shape")
	local shapeBox = aoeFrame:Add("DComboBox")
	shapeBox:Dock(TOP)
	shapeBox:SetTall(28)
	shapeBox:AddChoice("Burst (radius at aim point)", "burst", true)
	shapeBox:AddChoice("Cone (from you)", "cone", false)
	shapeBox.OnSelect = function(_, _, _, data)
		shapeId = tostring(data or "burst")
	end

	addLabel("Range / throw feet (burst place distance, or cone length)")
	local rangeEntry = aoeFrame:Add("DTextEntry")
	rangeEntry:Dock(TOP)
	rangeEntry:SetTall(28)
	rangeEntry:SetNumeric(true)
	rangeEntry:SetValue("30")

	addLabel("Burst radius feet (ignored for cone)")
	local burstEntry = aoeFrame:Add("DTextEntry")
	burstEntry:Dock(TOP)
	burstEntry:SetTall(28)
	burstEntry:SetNumeric(true)
	burstEntry:SetValue("10")

	addLabel("Amount (damage / heal / set HP / condition value)")
	local amountEntry = aoeFrame:Add("DTextEntry")
	amountEntry:Dock(TOP)
	amountEntry:SetTall(28)
	amountEntry:SetNumeric(true)
	amountEntry:SetValue("10")

	addLabel("Condition")
	local condBox = aoeFrame:Add("DComboBox")
	condBox:Dock(TOP)
	condBox:SetTall(28)

	for _, entry in ipairs(conditions) do
		condBox:AddChoice(entry.label, entry.id, entry.id == selectedCondition)
	end

	condBox.OnSelect = function(_, _, _, data)
		selectedCondition = tostring(data or "")
	end

	local nonlethal = false
	local lethalBtn = aoeFrame:Add("DButton")
	lethalBtn:Dock(TOP)
	lethalBtn:DockMargin(0, 10, 0, 0)
	lethalBtn:SetTall(28)
	lethalBtn:SetText("Damage is Lethal")
	lethalBtn.DoClick = function()
		nonlethal = !nonlethal
		lethalBtn:SetText(nonlethal and "Damage is Nonlethal" or "Damage is Lethal")
	end

	local aimBtn = UI.Button(aoeFrame, "Aim Area", "primary", function()
		local payload = {
			shape = shapeId,
			rangeFeet = tonumber(rangeEntry:GetValue()) or 30,
			burstFeet = tonumber(burstEntry:GetValue()) or 10,
			coneDeg = 90,
			effect = effectId,
			conditionId = selectedCondition,
			amount = tonumber(amountEntry:GetValue()) or 0,
			nonlethal = nonlethal
		}

		closeAoeFrame()

		if (!rpg.BeginFreeformAreaAim) then
			ply:Notify("Area aim is unavailable.")
			return
		end

		rpg.BeginFreeformAreaAim({
			shape = payload.shape,
			rangeFeet = payload.rangeFeet,
			burstFeet = payload.burstFeet,
			coneDeg = payload.coneDeg,
			includeDowned = true,
			onConfirm = function(_, aimPos)
				payload.aimPos = aimPos or vector_origin
				sendAoe(payload)
			end
		})
	end)
	aimBtn:Dock(BOTTOM)
	aimBtn:DockMargin(0, 8, 0, 0)

	local cancel = UI.Button(aoeFrame, "Cancel", "ghost", closeAoeFrame)
	cancel:Dock(BOTTOM)
end
