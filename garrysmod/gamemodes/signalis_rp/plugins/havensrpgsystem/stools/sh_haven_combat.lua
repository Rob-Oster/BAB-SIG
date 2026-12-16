TOOL.Tab = "Main"
TOOL.Category = "Haven's Tools"
TOOL.Name = "#tool.haven_combat.name"
TOOL.Command = "gmod_tool haven_combat"
TOOL.ConfigName = "haven_combat"
TOOL.AddToMenu = false

TOOL.ClientConVar = {
	mode = "1"
}

TOOL.Information = {
	{name = "left"},
	{name = "right"},
	{name = "reload"}
}

local MODE_PULL = 1
local MODE_START = 2
local MODE_END = 3

local MODE_NAMES = {
	[MODE_PULL] = "Pull into combat",
	[MODE_START] = "Start combat",
	[MODE_END] = "End combat"
}

local function isAdmin(ply)
	return IsValid(ply) and ply:IsAdmin()
end

local function getMode(tool)
	return math.Clamp(math.floor(tonumber(tool:GetClientNumber("mode", MODE_PULL)) or MODE_PULL), MODE_PULL, MODE_END)
end

function TOOL:LeftClick(trace)
	if (CLIENT) then
		return true
	end

	local owner = self:GetOwner()

	if (!isAdmin(owner)) then
		return false
	end

	local havenRpg = ix.haven and ix.haven.rpg

	if (!havenRpg or !havenRpg.combat) then
		return false
	end

	local mode = getMode(self)
	local target = trace.Entity

	if (mode == MODE_END) then
		local enc = havenRpg.combat.Get(owner:GetNWInt("ixSf2eCombatId", 0))

		if (!enc) then
			for _, e in pairs(havenRpg.combat.encounters or {}) do
				enc = e
				break
			end
		end

		if (enc and havenRpg.combat.AwardAndEnd) then
			havenRpg.combat.AwardAndEnd(enc)
			owner:Notify("Combat ended.")
		else
			owner:Notify("No active combat.")
		end

		return true
	end

	if (!IsValid(target)) then
		owner:Notify("Aim at a player or CENT.")
		return false
	end

	if (mode == MODE_START or !owner:GetNWBool("ixSf2eInCombat", false)) then
		havenRpg.combat.Begin({
			{
				ent = owner,
				allegiance = owner:GetCharacter() and havenRpg.GetAllegiance(owner:GetCharacter()) or havenRpg.DEFAULT_ALLEGIANCE_PLAYER
			},
			{
				ent = target,
				allegiance = target:IsPlayer()
					and (target:GetCharacter() and havenRpg.GetAllegiance(target:GetCharacter()) or havenRpg.DEFAULT_ALLEGIANCE_PLAYER)
					or havenRpg.DEFAULT_ALLEGIANCE_CENT
			}
		})

		owner:Notify("Combat formed. Roll initiative, then Start Combat.")
		return true
	end

	local enc = havenRpg.combat.Get(owner:GetNWInt("ixSf2eCombatId", 0))

	if (!enc) then
		owner:Notify("No active combat.")
		return false
	end

	local alleg = havenRpg.DEFAULT_ALLEGIANCE_CENT

	if (target:IsPlayer() and target:GetCharacter()) then
		alleg = havenRpg.GetAllegiance(target:GetCharacter())
	end

	havenRpg.combat.AddCombatant(enc, target, alleg)

	if (target:IsPlayer()) then
		target:SetNWBool("ixSf2eInCombat", true)
		target:SetNWInt("ixSf2eCombatId", enc.id)
	end

	havenRpg.combat.SortInitiative(enc)

	if (havenRpg.combat.Sync) then
		havenRpg.combat.Sync(enc)
	end

	owner:Notify("Pulled into combat.")

	return true
end

function TOOL:RightClick(trace)
	if (CLIENT) then
		local mode = getMode(self) % 3 + 1

		RunConsoleCommand("haven_combat_mode", tostring(mode))
		notification.AddLegacy("Combat tool: " .. (MODE_NAMES[mode] or "?"), NOTIFY_GENERIC, 2)
	end

	return true
