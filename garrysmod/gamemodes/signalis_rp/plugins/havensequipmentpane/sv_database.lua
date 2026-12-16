local PLUGIN = PLUGIN

function PLUGIN:EnsureItemsSchemaRegistered()
	ix.db.schema = ix.db.schema or {}

	if (ix.db.schema.ix_items) then
		return
	end

	local defaultColumns = {
		item_id = true,
		inventory_id = true,
		unique_id = true,
		character_id = true,
		player_id = true,
		data = true,
		x = true,
		y = true,
	}

	ix.db.schema.ix_items = defaultColumns

	local insert = mysql:InsertIgnore("ix_schema")
		insert:Insert("table", "ix_items")
		insert:Insert("columns", util.TableToJSON(defaultColumns))
	insert:Execute()
end

function PLUGIN:EnsureCharPanelSchema()
	if (self.bCharPanelSchemaReady) then
		return
	end

	self.bCharPanelSchemaReady = true

	local query = mysql:Create("ix_charpanels")
		query:Create("panel_id", "INT(11) UNSIGNED NOT NULL AUTO_INCREMENT")
		query:Create("character_id", "INT(11) UNSIGNED NOT NULL")
		query:PrimaryKey("panel_id")
	query:Execute()

	self:EnsureItemsPanelColumn()
end

function PLUGIN:OnLoadDatabaseTables()
	self:EnsureCharPanelSchema()
end

--- Returns whether ix_items already has a panel_id column (any adapter).
function PLUGIN:ItemsPanelColumnExists()
	if (mysql.module == "sqlite") then
		local result = sql.Query("PRAGMA table_info(ix_items)")

		if (istable(result)) then
			for _, row in ipairs(result) do
				if (row.name == "panel_id") then
					return true
				end
			end
		end

		return false
	end

	-- MySQL / MariaDB: synchronous check via RawQuery is awkward; rely on Helix schema tracking when possible.
	return false
end

--- Record panel_id in Helix ix_schema so we do not ALTER again.
function PLUGIN:MarkPanelIdInSchema()
	self:EnsureItemsSchemaRegistered()

	if (ix.db.schema.ix_items.panel_id) then
		return
	end

	ix.db.schema.ix_items.panel_id = true

	local update = mysql:Update("ix_schema")
		update:Update("columns", util.TableToJSON(ix.db.schema.ix_items))
		update:Where("table", "ix_items")
	update:Execute()
end

--- Add panel_id once. Safe if a previous load already added the column.
function PLUGIN:EnsureItemsPanelColumn()
	self:EnsureItemsSchemaRegistered()

	if (ix.db.schema.ix_items.panel_id) then
		return
	end

	local function addPanelColumn()
		local alter = mysql:Alter("ix_items")
			alter:Add("panel_id", "INT(11) UNSIGNED DEFAULT NULL")
		alter:Callback(function()
			self:MarkPanelIdInSchema()
		end)
		alter:Execute()
	end

	if (mysql.module == "sqlite") then
		if (self:ItemsPanelColumnExists()) then
			self:MarkPanelIdInSchema()
			return
		end

		addPanelColumn()
		return
	end

	mysql:RawQuery("SHOW COLUMNS FROM `ix_items` LIKE 'panel_id'", function(result)
		if (istable(result) and #result > 0) then
			self:MarkPanelIdInSchema()
			return
		end

		addPanelColumn()
	end)
end

function PLUGIN:CharacterDeleted(client, id, isCurrentChar)
	local query = mysql:Delete("ix_charpanels")
		query:Where("character_id", id)
	query:Execute()
end

function PLUGIN:LoadCharPanelForCharacter(client, character)
	if (!IsValid(client) or !character) then
		return
	end

	-- A disconnect mid-query can leave this stuck true on cached characters (ISL same-node reconnect).
	local loadingStarted = tonumber(character.ixCharPanelLoadingStarted) or 0

	if (character.ixCharPanelLoading) then
		if (loadingStarted > 0 and (CurTime() - loadingStarted) < 15) then
			return
		end

		character.ixCharPanelLoading = false
		character.ixCharPanelLoadingStarted = nil
	end

	local existing = character:GetCharPanel()

	if (existing) then
		existing:AddReceiver(client)
		hook.Run("PreCharPanelClientSync", client, character, existing)
		existing:Sync(client, true, function()
			hook.Run("CharPanelLoaded", character)
		end)

		return
	end

	character.ixCharPanelLoading = true
	character.ixCharPanelLoadingStarted = CurTime()
	self:EnsureCharPanelSchema()

	local charID = character:GetID()

	local charPanelQuery = mysql:Select("ix_charpanels")
		charPanelQuery:Select("panel_id")
		charPanelQuery:Select("character_id")
		charPanelQuery:Where("character_id", charID)
		charPanelQuery:Callback(function(info)
			if (!IsValid(client) or !ix.char.loaded[charID]) then
				character.ixCharPanelLoading = false
				character.ixCharPanelLoadingStarted = nil
				return
			end

			if (istable(info) and #info > 0) then
				local row = info[1]
				local panelID = tonumber(row.panel_id)

				if (!panelID or panelID < 1) then
					character.ixCharPanelLoading = false
					character.ixCharPanelLoadingStarted = nil
					ErrorNoHalt("[havensequipmentpane] Invalid panel_id for character " .. charID .. "\n")
					return
				end

				ix.charPanel.RestoreCharPanel(panelID, function(charPanel)
					character.ixCharPanelLoading = false
					character.ixCharPanelLoadingStarted = nil

					if (!IsValid(client) or !ix.char.loaded[charID]) then
						return
					end

					character:SetCharPanel(charPanel)
					charPanel:SetOwner(charID)
					charPanel:AddReceiver(client)
					hook.Run("PreCharPanelClientSync", client, character, charPanel)
					charPanel:Sync(client, true, function()
						hook.Run("CharPanelLoaded", character)
					end)
				end)
			else
				local insertQuery = mysql:Insert("ix_charpanels")
					insertQuery:Insert("character_id", charID)
					insertQuery:Callback(function(result, status, lastID)
						character.ixCharPanelLoading = false
						character.ixCharPanelLoadingStarted = nil

						if (!IsValid(client) or !ix.char.loaded[charID]) then
							return
						end

						lastID = tonumber(lastID)

						if (!lastID or lastID < 1) then
							ErrorNoHalt("[havensequipmentpane] Failed to create char panel row for character " .. charID .. "\n")
							return
						end

						local charPanel = ix.charPanel.CreatePanel(lastID)

						character:SetCharPanel(charPanel)
						charPanel:SetOwner(charID)
						charPanel:AddReceiver(client)
						hook.Run("PreCharPanelClientSync", client, character, charPanel)
						charPanel:Sync(client, true, function()
							hook.Run("CharPanelLoaded", character)
						end)
					end)
				insertQuery:Execute()
			end
		end)
	charPanelQuery:Execute()
end

function PLUGIN:PlayerLoadedCharacter(client, character, currentChar)
	-- Always allow a fresh load after travel reconnect / auto-load.
	if (character) then
		character.ixCharPanelLoading = false
		character.ixCharPanelLoadingStarted = nil
	end

	self:LoadCharPanelForCharacter(client, character)
end

function PLUGIN:OnCharacterDisconnect(client, character)
	if (character) then
		character.ixCharPanelLoading = false
		character.ixCharPanelLoadingStarted = nil
	end
end
