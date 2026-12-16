local PLUGIN = PLUGIN

PLUGIN.name = "Haven's RPG System"
PLUGIN.author = "Haven"
PLUGIN.description = "Starfinder 2e style RPG for ancestry and heritage, class and feats, levels, turn-based combat."

local folder = (PLUGIN.folder:gsub("\\", "/")) .. "/"
ix.haven = ix.haven or {}
ix.haven.rpg = ix.haven.rpg or {}
ix.haven.rpg.pluginFolder = folder

-- Bump this when a live patch should force loaded characters to rebuild their sheet.
-- On CharacterLoaded a stored haven_rpg_major_patch below this value forces a stats respec;
-- stats read as zero until the player finishes /respec.
-- Patch 2 is the SF2e overhaul: it wipes the old Haven point-buy sheet but keeps
-- languages, Helix identity, and bioresonance tier proficiencies.
PLUGIN.majorPatch = 4

-- Separate from stats. Languages almost never need a mass forced respec; leave this at 1.
PLUGIN.majorLanguagePatch = 1

-- Shared: commands must register on both realms for Helix chat autocomplete.
ix.util.Include(PLUGIN.folder .. "/sh_respec_cmd.lua")
ix.util.Include(PLUGIN.folder .. "/sh_sheet_cmd.lua")
ix.util.Include(PLUGIN.folder .. "/sh_combat_cmd.lua")
ix.util.Include(PLUGIN.folder .. "/sh_party_cmd.lua")
ix.util.Include(PLUGIN.folder .. "/sh_rest_cmd.lua")
ix.util.Include(PLUGIN.folder .. "/sh_cent_cmd.lua")
ix.util.Include(PLUGIN.folder .. "/sh_cent_speak.lua")
ix.util.Include(PLUGIN.folder .. "/sh_sf2e_admin_cmd.lua")
ix.util.Include(PLUGIN.folder .. "/sh_items_sf2e.lua")

-- Server.
if (SERVER) then
	-- Stools are not Helix tools/; clients need these before RegisterStools (farming pattern).
	AddCSLuaFile(folder .. "stools/sh_haven_cent.lua")
	AddCSLuaFile(folder .. "stools/sh_haven_combat.lua")
	AddCSLuaFile(folder .. "stools/sh_haven_cent_mover.lua")
	AddCSLuaFile(folder .. "stools/sh_haven_mass_insanity.lua")
end

ix.util.Include(PLUGIN.folder .. "/sv_respec.lua")
ix.util.Include(PLUGIN.folder .. "/sv_sheet.lua")
ix.util.Include(PLUGIN.folder .. "/sv_character_actions.lua")
ix.util.Include(PLUGIN.folder .. "/sv_combat.lua")
ix.util.Include(PLUGIN.folder .. "/sv_party.lua")
ix.util.Include(PLUGIN.folder .. "/sv_hotbar.lua")
ix.util.Include(PLUGIN.folder .. "/sv_cent_presets.lua")
ix.util.Include(PLUGIN.folder .. "/sv_cent_editor.lua")
ix.util.Include(PLUGIN.folder .. "/sv_cent_control.lua")
ix.util.Include(PLUGIN.folder .. "/sv_dying.lua")
ix.util.Include(PLUGIN.folder .. "/sv_rest.lua")

-- Client. cl_rpg_theme must load before anything that draws with `ix.haven.rpgUI`,
-- and cl_sf2e_theme before anything that draws with `ix.haven.sf2eUI`.
ix.util.Include(PLUGIN.folder .. "/cl_rpg_theme.lua")
ix.util.Include(PLUGIN.folder .. "/cl_sf2e_theme.lua")
ix.util.Include(PLUGIN.folder .. "/cl_respec.lua")
ix.util.Include(PLUGIN.folder .. "/cl_levelup.lua")
ix.util.Include(PLUGIN.folder .. "/cl_sf2e_sheet.lua")
ix.util.Include(PLUGIN.folder .. "/cl_sheet_admin.lua")
ix.util.Include(PLUGIN.folder .. "/cl_cover_prompt.lua")
	ix.util.Include(PLUGIN.folder .. "/cl_autofire_aim.lua")
	ix.util.Include(PLUGIN.folder .. "/cl_engage_aim.lua")
	ix.util.Include(PLUGIN.folder .. "/cl_gm_aoe.lua")
	ix.util.Include(PLUGIN.folder .. "/cl_combat_hud.lua")
