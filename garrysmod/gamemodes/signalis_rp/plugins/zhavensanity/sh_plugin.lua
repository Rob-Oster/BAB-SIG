
PLUGIN.name = "Haven's Sanity"
PLUGIN.author = "Haven"
PLUGIN.description = "Admin sanity effect toggles per character. Client effects live in `effects/` and load automatically after the sanity library."
PLUGIN.schema = "Any"

ix.lang.AddTable("english", {
	sanityMenuTitle = "Sanity: %s",
	sanityMenuSave = "Save",
	sanityMenuSaveSent = "Sending sanity changes for %s to the server…",
	sanityMenuSaveDone = "Sanity effects for %s were saved.",
	sanityMenuMaster = "All effects",
	sanityMenuUncategorized = "Uncategorized",
	sanityMenuNoEffects = "No sanity effects are registered.",
	sanityMenuPropLabel = "Sanity menu",
	Accessibility = "Accessibility",
	optStockViewmodelHands = "Use stock viewmodel hands?",
	optdStockViewmodelHands = "Skip the playermodel-as-hands viewmodel addon and use default c_arms instead. Fuck my stupid chud hands.",
	optRegularPhysgun = "Use regular Physics Gun?",
	optdRegularPhysgun = "Show the normal Physics Gun models and beam instead of the hand/telekinesis replacement. Fuck my stupid chud physgun.",
})

ix.option.Add("stockViewmodelHands", ix.type.bool, false, {
	category = "Accessibility"
})

ix.option.Add("regularPhysgun", ix.type.bool, false, {
	category = "Accessibility",
	bNetworked = true
})

--- Content-pack MagicPhysgun TranslateActivity calls ix.option.Get wrong on the
--- server (needs a player). Replace that hook from the schema so we don't need
--- another workshop push just to silence the error.
do
	local magicActs = {
		[ACT_MP_STAND_IDLE] = ACT_HL2MP_IDLE_MAGIC,
		[ACT_MP_WALK] = ACT_HL2MP_WALK_MAGIC,
		[ACT_MP_RUN] = ACT_HL2MP_RUN_MAGIC,
		[ACT_MP_CROUCH_IDLE] = ACT_HL2MP_IDLE_CROUCH_MAGIC,
		[ACT_MP_CROUCHWALK] = ACT_HL2MP_WALK_CROUCH_MAGIC,
		[ACT_MP_ATTACK_STAND_PRIMARYFIRE] = ACT_HL2MP_GESTURE_RANGE_ATTACK_MAGIC,
		[ACT_MP_RELOAD_STAND] = ACT_HL2MP_GESTURE_RELOAD_MAGIC,
		[ACT_MP_JUMP] = ACT_HL2MP_JUMP_MAGIC,
		[ACT_MP_SWIM] = ACT_HL2MP_SWIM_MAGIC,
	}

	local physguns = {
		["weapon_physgun"] = true,
		["weapon_physcannon"] = true,
	}

	local function wantRegularPhysgun(ply)
		if (CLIENT) then
			return ix.option.Get("regularPhysgun", false)
		end

		if (!IsValid(ply)) then
			return false
		end

		return ix.option.Get(ply, "regularPhysgun", false)
	end

	local function installMagicPhysgunActivityFix()
		hook.Remove("TranslateActivity", "MagicPhysgun")
		hook.Add("TranslateActivity", "HavenMagicPhysgun", function(ply, act)
			if (wantRegularPhysgun(ply)) then
				return
			end

			local wep = IsValid(ply) and ply:GetActiveWeapon() or NULL
			if (!IsValid(wep) or !physguns[wep:GetClass()]) then
				return
			end

			return magicActs[act]
		end)
	end

	hook.Add("InitializedPlugins", "HavenMagicPhysgunOptionFix", installMagicPhysgunActivityFix)
	timer.Simple(0, installMagicPhysgunActivityFix)
end

ix.lang.AddTable("german", {
	sanityMenuTitle = "Sanity: %s",
	sanityMenuSave = "Speichern",
	sanityMenuSaveSent = "Sanity-Änderungen für %s werden an den Server gesendet…",
	sanityMenuSaveDone = "Sanity-Effekte für %s wurden gespeichert.",
	sanityMenuMaster = "Alle Effekte",
	sanityMenuUncategorized = "Ohne Kategorie",
	sanityMenuNoEffects = "Keine Sanity-Effekte registriert.",
	sanityMenuPropLabel = "Sanity-Menü",
})

ix.char.RegisterVar("havenSanityEffects", {
	field = "havenSanityEffects",
	fieldType = ix.type.string,
	bNetworked = true,
	bNoDisplay = true,
	default = "",
})

ix.util.Include("libs/sh_sanity.lua")
ix.util.Include("sh_meta.lua")

-- BLACKWALL port: bootstrap creates BLACKWALL + convars first, then modules.
ix.util.Include("cl_blackwall.lua")
ix.util.Include("blackwall/cl_profiler.lua")
ix.util.Include("blackwall/cl_geometry.lua")
ix.util.Include("blackwall/cl_fx.lua")
ix.util.Include("blackwall/cl_audio.lua")
ix.util.Include("blackwall/cl_transition.lua")
ix.util.Include("blackwall/cl_renderer.lua")
ix.util.Include("blackwall/cl_settings.lua")
ix.util.Include("sv_blackwall.lua")

ix.util.IncludeDir(PLUGIN.folder .. "/effects", true)

ix.util.Include("sv_sanitymenu.lua")
ix.util.Include("cl_state.lua")
ix.util.Include("cl_sanitymenu.lua")

function PLUGIN:InitializedPlugins()
	--- Must register on the client too so Helix can list the command for autocomplete.
	ix.command.Add("SanityMenu", {
		description = "Open the admin sanity effects menu for a player (defaults to yourself).",
		adminOnly = true,
		alias = {"sanitymenu"},
		arguments = {bit.bor(ix.type.player, ix.type.optional)},
		OnRun = function(self, client, target)
			if (!SERVER) then
				return
			end

			target = target or client
			if (!IsValid(target) or !target:IsPlayer()) then
				return "Invalid player."
			end

			local char = target:GetCharacter()
			if (!char) then
				return "That player has no character loaded."
			end

			net.Start("ixSanityMenuOpen")
			net.WriteEntity(target)
			net.WriteString(char.GetHavenSanityEffects and char:GetHavenSanityEffects() or "")
			net.Send(client)
			return ""
		end,
	})

	ix.command.Add("ClearMySanity", {
		description = "Clear all sanity effects on your current character.",
		adminOnly = true,
		alias = {"clearmysanity", "clearsanity"},
		OnRun = function(self, client)
			if (!SERVER) then
				return
			end

			local char = client:GetCharacter()
			if (!char) then
				return "No character loaded."
			end

			if (char.SetHavenSanityEffects) then
				char:SetHavenSanityEffects("")
			elseif (char.SetSanityEffectSet) then
				char:SetSanityEffectSet({})
			else
				return "Sanity data unavailable."
			end

			return "Cleared all sanity effects on your character."
		end,
	})
end
