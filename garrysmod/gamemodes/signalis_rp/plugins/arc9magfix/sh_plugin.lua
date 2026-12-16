--[[
	Helix + ARC9 magazine sync

	Copy this folder to: gamemodes/<schema>/plugins/arc9magfix/

	- Re-applies Helix item ammo to clip + ARC9 loaded-round state after ARC9 Deploy()
	  (e.g. AutoReload / RestoreClip running before Hook_Deploy).
	- After deploy / equip, staggers extra syncs: ARC9 draw/ready anims can RestoreClip after
	  Hook_Deploy, and Initialize's InitialDefaultClip GiveAmmo runs at ~0.4s.
	- Disables AutoReload for Helix-linked guns so draw does not pull free rounds from reserve.
	- Sets ForceDefaultAmmo = 0 so InitialDefaultClip cannot grant free reserve on Give.
	- Persists mag to the Helix item when the player switches active weapon (SetupMove), so
	  load → swap away → swap back does not re-sync from stale item ammo (Helix only saves on unequip).
	- During a short post-equip grace, refuse to inflate item ammo from a transient free-filled mag.
	- Does not wipe legitimate engine reserve (itemforge Load → GiveAmmo still works for reloads).
	- Snapshots reserve before Deploy/RestoreClip and restores if ARC9 drained it while Helix
	  reset Clip1 from item ammo (mag stays; reserve must not vanish).
	- Wraps weapon drop: after Helix saves Clip1 and strips, reapplies ARC9 loaded count
	  when it differs (same idea as OnUnequipWeapon).
]]

local PLUGIN = PLUGIN

PLUGIN.name = "ARC9 Helix Mag Sync"
PLUGIN.author = "schema"
PLUGIN.description = "Syncs Helix weapon item ammo to ARC9 clip/loaded rounds; blocks free default/autoreload fill."

ix.util.Include("sv_plugin.lua", "server")
