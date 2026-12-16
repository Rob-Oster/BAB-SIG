PLUGIN.name = "Spawn Menu: Items"; 
PLUGIN.author = "Rune Knight, modified by Haven";
PLUGIN.description = "Adds a tab to the spawn menu which players can use to spawn items.";
PLUGIN.license = [[Copyright 2021 Rune Knight

This work is licensed under the Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International License. To view a copy of this license, visit http://creativecommons.org/licenses/by-nc-sa/4.0/ or send a letter to Creative Commons, PO Box 1866, Mountain View, CA 94042, USA.]];

--[[
	STEAM: https://steamcommunity.com/profiles/76561198028996329/
	DISCORD: Rune Knight#5972
]]

CAMI.RegisterPrivilege({
	Name = "Spawn Menu: Items - Spawning",
	MinAccess = "admin"
})

local iconTab = {
	[1] = {"Ammunition", "icon16/tab.png"}, -- :shrug:
	[2] = {"Weapons", "icon16/gun.png"},

	[10] = {"Clothing", "icon16/user_suit.png"},
	[9] = {"Armor", "icon16/shield.png"},
	[11] = {"Consumables", "icon16/pill.png"},
	[12] = {"Medical", "icon16/heart.png"},
	[13] = {"Chemistry", "icon16/drive.png"},

	[20] = {"Storage", "icon16/package.png"},
	[21] = {"Storage: Bags", "icon16/briefcase.png"},
	[22] = {"Communications", "icon16/comments.png"},

	[30] = {"Permits", "icon16/note.png"},
	[31] = {"Documents", "icon16/newspaper_delete.png"},
	[32] = {"Writing", "icon16/newspaper_add.png"},
	[33] = {"Photos", "icon16/photo.png"},
	[34] = {"Cards", "icon16/vcard.png"},
	[35] = {"Intermediates and Junk", "icon16/bricks.png"},
	[36] = {"Food and Drink", "icon16/cup.png"},
	[37] = {"Agriculture", "icon16/world.png"},
	[38] = {"Toys", "icon16/emoticon_smile.png"},
	[39] = {"Awards", "icon16/award_star_gold_1.png"},

	[40] = {"Keys", "icon16/key.png"},
	[41] = {"Tools", "icon16/wrench.png"},
	[42] = {"Technical", "icon16/cog.png"},
	[43] = {"Emplacement", "icon16/bomb.png"},
	
	[50] = {"Miscellaneous", "icon16/error.png"},
	[51] = {"DEPRECATED", "icon16/bin.png"},
};

function PLUGIN:GetExpectedIcon(s)
	for k,v in pairs(iconTab) do
		if v[1] == s then
			return v[2];
		end
	end

	return hook.Run("GetIconsForSpawnMenuItems", s) or "icon16/folder.png";
end

if(SERVER) then
	util.AddNetworkString("spawnmenuspawnitem");
	util.AddNetworkString("spawnmenuitemsreload")

	ix.log.AddType("spawnmenuspawnitem", function(client, name)
		return string.format("%s has spawned \"%s\".", client:GetCharacter():GetName(), tostring(name))
	end);

	net.Receive("spawnmenuspawnitem", function(len, client)
		local u = net.ReadString();
		if(!CAMI.PlayerHasAccess(client, "Spawn Menu: Items - Spawning", nil)) then return end;
		for _, t in pairs(ix.item.list) do
			if(t.uniqueID == u) then
				local spawnPos = client:GetShootPos() + client:GetAimVector() * 84 + Vector(0, 0, 16)
				local spawnData = nil

				-- Stackables / ammo (forge or schema): spawn at full stack when spawnfullstack is on.
				-- Ammo cans stay empty — they are filled at runtime.
				if ix.itemforge and ix.itemforge.ItemDefUsesStackSystem and ix.itemforge.ItemDefUsesStackSystem(t)
				and ix.itemforge.PrepareStackSpawnData
				and not (ix.itemforge.IsAmmoContainerDef and ix.itemforge.IsAmmoContainerDef(t)) then
					spawnData = ix.itemforge.PrepareStackSpawnData(t.uniqueID, nil, {
						allowFullStack = true
					})
				end

				ix.item.Spawn(t.uniqueID, spawnPos, nil, nil, spawnData);
				ix.log.Add(client, "spawnmenuspawnitem", t.name)
				break;
			end
		end
	end);

	-- Rebuild the spawnmenu "Items" tab when forge templates are changed.
	local function broadcastSpawnmenuItemsReload()
		net.Start("spawnmenuitemsreload")
		net.Broadcast()
	end

	hook.Add("OnItemForgeTemplateSaved", "SpawnMenuItemsReloadSaved", broadcastSpawnmenuItemsReload)
	hook.Add("OnItemForgeTemplateDeleted", "SpawnMenuItemsReloadDeleted", broadcastSpawnmenuItemsReload)
	hook.Add("OnItemForgeTemplateRestored", "SpawnMenuItemsReloadRestored", broadcastSpawnmenuItemsReload)
else
	local spawnmenuItemsDirty = false

	function PLUGIN:InitializedPlugins()
		if(SERVER) then return end;
		RunConsoleCommand("spawnmenu_reload"); -- If someone legit knows how to insert stuff into the spawn menu without breaking it or doing it before the spawn menu is created, please tell me. Otherwise, this is the best I got.
	end

	net.Receive("spawnmenuitemsreload", function()
		spawnmenuItemsDirty = true
		-- If spawnmenu is currently open, refresh immediately.
		if IsValid(g_SpawnMenu) and g_SpawnMenu:IsVisible() then
			RunConsoleCommand("spawnmenu_reload")
			spawnmenuItemsDirty = false
		end
	end)

	local PLUGIN = PLUGIN;

	spawnmenu.AddCreationTab("Items", function()
		local p = vgui.Create("SpawnmenuContentPanel");
		local t, n = p.ContentNavBar.Tree, p.OldSpawnlists;
	
		local categoryList = {};
		local firstNode = nil;
		local searchPanel = nil;

		local function BuildSearchPanel(query)
			query = string.Trim(tostring(query or "")):lower();
			if (query == "") then
				if (IsValid(firstNode)) then
					firstNode:InternalDoClick();
				end
				return;
			end

			if (IsValid(searchPanel)) then
				searchPanel:Remove();
				searchPanel = nil;
			end

			searchPanel = vgui.Create("ContentContainer", p);
			searchPanel:SetVisible(false);
			searchPanel:SetTriggerSpawnlistChange(false);

			local results = {};
			for _, item in pairs(ix.item.list) do
				local itemName = (item.GetName and item:GetName()) or item.name or item.uniqueID or "";
				if (string.find(itemName:lower(), query, 1, true)) then
					results[#results + 1] = item;
				end
			end

			table.sort(results, function(a, b)
				local an = ((a.GetName and a:GetName()) or a.name or a.uniqueID or ""):lower();
				local bn = ((b.GetName and b:GetName()) or b.name or b.uniqueID or ""):lower();
				return an < bn;
			end);

			for _, item in ipairs(results) do
				spawnmenu.CreateContentIcon("item", searchPanel, {
					nicename = (item.GetName and item:GetName()) or item.name,
					spawnname = item.uniqueID,
				});
			end

			p:SwitchPanel(searchPanel);
		end

		local miscPriority = nil;
		for i, v in pairs(iconTab) do
			if v[1] == "Miscellaneous" then
				miscPriority = i;
			end
		end

		for uid, item in pairs(ix.item.list) do
			local found = false

			for i, v in pairs(iconTab) do
				if v[1] == item.category then
					categoryList[i] = categoryList[i] or {};
					table.ForceInsert(categoryList[i], item);
					found = true;
					break;
				end
			end

			if !found then
				categoryList[miscPriority] = categoryList[miscPriority] or {};
				table.ForceInsert(categoryList[miscPriority], item);
			end
		end

		for priority, itemList in SortedPairs(categoryList) do
			local categ = iconTab[priority][1];

			local icon16 = PLUGIN:GetExpectedIcon(categ);
			local node = t:AddNode(L(categ), icon16)
			node.DoClick = function(self)
				if(self.PropPanel and IsValid(self.PropPanel)) then 
					self.PropPanel:Remove()
					self.PropPanel = nil;
				end;

				self.PropPanel = vgui.Create("ContentContainer", p);
				self.PropPanel:SetVisible(false);
				self.PropPanel:SetTriggerSpawnlistChange(false);
	
				for k, item in SortedPairsByMemberValue(itemList, "name") do
					spawnmenu.CreateContentIcon("item", self.PropPanel, {
						nicename = (item.GetName and item:GetName()) or item.name,
						spawnname = item.uniqueID,
					})
				end
	
				p:SwitchPanel(self.PropPanel);
			end
		end

		-- Keep search in left nav so it does not reduce content display space.
		local navSearch = vgui.Create("DPanel", p.ContentNavBar);
		navSearch:Dock(TOP);
		navSearch:DockMargin(2, 2, 2, 4);
		navSearch:SetTall(22);
		navSearch.Paint = function() end

		local searchIcon = vgui.Create("DImage", navSearch);
		searchIcon:Dock(LEFT);
		searchIcon:DockMargin(2, 3, 4, 3);
		searchIcon:SetWide(16);
		searchIcon:SetImage("icon16/magnifier.png");

		local searchEntry = vgui.Create("DTextEntry", navSearch);
		searchEntry:Dock(FILL);
		searchEntry:SetUpdateOnType(true);
		searchEntry:SetPlaceholderText("Search");
		searchEntry.OnValueChange = function(_, value)
			BuildSearchPanel(value);
		end
	
		firstNode = t:Root():GetChildNode(0);
		if (IsValid(firstNode)) then
			firstNode:InternalDoClick();
		end

		-- Also refresh when user returns to this tab after forge changes.
		-- We only do this when marked dirty to avoid reloading on every tab click.
		p._ixItemsTabWasVisible = p:IsVisible()
		p.Think = function(self)
			local nowVisible = self:IsVisible()
			if nowVisible and not self._ixItemsTabWasVisible and spawnmenuItemsDirty then
				RunConsoleCommand("spawnmenu_reload")
				spawnmenuItemsDirty = false
			end
			self._ixItemsTabWasVisible = nowVisible
		end
	
		return p;
	
	end, "icon16/cog_add.png", 201);

	spawnmenu.AddContentType("item", function(p, data)
		local n = data.nicename;
		local u = data.spawnname;
		
		local icon = vgui.Create("SpawnIcon", p);
		icon:SetWide(128);
		icon:SetTall(128);
		icon:InvalidateLayout(true);

		local t = ix.item.list;
		local i = t[u];

		local mdl = (i.GetModel and i:GetModel()) or i.model;
		local skin = (i.GetSkin and i:GetSkin()) or i.skin or 0;
		local bdgroups = (i.GetBodyGroups and i:GetBodyGroups()) or i.bodyGroups;

		icon:SetModel(mdl, skin, bdgroups);
		icon:SetTooltip(n);

		icon.DoClick = function(s) 
			surface.PlaySound("ui/buttonclickrelease.wav");
			if(!CAMI.PlayerHasAccess(LocalPlayer(), "Spawn Menu: Items - Spawning", nil)) then 
				return;
			end

			net.Start("spawnmenuspawnitem");
				net.WriteString(u);
			net.SendToServer();
		end

		icon:InvalidateLayout(true);

		if (IsValid(p)) then
			p:Add(icon)
		end

		return icon;
	end);
end
