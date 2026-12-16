local PLUGIN = PLUGIN

PLUGIN.name = "Haven's Handbook"
PLUGIN.author = "Haven"
PLUGIN.description = "Standalone searchable help handbook. Any schema or plugin can register articles; includes taste-menu style UI presets."

ix.handbook = ix.handbook or {}
ix.handbook._queue = ix.handbook._queue or {}
ix.handbook.list = ix.handbook.list or {}
ix.handbook.categories = ix.handbook.categories or {}

ix.util.Include("libs/sh_00_api.lua", "shared")
ix.util.Include("libs/sh_ui_presets.lua", "client")
ix.util.Include("cl_ui.lua", "client")
ix.util.Include("cl_help.lua", "client")
ix.util.Include("cl_article_cache.lua", "client")
ix.util.Include("sv_article_sync.lua", "server")

-- Built-in article packs (shared; registration is realm-agnostic).
ix.util.Include("articles/sh_hsf2e_01_intro.lua", "shared")
ix.util.Include("articles/sh_hsf2e_02_sheet.lua", "shared")
ix.util.Include("articles/sh_hsf2e_03_ancestry.lua", "shared")
ix.util.Include("articles/sh_hsf2e_04_classes.lua", "shared")
ix.util.Include("articles/sh_hsf2e_05_attributes.lua", "shared")
ix.util.Include("articles/sh_hsf2e_06_skills.lua", "shared")
ix.util.Include("articles/sh_hsf2e_07_feats.lua", "shared")
ix.util.Include("articles/sh_hsf2e_08_multiclass.lua", "shared")
ix.util.Include("articles/sh_hsf2e_09_leveling.lua", "shared")
ix.util.Include("articles/sh_hsf2e_10_combat.lua", "shared")
ix.util.Include("articles/sh_hsf2e_11_cents.lua", "shared")
ix.util.Include("articles/sh_hsf2e_12_items.lua", "shared")
ix.util.Include("articles/sh_hsf2e_13_commands.lua", "shared")

-- Player Core rules: server-authoritative bodies (chunked to clients via cache sync).
-- Do not AddCSLuaFile these — bodies are large and delivered via hashed DATA cache.
if (SERVER) then
	local dir = (PLUGIN.folder or "signalis_rp/plugins/havenshandbook") .. "/articles/player_core"
	local list = file.Find(dir .. "/sh_*.lua", "LUA") or {}

	table.sort(list)

	for _, v in ipairs(list) do
		ix.util.Include(dir .. "/" .. v, "server")
	end
end

-- Optional bridges for other plugins' legacy article tables.
ix.util.Include("bridges/sh_craftcooking.lua", "shared")

function PLUGIN:OnLoaded()
	ix.handbook.plugin = self
	ix.handbook.FlushQueue()
end

function PLUGIN:InitializedPlugins()
	ix.handbook.FlushQueue()

	if (ix.handbook.BridgeCraftCooking) then
		ix.handbook.BridgeCraftCooking()
	end
end
