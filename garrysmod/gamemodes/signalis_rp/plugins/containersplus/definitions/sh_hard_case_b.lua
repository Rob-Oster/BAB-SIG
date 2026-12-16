local LOCKER_MODEL = "models/kali/props/cases/hard case b.mdl"

if SERVER then
    util.PrecacheModel(LOCKER_MODEL)
end

ix.contplus.RegisterLockerDef("hard_case_b", {
    model = LOCKER_MODEL,
    name = "Equipment Locker",
    description = "A compartmentalized drawer designed for an individual soldier to store their kit securely and accessibly.",
    displayPrefix = "Equipment Locker",
    defaultSuffix = "Unassigned",
    lid = {
        group = "Lid",
        states = {latched = 0, unlatched = 1, removed = 3},
    },
    drawers = {
        top_left = {
            label = "Top Left Drawer",
            group = "Top Left Drawer",
            states = {closed = 0, open = 1, empty = 2},
            width = 2,
            height = 2,
        },
        top_right = {
            label = "Top Right Drawer",
            group = "Top Right Drawer",
            states = {closed = 0, open = 1, empty = 2},
            width = 2,
            height = 4,
        },
        mid_left = {
            label = "Mid Left Drawer",
            group = "Mid Left Drawer",
            states = {closed = 0, open = 1, empty = 2},
            width = 3,
            height = 2,
        },
        mid_right = {
            label = "Mid Right Drawer",
            group = "Mid Right Drawer",
            states = {closed = 0, open = 1, empty = 2},
            width = 4,
            height = 4,
        },
        bottom = {
            label = "Bottom Drawer",
            group = "Bottom Drawer",
            states = {closed = 0, open = 1, empty = 2},
            width = 6,
            height = 3,
        },
    },
    canisters = {
        slot_a = {
            label = "Ammo Canister A",
            maxIndividual = 500,
            allowedTypes = {"762x51mm", "556x45mm", "9x19mm"},
        },
        slot_b = {
            label = "Ammo Canister B",
            maxIndividual = nil,
            allowedTypes = {},
        },
    },
    maxCanisterTotal = 2000,
    pickupToggles = {
        handles = {
            enabled = true,
            useBodygroup = true,
            group = "Handles",
            states = {stowed = 0, deployed = 1},
            labels = {deploy = "Deploy Handles", stow = "Stow Handles"},
            controlsPickup = true,
            defaultDeployed = false,
        },
    },
})
