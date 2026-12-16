CLASSDEF.name = "Operative"
CLASSDEF.description = "Spies, thieves, and other folks of our time that prefer to fight with brains and speed over brawn."
CLASSDEF.hpPerLevel = 8
CLASSDEF.keyAttribute = "dex"
CLASSDEF.saves = {fort = 1, ref = 2, will = 1}
CLASSDEF.perception = 2
CLASSDEF.skills = {"acrobatics", "stealth", "thievery"}
CLASSDEF.skillCount = 4
CLASSDEF.weapons = {unarmed = 1, simple = 1, martial = 2, advanced = 0}
CLASSDEF.armor = {unarmored = 1, light = 1, medium = 0, heavy = 0}
CLASSDEF.requiresBioresonance = false
CLASSDEF.sf2eId = "operative"
CLASSDEF.subclasses = {
	{id = "infiltrator", name = "Infiltrator", description = "You're good at breaking things and getting away with it. No password is safe."},
	{id = "sharpshooter", name = "Sharpshooter", description = "Only someone like you could shoot the wings off a fly from a thousand meters away."},
	{id = "ghost", name = "Ghost", description = "Folk like you are good at striking from the shadows and staying unseen while doing it. The Rotkartells would pay good money for you."}
}
CLASSDEF.features = {
	{level = 1, name = "Aim", description = "You can spend 1 action to Aim, adding your level as a circumstance bonus to your next Strike this turn and treating enemy cover as one step worse."},
	{level = 1, name = "Specialized Operator", description = "Select your specialty as an Operative."},
	{level = 3, name = "Exploit Vulnerability", description = "After you Seek a creature, your next Strike against it this encounter deals extra 1d6 precision."},
	{level = 5, name = "Evasive", description = "You become expert in Reflex. Treat a success on Reflex saves as a critical success."},
	{level = 7, name = "Debilitating Strike", description = "When you hit a creature you have Aimed at, it is clumsy 1 or enfeebled 1 until the start of your next turn. You choose which."},
	{level = 9, name = "Element of Surprise", description = "If you were hidden at the start of your turn, your first Stride does not trigger reactions."},
	{level = 11, name = "Crippling Vulnerability", description = "Exploit Vulnerability extra precision becomes 2d6."},
	{level = 13, name = "Master Reflexes", description = "You become master in Reflex and Perception."},
	{level = 17, name = "Legendary Operative", description = "You become legendary in Stealth or Perception, and Exploit extra precision becomes 3d6."},
	{level = 19, name = "Slip Away", description = "Once per day you can become undetectable for your next three turns without a check."}
}
