local PLUGIN = PLUGIN

local color_green = Color(50, 150, 100)
local color_red = Color(150, 50, 50)

local PANEL = {}

function PANEL:Init()
	self:Dock(TOP)
	self:SetTall(64)
	self:SetText("")
end

function PANEL:SetRecipe(recipeTable)
	self.recipeTable = recipeTable

	self.icon = self:Add("SpawnIcon")
	self.icon:InvalidateLayout(true)
	self.icon:Dock(LEFT)
	self.icon:DockMargin(0, 0, 8, 0)
	self.icon:SetMouseInputEnabled(false)
	self.icon:SetModel(recipeTable:GetModel(), recipeTable:GetSkin())
	self.icon.PaintOver = function() end

	self.name = self:Add("DLabel")
	self.name:Dock(FILL)
	self.name:SetContentAlignment(4)
	self.name:SetTextColor(color_white)
	self.name:SetFont("ixMenuButtonFont")
	self.name:SetExpensiveShadow(1, Color(0, 0, 0, 200))
	self.name:SetText(recipeTable.GetName and recipeTable:GetName() or L(recipeTable.name))

	self:SetBackgroundColor(recipeTable:OnCanCraft(LocalPlayer()) and color_green or color_red)
end

function PANEL:DoClick()
	if (!self.recipeTable) then
		return
	end

	net.Start("ixCraftRecipe")
		net.WriteString(self.recipeTable.uniqueID)
	net.SendToServer()

	if (IsValid(ix.gui.menu)) then
		ix.gui.menu:Remove()
	end
end

function PANEL:PaintBackground(width, height)
	local alpha = self.currentBackgroundAlpha

	derma.SkinFunc("DrawImportantBackground", 0, 0, width, height, ColorAlpha(self.backgroundColor, alpha))
end

vgui.Register("ixBuildingRecipe", PANEL, "ixMenuButton")

PANEL = {}

function PANEL:Init()
	ix.gui.building = self

	self:SetSize(self:GetParent():GetSize())

	self.categories = self:Add("DScrollPanel")
	self.categories:Dock(LEFT)
	self.categories:SetWide(260)
	self.categories.Paint = function(this, w, h)
		surface.SetDrawColor(0, 0, 0, 66)
		surface.DrawRect(0, 0, w, h)
	end
	self.categoryPanels = {}

	self.scroll = self:Add("DScrollPanel")
	self.scroll:Dock(FILL)

	self.search = self:Add("ixIconTextEntry")
	self.search:SetEnterAllowed(false)
	self.search:Dock(TOP)

	local leftMargin = self.search:GetDockMargin()
	self.search:DockMargin(leftMargin, 0, 0, 0)

	self.search.OnChange = function()
		local text = self.search:GetText():lower()

		if (self.selected) then
			self:LoadRecipes(self.selected.category, text:find("%S") and text or nil)
			self.scroll:InvalidateLayout()
		end
	end

	local craft = ix.buildmode.GetCraft()
	local first = true

	if (craft) then
		for _, v in pairs(craft.recipes) do
			if (!ix.buildmode.IsBuildRecipe(v)) then
				continue
			end

			if (v:OnCanSee(LocalPlayer()) == false) then
				continue
			end

			if (!self.categoryPanels[L(v.category)]) then
				self.categoryPanels[L(v.category)] = v.category
			end
		end
	end

	for category, realName in SortedPairs(self.categoryPanels) do
		local button = self.categories:Add("ixMenuButton")
		button:Dock(TOP)
		button:SetText(category)
		button:SizeToContents()
		button.Paint = function(this, w, h)
			surface.SetDrawColor(self.selected == this and ix.config.Get("color") or color_transparent)
			surface.DrawRect(0, 0, w, h)
		end
		button.DoClick = function(this)
			if (self.selected != this) then
				self.selected = this
				self:LoadRecipes(realName)
				timer.Simple(0.01, function()
					self.scroll:InvalidateLayout()
				end)
			end
		end
		button.category = realName

		if (first) then
			self.selected = button
			first = false
		end

		self.categoryPanels[realName] = button
	end

	if (self.selected) then
		self:LoadRecipes(self.selected.category)
	end
end

function PANEL:LoadRecipes(category, search)
	category = category or "Building"
	local craft = ix.buildmode.GetCraft()

	self.scroll:Clear()
	self.scroll:InvalidateLayout(true)

	if (!craft) then
		return
	end

	for _, recipeTable in SortedPairsByMemberValue(craft.recipes, "name") do
		if (!ix.buildmode.IsBuildRecipe(recipeTable)) then
			continue
		end

		if (recipeTable:OnCanSee(LocalPlayer()) == false) then
			continue
		end

		if (recipeTable.category != category) then
			continue
		end

		if (search and search != "" and !L(recipeTable.name):lower():find(search, 1, true)) then
			continue
		end

		local recipeButton = self.scroll:Add("ixBuildingRecipe")
		recipeButton:SetRecipe(recipeTable)

		if (PLUGIN.PopulateRecipeTooltip) then
			recipeButton:SetHelixTooltip(function(tooltip)
				PLUGIN:PopulateRecipeTooltip(tooltip, recipeTable)
			end)
		end
	end
end

vgui.Register("ixBuilding", PANEL, "EditablePanel")

hook.Add("CreateMenuButtons", "ixBuilding", function(tabs)
	if (hook.Run("BuildBuildingMenu") != false) then
		tabs["building"] = function(container)
			container:Add("ixBuilding")
		end
	end
end)