ix.util.Include(PLUGIN.folder .. "/cl_hotbar.lua")
ix.util.Include(PLUGIN.folder .. "/cl_party.lua")
ix.util.Include(PLUGIN.folder .. "/cl_party_hud.lua")
ix.util.Include(PLUGIN.folder .. "/cl_party_ui.lua")
ix.util.Include(PLUGIN.folder .. "/cl_cent_control.lua")
ix.util.Include(PLUGIN.folder .. "/cl_cent_corpse.lua")
ix.util.Include(PLUGIN.folder .. "/cl_cent_cache.lua")
ix.util.Include(PLUGIN.folder .. "/cl_cent_editor.lua")
ix.util.Include(PLUGIN.folder .. "/cl_toolmenu.lua")
ix.util.Include(PLUGIN.folder .. "/cl_character_description_collapse.lua")
ix.util.Include(PLUGIN.folder .. "/cl_character_actions.lua")
ix.util.Include(PLUGIN.folder .. "/cl_haven_hud_bars.lua")
ix.util.Include(PLUGIN.folder .. "/cl_pac_character_overview.lua")

local rpg = ix.haven.rpg

--- Register ix.config entries once from `InitializedConfig`, never while sh_plugin.lua parses.
function PLUGIN:RegisterHavenRpgConfigs()
	if (self._havenRpgConfigsAdded) then
		return
	end

	self._havenRpgConfigsAdded = true

	local function add(key, value, description, data)
		data = data or {}
		data.category = "Haven RPG"

		ix.config.Add(key, value, description, nil, data)
	end

	-- Character tab section headers.
	add("havenRpgSectionAttribute", "Attributes", "Header on the YOU tab for the six SF2e attributes.")
	add("havenRpgSectionSkill", "Skills", "Header on the YOU tab for skills.")
	add("havenRpgSectionLore", "Lore", "Header on the YOU tab for lore specialties.")
	add("havenRpgSectionFeat", "Feats", "Header on the YOU tab for feats.")
	add("havenRpgSectionBioresonance", "Bioresonance", "Header on the YOU tab for bioresonance.")
	add("havenRpgSectionProficiency", "Proficiencies", "Header on the YOU tab for weapon and armor proficiency ranks.")

	-- Language respec pool (SF2e leaves languages on the old cost curve).
	add("havenRpgCreationPointsLanguage", 300, "Language pool points available in /respeclanguages.", {
		data = {min = 0, max = 5000}
	})

	-- Sheet rules.
	add("havenRpgAttributeCap", 7, "Highest attribute modifier reachable at level 20.", {
		data = {min = 1, max = 12, decimals = 0}
	})

	add("havenRpgBoostsPerTier", 4, "Attribute boosts at levels 5, 10, 15, and 20.", {
		data = {min = 0, max = 6, decimals = 0}
	})

	add("havenRpgFreeArchetypes", false, "If enabled, archetype/multiclass feats do not spend class feat slots (free archetype variant).")

	-- Combat.
	add("havenRpgCombatActionsPerTurn", 3, "Actions each combatant gets per turn.", {
		data = {min = 1, max = 6, decimals = 0}
	})

	add("havenRpgCombatXpOnLeave", true, "Leaving combat still awards the encounter's XP by default.")

	add("havenRpgCombatTacticalCam", true, "Allow the overhead tactical camera button during combat.")

	add("havenRpgAttackStartsCombat", true, "Raised left click aimed at a player/CENT starts SF2e combat (guns/fists/grenades; no shot/throw). Throwing a grenade that blasts a combatant also starts combat and refunds it.")

	add("havenRpgDefaultPlayerAllegiance", "L85 Crew", "Default player combat allegiance when a character has none set (also used for new sheets).")

	-- UI.
	add("havenRpgCharacterInfoTopMargin", 4, "Top margin for the Character tab panel. 0 hugs the top of the screen.", {
		data = {min = 0, max = 64}
	})

	add("havenRpgUiColorAttribute", Color(198, 160, 92), "Accent for attributes in the SF2e sheet.")
	add("havenRpgUiColorSkill", Color(122, 164, 196), "Accent for skills in the SF2e sheet.")
	add("havenRpgUiColorSubskill", Color(120, 150, 224), "Accent for lore rows in the SF2e sheet.")
	add("havenRpgUiColorLanguage", Color(92, 166, 230), "Accent for language rows.")
	add("havenRpgUiColorTrait", Color(170, 124, 216), "Accent for feat rows.")
	add("havenRpgUiColorBioresonance", Color(150, 36, 40), "Accent stripe for the Bioresonance header.")
	add("havenRpgUiColorBioresonanceBg", Color(78, 16, 20), "Background for the Bioresonance header bar.")
	add("havenRpgUiColorProficiency", Color(196, 152, 84), "Accent for proficiency rows.")