end

function TOOL:Reload(trace)
	if (CLIENT) then
		RunConsoleCommand("haven_combat_mode", tostring(MODE_PULL))
		notification.AddLegacy("Combat tool: Pull into combat", NOTIFY_GENERIC, 2)
	end

	return true
end

function TOOL:Deploy()
	if (CLIENT and LocalPlayer():IsAdmin()) then
		net.Start("ixSf2eCombatIndexRequest")
		net.SendToServer()
	end
end

function TOOL:DrawHUD()
end

if (CLIENT) then
	language.Add("tool.haven_combat.name", "SF2e Combat")
	language.Add("tool.haven_combat.desc", "Start fights, pull combatants, or end encounters.")
	language.Add("tool.haven_combat.left", "Use the selected combat mode on your aim target")
	language.Add("tool.haven_combat.right", "Cycle mode (Pull / Start / End)")
	language.Add("tool.haven_combat.reload", "Reset to Pull into combat")

	local combatIndexRows = {}
	local combatIndexList

	local function refillCombatIndex()
		if (!IsValid(combatIndexList)) then
			return
		end

		combatIndexList:Clear()

		if (!LocalPlayer():IsAdmin()) then
			combatIndexList:AddLine("—", "Admins only", "", "")
			return
		end

		if (#combatIndexRows == 0) then
			combatIndexList:AddLine("—", "No active combats", "", "")
			return
		end

		for _, row in ipairs(combatIndexRows) do
			local line = combatIndexList:AddLine(
				tostring(row.id or "?"),
				tostring(row.players or 0),
				tostring(row.cents or 0),
				string.format("%d%s", row.round or 1, row.paused and " (paused)" or "")
			)

			line.combatId = tonumber(row.id) or 0
		end
	end

	net.Receive("ixSf2eCombatIndex", function()
		local count = net.ReadUInt(8)
		local rows = {}

		for i = 1, count do
			rows[i] = {
				id = net.ReadUInt(16),
				round = net.ReadUInt(16),
				players = net.ReadUInt(8),
				cents = net.ReadUInt(8),
				paused = net.ReadBool()
			}
		end

		combatIndexRows = rows
		refillCombatIndex()
	end)

	function TOOL.BuildCPanel(panel)
		panel:Help("SF2e Combat Tool")
		panel:Help("Left-click a player or CENT. Right-click cycles mode.")

		local combo = panel:ComboBox("Mode", "haven_combat_mode")
		combo:AddChoice("Pull into combat", "1")
		combo:AddChoice("Start combat", "2")
		combo:AddChoice("End combat", "3")

		panel:Help("Active combats (admins). Double-click a row to join as GM.")

		combatIndexList = vgui.Create("DListView")
		combatIndexList:SetTall(180)
		combatIndexList:AddColumn("ID")
		combatIndexList:AddColumn("Players")
		combatIndexList:AddColumn("CENTs")
		combatIndexList:AddColumn("Round")
		combatIndexList:SetMultiSelect(false)

		combatIndexList.DoDoubleClick = function(_, _, line)
			if (!LocalPlayer():IsAdmin()) then
				return
			end

			local id = line and (line.combatId or tonumber(line:GetColumnText(1)))

			if (!id or id <= 0) then
				return
			end

			net.Start("ixSf2eCombatJoinAsGm")
				net.WriteUInt(id, 16)
			net.SendToServer()
		end

		panel:AddItem(combatIndexList)

		local refresh = panel:Button("Refresh combat list")
		refresh.DoClick = function()
			if (!LocalPlayer():IsAdmin()) then
				notification.AddLegacy("Admins only.", NOTIFY_ERROR, 2)
				return
			end

			net.Start("ixSf2eCombatIndexRequest")
			net.SendToServer()
		end

		refillCombatIndex()

		if (LocalPlayer():IsAdmin()) then
			net.Start("ixSf2eCombatIndexRequest")
			net.SendToServer()
		end
	end
end
