--[[
================================================================================
  Haven's Thermodynamics — item properties reference
================================================================================
  Set these fields on any item definition. You do NOT need ITEM.base =
  "base_thermo_container" if you set ITEM.isThermoContainer = true and provide
  the required fields below; behavior (pour, consume, fill bar, tooltips) is
  applied automatically when plugins finish loading.

  REQUIRED when isThermoContainer = true
  --------------------------------------------------------------------------------
  isThermoContainer   (boolean)  Master switch. When true, this item participates
                                 in the thermo system (pour, fill bar, etc.).
                                 Requires fluidCapacity > 0.

  fluidCapacity       (number)   Maximum contents in liters (liquids/gases) or
                                 liter-equivalent volume for granules. A 1 kg bag
                                 of rice uses ~1.18 L if rice weighs 0.85 kg/L.

  OPTIONAL — storage & contents
  --------------------------------------------------------------------------------
  canStore            (table)    Phase/substance whitelist, e.g.
                                 {"Liquid", "purified_water"}, {"Granule"}, or {"Volatile"}.
                                 nil = allow any phase the item can hold.
                                 Empty table {} = hold nothing.

  currentlyStored     (string)   Default substance id when auto-filling (spawn/
                                 craft). Does not pre-fill unless a fill rule runs.
                                 Use with currentVolume = 0 for empty default.

  currentVolume       (number)   Default stored liters on the definition. Runtime
                                 uses item data only; keep 0 for empty spawns.

  defaultSubstance    (string)   Alias for currentlyStored in spawn-fill logic.

  OPTIONAL — pressure (gases / sealed vessels)
  --------------------------------------------------------------------------------
  isPressurized       (boolean)  Track pressure data; enables venting in sim tick.
  maxPressure         (number)   Ceiling in atm before venting (default 1).
  depressureRate      (number)   atm per second leaked when above 1 atm.
  pressure            (number)   Initial pressure stored in item data.

  OPTIONAL — player consume (drink / eat / inhale from contents)
  --------------------------------------------------------------------------------
  canThermoConsume    (boolean)  Show "Consume" when contents support an action.
  allowedActions      (table)    Subset of actions, e.g. {"drink"} or {"eat"}.
                                 nil = allow all actions the substance supports.

  thermoConsumeRate   (number)   Liters per use for any stored substance (global).
  thermoConsumeRates  (table)    Per-substance overrides, keyed by substance id
                                 (wins over thermoConsumeRate). Example:
                                 { purified_water = 0.2 }  -- 200 ml per drink.

  thermoDrinkSound    (string)   Optional. Plays on "Drink" instead of the stored
                                 substance's drinkSound (e.g. "food_drink_thermos.wav").
  thermoDrinkSoundVolume (number) Optional volume percent 0–100 (default 65).
  thermoDrinkSoundRadius (number) Optional audible range in units (default 200).

  OPTIONAL — pour & UI
  --------------------------------------------------------------------------------
  canPourOut          (boolean)  Allow "Pour Out" action (default true). Set false
                                 for sealed containers.

  OPTIONAL — automatic fill on creation
  --------------------------------------------------------------------------------
  thermoDefaultFullOnPrivilegedSpawn  (boolean)  When true, admin spawn menu,
                                 /CharGiveItem, ContFill, etc. fill to capacity
                                 with currentlyStored / defaultSubstance.

  thermoDefaultFullOnCraft (boolean)  When true, ixcraft recipe results fill to
                                 capacity. Defaults false; does not affect
                                 privileged spawn.

  WEIGHT
  --------------------------------------------------------------------------------
  weight              (number)   Empty container mass (kg). Total weight adds
                                 stored substance mass (liters × weightPerLiter).

  SUBSTANCE DATA (libs/sh_substances.lua — not on items)
  --------------------------------------------------------------------------------
  Register substances with phase, color, consumeRate, thermoNeeds (hunger/thirst),
  actions, drinkSound, drinkSoundVolume, drinkSoundRadius, etc. Items only reference
  substance ids in currentlyStored and canStore.

  WATER SOURCE STATIONS (ixcraft stations with provides = "water_source")
  --------------------------------------------------------------------------------
  drinkSound          (string)   Sip-from-tap sound (before substance fallback).
  drinkSoundVolume    (number)   Sip volume percent 0–100 (default 65).
  drinkSoundRadius    (number)   Sip audible range in units (default 200).

  IXCRAFT (recipes — not on items)
  --------------------------------------------------------------------------------
  requirementsMustBeEmpty   (recipe)  Map of uniqueID → true, or true for all
                                 requirements. Container must have zero fluid/
                                 granule volume and (for bags) empty sub-inv.

================================================================================
]]

-- This file is documentation-only; logic lives in sh_container_item.lua.
