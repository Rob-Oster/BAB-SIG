FEAT.name = "Eyes of the Scavenger"
FEAT.description = "Rolling a critical success while scavenging will roll the loot table twice, potentially doubling gains, and trigger the Talented Scav extra item effect on a normal success instead of a critical success."
FEAT.kind = "skill"
FEAT.level = 10
FEAT.prereqs = {"talented_scav", {skill = "crafting", rank = 2}}
FEAT.traits = {"skill", "crafting"}
FEAT.scavengeCritDoubleLoot = true
FEAT.scavengeSuccessExtraItem = true
