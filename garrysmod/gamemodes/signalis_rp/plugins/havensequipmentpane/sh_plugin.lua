PLUGIN.name = "Equipment Pane"
PLUGIN.author = "Haven"
PLUGIN.description = "Standalone equipment model + inventory tab layout. Items need outfitCategory matching equipment slots. Works with the Weight plugin."

ix.util.Include("sv_database.lua")
ix.util.Include("sv_hooks.lua")
ix.util.Include("libs/sh_equipment_slots.lua")
ix.util.Include("libs/sh_charpanel.lua")
ix.util.Include("libs/sh_character.lua")
ix.util.Include("libs/sh_bag_ui.lua")
ix.util.IncludeDir(PLUGIN.folder .. "/meta", true)

ix.util.Include("libs/sv_charpanel.lua")

ix.util.Include("libs/cl_inventory_shell.lua")
ix.util.Include("libs/cl_bag_ui.lua")
ix.util.Include("libs/cl_charpanel.lua")
ix.util.Include("libs/cl_character_sync.lua")
ix.util.IncludeDir(PLUGIN.folder .. "/derma", true)


function PLUGIN:CharPanelCanUse(client)
	local character = client:GetCharacter()

	if (!character or !character:GetInventory()) then
		return true
	end

	for _, v in pairs(character:GetInventory():GetItems()) do
		if (v.outfitCategory and v:GetData("equip") == true) then
			return false
		end
	end
end