end

--- Registers /HavenRpgRoll* for every attribute, skill, lore, save, and Perception.
function PLUGIN:RegisterRollCommands()
	local function addRoll(cmdName, tier, key, label)
		ix.command.Add(cmdName, {
			description = "Roll d20 plus your " .. label .. " modifier.",
			OnRun = function(command, client)
				if (!IsValid(client)) then
					return
				end

				local character = client:GetCharacter()

				if (!character) then
					return "@charNoExist"
				end

				if (!rpg.IsSheetComplete(character)) then
					return "Build your character sheet with /respec first."
				end

				local modifier = rpg.ComputeRollModifier(character, tier, key)
				local roll, total = rpg.RollCheck(character, modifier)

				ix.chat.Send(client, "havenrpgroll", tostring(total), nil, nil, {
					mode = "additive",
					roll = roll,
					stat = modifier,
					total = total,
					sides = 20,
					traitLabel = label
				})
			end
		})
	end

	local function commandCase(id)
		return id:sub(1, 1):upper() .. id:sub(2)
	end

	for key, def in pairs(ix.attributes.list or {}) do
		addRoll("HavenRpgRollAttr" .. commandCase(key), "attribute", key, def.name or key)
	end

	for key, def in pairs(rpg.skills.list or {}) do
		addRoll("HavenRpgRollSkill" .. commandCase(key), "skill", key, def.name or key)
	end

	for key, def in pairs(rpg.lores.list or {}) do
		if (def.adminOnly and key != rpg.CUSTOM_LORE_ID) then
			continue
		end

		local label = def.name or key

		ix.command.Add("HavenRpgRollLore" .. commandCase(key), {
			description = "Roll d20 plus your " .. label .. " modifier.",
			OnRun = function(command, client)
				if (!IsValid(client)) then
					return
				end

				local character = client:GetCharacter()

				if (!character) then
					return "@charNoExist"
				end

				if (!rpg.IsSheetComplete(character)) then
					return "Build your character sheet with /respec first."
				end

				if (rpg.GetLoreRank(character, key) < rpg.RANK_TRAINED) then
					return "You are not trained in that lore."
				end

				local modifier = rpg.ComputeRollModifier(character, "lore", key)
				local roll, total = rpg.RollCheck(character, modifier)
				local resolved = rpg.ResolveLoreDef
					and rpg.ResolveLoreDef(key, character:GetData(rpg.DATA_CUSTOM_LORE))
					or def
				local traitLabel = (resolved and resolved.name) or label

				ix.chat.Send(client, "havenrpgroll", tostring(total), nil, nil, {
					mode = "additive",
					roll = roll,
					stat = modifier,
					total = total,
					sides = 20,
					traitLabel = traitLabel
				})
			end
		})
	end

	addRoll("HavenRpgRollPerception", "perception", "perception", "Perception")
	addRoll("HavenRpgRollSaveFort", "save", "fort", "Fortitude")
	addRoll("HavenRpgRollSaveRef", "save", "ref", "Reflex")
	addRoll("HavenRpgRollSaveWill", "save", "will", "Will")