if (CLIENT) then
	function PLUGIN:RefreshInventoryEquipmentPane()
		local character = LocalPlayer():GetCharacter()

		if (character and ix.haven and ix.haven.invShell and ix.haven.invShell.EnsureCharacterInventoryRef) then
			ix.haven.invShell.EnsureCharacterInventoryRef(character)
		end

		if (character and ix.haven and ix.haven.RecoverCharPanel) then
			ix.haven.RecoverCharPanel(character)
		end

		local equipmentHost = ix.gui.containerCharPanel

		if (!IsValid(equipmentHost)) then
			local shell = ix.gui.havenInventoryShell

			if (IsValid(shell) and IsValid(shell.equipmentContent)) then
				equipmentHost = shell.equipmentContent
				ix.gui.containerCharPanel = equipmentHost
			else
				return
			end
		end

		if (character and ix.haven and ix.haven.RecoverCharPanel) then
			ix.haven.RecoverCharPanel(character)
		end

		local charPanelData = character and character:GetCharPanel()

		equipmentHost:Clear()

		if (charPanelData) then
			timer.Remove("HavenEquipPaneRetryRefresh")

			local equipmentPane = equipmentHost:Add("ixCharacterPane")
			equipmentPane:SetPos(0, 0)
			equipmentPane:SetCharacter(character, charPanelData)

			if (IsValid(ix.gui.havenInventoryShell)) then
				ix.gui.havenInventoryShell:EnsureCornerButtons(equipmentPane)
			end
		else
			local placeholder = equipmentHost:Add("DLabel")
			placeholder:Dock(FILL)
			placeholder:SetContentAlignment(5)
			placeholder:SetText("Equipment panel unavailable.")
			placeholder:SetTextColor(color_white)

			-- Char panel sync is async after travel auto-load; retry briefly once it arrives.
			local plugin = self
			local tries = 0

			timer.Create("HavenEquipPaneRetryRefresh", 0.35, 12, function()
				tries = tries + 1

				local char = LocalPlayer().GetCharacter and LocalPlayer():GetCharacter()

				if (!char) then
					return
				end

				if (ix.haven and ix.haven.RecoverCharPanel) then
					ix.haven.RecoverCharPanel(char)
				end

				if (char:GetCharPanel() or tries >= 12) then
					timer.Remove("HavenEquipPaneRetryRefresh")

					if (char:GetCharPanel() and plugin.RefreshInventoryEquipmentPane) then
						plugin:RefreshInventoryEquipmentPane()
					end
				end
			end)
		end
	end

	function PLUGIN:EnsureInventorySubpanelPin(subpanel)
		if (!IsValid(subpanel) or subpanel._havenInvPinned) then
			return
		end

		subpanel._havenInvPinned = true

		local oldSetPos = subpanel.SetPos

		subpanel.SetPos = function(panel, x, y)
			return oldSetPos(panel, x, 0)
		end

		subpanel.Think = function(panel)
			if (panel:GetY() != 0) then
				oldSetPos(panel, panel:GetX(), 0)
			end
		end
	end

	function PLUGIN:AlignInventorySubpanel(subpanel)
		if (!IsValid(subpanel)) then
			return
		end

		self:EnsureInventorySubpanelPin(subpanel)

		local menu = subpanel:GetParent()
		local x = subpanel:GetX()

		if (IsValid(menu) and menu.GetLeftOffset) then
			x = menu:GetLeftOffset()
		end

		local menuH = IsValid(menu) and menu:GetTall() or ScrH()
		local menuW = IsValid(menu) and menu:GetWide() or ScrW()

		subpanel:SetPos(x, 0)
		subpanel:SetSize(menuW - x, menuH)
	end

	function PLUGIN:FinishInventoryTabLayout(shell, panel, character)
		if (!IsValid(shell) or !IsValid(panel) or !ix.haven.invShell) then
			return
		end

		ix.haven.invShell.RequestInventoryTabSetup({
			shell = shell,
			panel = panel,
			character = character,
			container = shell.menuContainer,
			plugin = self,
		})
	end

	function PLUGIN:RegisterInventoryLayout()
		local plugin = self

		hook.Remove("CreateMenuButtons", "ixInventory")

		hook.Add("CreateMenuButtons", "ixInventory", function(tabs)
			if (hook.Run("CanPlayerViewInventory") == false) then
				return
			end

			tabs["inv"] = {
				bDefault = true,
				OnSelected = function(subpanel)
					plugin:AlignInventorySubpanel(subpanel)

					local character = LocalPlayer():GetCharacter()

					if (ix.haven.invShell and ix.haven.invShell.EnsureCharacterInventoryRef) then
						ix.haven.invShell.EnsureCharacterInventoryRef(character)
					end

					if (ix.haven.invShell and ix.haven.invShell.RequestInventoryTabSetup and IsValid(ix.gui.havenInventoryShell)) then
						ix.haven.invShell.RequestInventoryTabSetup({
							shell = ix.gui.havenInventoryShell,
							panel = ix.gui.inv1,
							character = LocalPlayer():GetCharacter(),
							container = subpanel,
							plugin = plugin,
						})
					end
				end,
				Create = function(info, container)
					plugin:AlignInventorySubpanel(container)

					local character = LocalPlayer():GetCharacter()

					if (ix.haven.bagUI) then
						ix.haven.bagUI._shellRecreating = IsValid(ix.gui.havenInventoryShell)
					end

					if (ix.haven.invShell and ix.haven.invShell.EnsureCharacterInventoryRef) then
						ix.haven.invShell.EnsureCharacterInventoryRef(character)
					end

					local shell = container:Add("ixHavenInventoryShell")
					shell:Dock(FILL)
					shell:DockMargin(0, 0, 0, 0)
					shell.menuContainer = container

					ix.gui.havenInventoryShell = shell
					ix.gui.containerCharPanel = shell.equipmentContent

					plugin:RefreshInventoryEquipmentPane()

					local canvas = shell.inventoryHost:Add("DTileLayout")
					local canvasLayout = canvas.PerformLayout

					canvas.PerformLayout = nil
					canvas:SetBorder(0)
					canvas:SetSpaceX(2)
					canvas:SetSpaceY(2)
					canvas:Dock(FILL)

					ix.gui.menuInventoryContainer = canvas
					shell:SetupInventoryCanvas(canvas)

					local panel = canvas:Add("ixInventory")
					panel:SetPos(0, 0)
					panel:SetDraggable(false)
					panel:SetSizable(false)
					panel:SetTitle(nil)
					panel.bNoBackgroundBlur = true
					panel.childPanels = {}

					local inventory = character and character:GetInventory()

					if (inventory) then
						panel:SetInventory(inventory)
					end

					ix.gui.inv1 = panel

					canvas.PerformLayout = canvasLayout

					timer.Remove("ix.haven.FinalizeMenuBagPanels")

					if (ix.haven.bagUI) then
						ix.haven.bagUI._shellRecreating = false
					end

					plugin:FinishInventoryTabLayout(shell, panel, character)
				end
			}
		end)
	end

	function PLUGIN:InitializedPlugins()
		self:RegisterInventoryLayout()

		if (ix.haven.bagUI and ix.haven.bagUI.RegisterMenuCloseHook) then
			ix.haven.bagUI.RegisterMenuCloseHook()
		end

		hook.Add("MenuSubpanelCreated", "HavenEquipmentPaneInvDock", function(name, subpanel)
			if (name == "inv") then
				self:AlignInventorySubpanel(subpanel)
			end
		end)
	end
end