end

function PLUGIN:OnLoaded()
	self:BootstrapRpgDefinitions()
end

if (CLIENT) then
	function PLUGIN:LoadFonts(font, genericFont)
		local sf2eUI = ix.haven and ix.haven.sf2eUI

		if (sf2eUI and sf2eUI.LoadFonts) then
			sf2eUI.LoadFonts(font, genericFont)
		end

		local bars = ix.haven and ix.haven.bars

		if (bars and bars.LoadFonts) then
			bars.LoadFonts(font, genericFont)
		end
	end

	--- Helix tooltips clip multi-line description labels, and ItemForge replaces the
	--- description row with template flavor text. Show SF stats as their own rows.
	function PLUGIN:PopulateItemTooltip(tooltip, item)
		if (!istable(item) or !rpg or !rpg.GetItemSfDescriptionLines) then
			return
		end

		if (item.uniqueID and ix.item and ix.item.list and ix.item.list[item.uniqueID] and rpg.EnsureItemSfFields) then
			rpg.EnsureItemSfFields(ix.item.list[item.uniqueID])
		end

		local lines = rpg.GetItemSfDescriptionLines(item)

		if (#lines == 0) then
			return
		end

		local anchor = tooltip:GetRow("forgeDescription")

		if (!IsValid(anchor)) then
			anchor = tooltip:GetRow("description")
		end

		if (!IsValid(anchor)) then
			anchor = tooltip:GetRow("quality")
		end

		if (!IsValid(anchor)) then
			anchor = tooltip:GetRow("name")
		end

		local anchorId = IsValid(anchor) and anchor.id or "name"
		local zBase = IsValid(anchor) and (anchor:GetZPos() + 50) or 500

		for i, line in ipairs(lines) do
			local row = tooltip:AddRowAfter(anchorId, "sf2eStat" .. i)

			if (!IsValid(row)) then
				row = tooltip:AddRow("sf2eStat" .. i)
			end

			if (IsValid(row)) then
				if (row.SetZPos) then
					row:SetZPos(zBase + i)
				end

				row:SetText(line)
				row:SetExpensiveShadow(1, color_black)
				row:SizeToContents()
				anchorId = "sf2eStat" .. i
			end
		end
	end
end

	--- Reload every SF2e definition folder. Safe to call repeatedly.
	--- `sf2eclasses` is deliberately not named `classes`: Helix auto-runs
	--- `ix.class.LoadFromDir(plugin/classes)` and would try to register these as Helix classes.
	--- Legacy `skills/`, `subskills/`, and `traits/` folders are leftover Haven point-buy
	--- data and are intentionally not loaded.
function PLUGIN:LoadRpgDefinitionFiles()
	ix.util.Include(self.folder .. "/libs/sh_proficiency_defs.lua", "shared")
	ix.util.Include(self.folder .. "/libs/sh_bioresonance.lua", "shared")
	ix.util.Include(self.folder .. "/libs/sh_spells.lua", "shared")

	local registries = {
		{"skills_sf2e", rpg.skills.list, "SKILL"},
		{"lores", rpg.lores.list, "LORE"},
		{"ancestries", rpg.ancestries.list, "ANCESTRY"},
		{"heritages", rpg.heritages.list, "HERITAGE"},
		{"backgrounds", rpg.backgrounds.list, "BACKGROUND"},
		{"sf2eclasses", rpg.classes.list, "CLASSDEF"},
		{"archetypes", rpg.archetypes.list, "ARCHETYPE"},
		{"actions", rpg.combatActions.list, "ACTION"},
		{"conditions", rpg.conditions.list, "CONDITION"},
		{"spells", rpg.spells.list, "SPELL"}
	}

	for _, entry in ipairs(registries) do
		table.Empty(entry[2])
	end

	table.Empty(rpg.feats.list)
	table.Empty(rpg.traits.list)
	table.Empty(rpg.subskills.list)

	for _, entry in ipairs(registries) do
		rpg.LoadFromDir(self.folder .. "/" .. entry[1], entry[2], entry[3])
	end

	rpg.LoadFeatsFromDir(self.folder .. "/feats")

	-- Artisan / Renown / Legend feats for every craft specialty (libs/sh_artisan_feats.lua).
	if (rpg.RegisterArtisanFeats) then
		rpg.RegisterArtisanFeats(self.uniqueID)
	end

	-- Optional per-file item trait overrides / additions (libs/sh_item_traits.lua seeds the catalog).
	if (file.IsDir(self.folder .. "/item_traits", "LUA")) then
		rpg.itemTraits = rpg.itemTraits or {list = {}}
		rpg.itemTraits.list = rpg.itemTraits.list or {}
		rpg.LoadFromDir(self.folder .. "/item_traits", rpg.itemTraits.list, "ITEMTRAIT")
	end

	if (rpg.RegisterLegacySf2eAliases) then
		rpg.RegisterLegacySf2eAliases()
	end

	-- Bioresonance tier powers register as traits so the existing tier gating keeps working.
	ix.util.Include(self.folder .. "/libs/sh_bioresonance_traits.lua", "shared")
	rpg.LoadFromDir(self.folder .. "/langdefs", rpg.languages.list, "LANG")

	if (rpg.RegisterSf2eItemforgeQualities) then
		rpg.RegisterSf2eItemforgeQualities()
	end
end

function PLUGIN:RegisterRpgHooksAndCommandsOnce()
	if (!self._havenRpgIxLangHooked) then
		self._havenRpgIxLangHooked = true

		--- Haven's Languages registers `ix.languages` on InitializedPlugins;
		--- priority 100 runs after it regardless of plugin load order.
		hook.Add("InitializedPlugins", "havenRpgLanguagesFrom1havenslanguages", function()
			rpg.RefreshLanguageListFromHavensLanguages()
		end, 100)
	end

	if (!self._havenRpgRollCommandsRegistered) then
		self._havenRpgRollCommandsRegistered = true
		self:RegisterRollCommands()
	end

	if (self.RegisterRpgRespecCommands) then
		self:RegisterRpgRespecCommands()
	end

	if (self.RegisterSf2eSheetCommands) then
		self:RegisterSf2eSheetCommands()
	end
end

--- Helix runs `OnLoaded` after each plugin's sh_plugin.lua; it never calls `PLUGIN:Initialize`.
function PLUGIN:BootstrapRpgDefinitions()
	if (!rpg or !rpg.LoadFromDir) then
		ErrorNoHalt("[havensrpgsystem] Skipping RPG bootstrap; loader is not ready.\n")
		return
	end

	rpg.combatActions = rpg.combatActions or {list = {}}
	rpg.combatActions.list = rpg.combatActions.list or {}

	self:LoadRpgDefinitionFiles()
	self:RegisterRpgHooksAndCommandsOnce()
	hook.Run("HavenRpgRegisterDefaultActions")
end

function PLUGIN:InitializedConfig()
	if (self._havenRpgFullyInitialized) then
		return
	end

	self._havenRpgFullyInitialized = true
	self:RegisterHavenRpgConfigs()
	self:BootstrapRpgDefinitions()
end

function PLUGIN:InitializedChatClasses()
	ix.chat.Register("havenrpgroll", {
		format = "** %s rolls (SF2e).",
		color = Color(178, 146, 96),
		CanHear = ix.config.Get("chatRange", 280),
		deadCanChat = true,
		OnChatAdd = function(self, speaker, text, bAnonymous, data)
			data = data or {}

			-- Combat narrative (damage, turns, dying, actions) — same channel as checks.
			if ((data.mode or "") == "notice") then
				if (isstring(text) and text != "") then
					chat.AddText(self.color, text)
				end

				return
			end

			if (!IsValid(speaker)) then
				return
			end

			local label = data.traitLabel or "check"

			if ((data.mode or "additive") == "check") then
				local degree = math.Clamp(math.floor(tonumber(data.degree) or 2), 0, 3)
				local outcome = (rpg.DEGREE_NAMES and rpg.DEGREE_NAMES[degree]) or "Success"
				local outcomeColor = (rpg.DEGREE_COLORS and rpg.DEGREE_COLORS[degree]) or self.color
				local total = tonumber(data.total) or tonumber(text) or 0

				chat.AddText(self.color, L("havenRpgRollCheck", speaker:Name(), total, label),
					outcomeColor, outcome)

				return
			end

			if ((data.mode or "additive") == "rollunder") then
				local outcome = data.success and L("havenRpgRollSuccess") or L("havenRpgRollFailure")

				chat.AddText(self.color, L("havenRpgRollUnder", speaker:Name(), label,
					data.sides or 100, data.roll or 0, data.target or 0, outcome))

				return
			end

			chat.AddText(self.color, L("havenRpgRollChat", speaker:Name(), label,
				data.sides or 20, data.roll or 0, data.stat or 0, data.total or tonumber(text) or 0))
		end
	})
end

function PLUGIN:OnCharacterCreated(client, character)
	if (!SERVER or !character) then
		return
	end

	-- SF2e uses vanilla Helix creation only. The sheet is built in /respec.
	rpg.WipeRpgSheetKeepLangAndBio(character)

	character:SetData(rpg.DATA_FORCE_RESPEC, true)
	character:SetData(rpg.DATA_SHEET_COMPLETE, false)
	character:SetData(rpg.DATA_ALLEGIANCE, rpg.GetDefaultPlayerAllegiance and rpg.GetDefaultPlayerAllegiance() or rpg.DEFAULT_ALLEGIANCE_PLAYER)
	character:SetData(rpg.DATA_HERO_POINTS, 1)

	-- Some Helix classes grant a bioresonance tier outright.
	local classTable = ix.class.GetClass(rpg.GetHelixClassId(character))

	if (classTable and isstring(classTable.defaultBioresonance) and classTable.defaultBioresonance != "") then
		rpg.SetProficiency(character, classTable.defaultBioresonance, true)
	end

	rpg.StampCharacterMajorPatch(character)

	local maxStamina = rpg.ClassStaminaMaximum(character)
	character:SetData("stamina", maxStamina)

	if (IsValid(client)) then
		client:SetLocalVar("stm", maxStamina)
		rpg.RefreshPhysicalStats(character)
	end

	character:Save(function()
		if (IsValid(client)) then
			character:Sync(client)
		end
	end)
end

function PLUGIN:CharacterLoaded(character)
	if (!SERVER or !character) then
		return
	end

	rpg.ApplyMajorPatchOnLoad(character)
	rpg.ApplyMajorLanguagePatchOnLoad(character)

	-- Convert legacy pool-grant / overspend into per-language admin floors.
	if (rpg.MigrateLanguagePoolGrantToAdminFloors) then
		rpg.MigrateLanguagePoolGrantToAdminFloors(character)
	end

	if (rpg.IsSheetComplete(character)) then
		rpg.RefreshPhysicalStats(character)
	end
end

function PLUGIN:PostPlayerLoadout(client)
	if (!SERVER or !IsValid(client)) then
		return
	end

	-- Deferred: Helix sets health/speed during loadout, so re-apply on the next frame.
	timer.Simple(0, function()
		if (!IsValid(client)) then
			return
		end

		local character = client:GetCharacter()

		if (character) then
			rpg.RefreshPhysicalStats(character)

			-- Restore persisted HP once per login (not on respawns).
			if (!character._sf2eHpRestored) then
				character._sf2eHpRestored = true

				local stored = tonumber(character:GetData(rpg.DATA_HEALTH))

				if (stored and stored > 0
					and !client:GetNWBool("ixSf2eKnockedOut", false)
					and !client:GetNWBool("ixSf2eDeathChoice", false)
					and (tonumber(character:GetData(rpg.DATA_DYING, 0)) or 0) <= 0) then
					timer.Simple(0.2, function()
						if (!IsValid(client) or client:GetCharacter() != character or !client:Alive()) then
							return
						end

						local maxHp = rpg.GetMaxHitPoints and rpg.GetMaxHitPoints(character) or client:GetMaxHealth()

						client:SetHealth(math.Clamp(math.floor(stored), 1, math.max(1, maxHp)))
					end)
				end
			end
		end
	end)
end

if (SERVER) then
	-- Persist current HP on character data so it survives relogs. Writes are
	-- in-memory until Helix saves the character; only changed values are set.
	local lastSavedHp = {}

	timer.Create("ixSf2eHealthPersist", 5, 0, function()
		for _, ply in ipairs(player.GetAll()) do
			local character = ply:GetCharacter()

			if (character and character.SetData and ply:Alive()) then
				local hp = math.floor(ply:Health())

				if (hp > 0 and hp != lastSavedHp[ply]) then
					lastSavedHp[ply] = hp
					character:SetData(rpg.DATA_HEALTH, hp)
				end
			end
		end
	end)

	hook.Add("PlayerDisconnected", "ixSf2eHealthPersistSave", function(ply)
		lastSavedHp[ply] = nil
		local character = ply:GetCharacter()

		if (character and character.SetData and ply:Alive()) then
			character:SetData(rpg.DATA_HEALTH, math.floor(ply:Health()))
		end
	end)
end

--- Fired by /respec, admin edits, and level-ups so derived stats re-resolve.
function PLUGIN:HavenRpgSheetUpdated(client, character)
	if (SERVER and character) then
		rpg.RefreshPhysicalStats(character)
	end

	if (CLIENT and ix.weight and ix.weight.RefreshOpenInventoryBar) then
		ix.weight.RefreshOpenInventoryBar()
	end
end

function PLUGIN:PlayerLoadedCharacter(client, character)
	if (!SERVER or !IsValid(client) or !character) then
		return
	end

	timer.Simple(0.35, function()
		if (!IsValid(client) or client:GetCharacter() != character) then
			return
		end

		local maxStamina = rpg.ClassStaminaMaximum(character)
		local stored = tonumber(character:GetData("stamina"))

		if (stored == nil or stored <= 0) then
			stored = maxStamina
			character:SetData("stamina", stored)
		end

		client:SetLocalVar("stm", math.Clamp(stored, 0, maxStamina))
		rpg.ApplyMovementSpeeds(client, character)

		if (rpg.IsForceRespec(character)) then
			client:Notify(L("havenRpgRespecForcedNotify", client))
		end

		if (rpg.IsForceRespecLanguages(character)) then
			client:Notify(L("havenRpgRespecForcedLangNotify", client))
		end

		rpg.NotifyRespecState(character)

		if (rpg.combat and rpg.combat.RejoinPlayer) then
			rpg.combat.RejoinPlayer(client, character)
		end
	end)
end

function PLUGIN:AdjustStaminaOffset(client, offset)
	return rpg.AdjustStaminaOffset(client, offset)
end

function PLUGIN:PlayerStaminaGained(client)
	if (SERVER and IsValid(client)) then
		rpg.RefreshMovementSpeeds(client)
	end
end

function PLUGIN:PlayerStaminaLost(client)
	if (SERVER and IsValid(client)) then
		rpg.RefreshMovementSpeeds(client)
	end
end

-- Map CENTs: full sheet, HP, cosmetics, actions, recognition ids.
function PLUGIN:SaveData()
	if (!SERVER or !rpg.SerializeMapCents) then
		return
	end

	self:SetData(rpg.SerializeMapCents())
end

function PLUGIN:LoadData()
	if (!SERVER or !rpg.LoadMapCents) then
		return
	end

	rpg.LoadMapCents(self:GetData() or {})
end

-- Stools (CENT / Combat / Controller) — same pattern as Haven's Farming growingzone.
function PLUGIN:InitializedPlugins()
	if (CLIENT) then
		timer.Simple(0, function()
			RunConsoleCommand("spawnmenu_reload")
		end)
	end

	timer.Simple(0, function()
		if (rpg.RegisterStools) then
			rpg.RegisterStools()
		end
	end)
end