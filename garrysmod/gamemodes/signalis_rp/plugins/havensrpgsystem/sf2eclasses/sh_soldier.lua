CLASSDEF.name = "Soldier"
CLASSDEF.description = "The warriors and fighters of our time."
CLASSDEF.hpPerLevel = 10
CLASSDEF.keyAttribute = "str"
CLASSDEF.saves = {fort = 2, ref = 1, will = 1}
CLASSDEF.perception = 1
CLASSDEF.skills = {"athletics", "intimidation"}
CLASSDEF.skillCount = 3
CLASSDEF.weapons = {unarmed = 1, simple = 1, martial = 2, advanced = 0}
CLASSDEF.armor = {unarmored = 1, light = 1, medium = 1, heavy = 2}
CLASSDEF.requiresBioresonance = false
CLASSDEF.sf2eId = "soldier"
CLASSDEF.subclasses = {
	{id = "close_quarters", name = "Fighter", keyAttribute = "str", description = "You fight up close, where you can see the whites of your enemy's eyes. It's messy, it's bloody, and it's brutal... but you're good at it."},
	{id = "gunner", name = "Gunner", keyAttribute = "dex", description = "A gun is the greatest equalizer. Big or small, you can put holes in a threat long before it's a serious one."},
	{id = "armored", name = "Juggernaut", keyAttribute = "con", description = "Breacher. Juggernaut. Your comrades shall rely on your bravery to bring victory."}
}
CLASSDEF.features = {
	{level = 1, name = "Primary Target", description = "The first creature you Strike each combat is your Primary Target: that Strike deals an extra 1d6 precision damage."},
	{level = 1, name = "Fighting Style", description = "Pick a subclass."},
	{level = 3, name = "Ruthless Opening", description = "Enemies adjacent to you are off-guard against the next ally Strike before the start of your next turn if you hit them this turn."},
	{level = 5, name = "Bulwark", description = "You gain expert proficiency in Fortitude, and you treat success on Fortitude saves against knockback as a critical success."},
	{level = 7, name = "Protected", description = "You become expert in the armor categories you are trained in."},
	{level = 9, name = "Protektor", description = "Allies within 15 feet (3 meters) to you gain a +1 circumstance bonus to AC while you have not Stridden this turn."},
	{level = 11, name = "Vital Target", description = "Extra precision on your Primary Target increases to 2d6."},
	{level = 13, name = "Juggernaut", description = "You become master in medium or heavy armor if you are expert in it."},
	{level = 17, name = "Hitokiri", description = "You become legendary in one save, and Primary Target extra precision becomes 3d6."},
	{level = 19, name = "Unbroken", description = "Once per day when you would drop to 0 HP, you remain at 1 HP until the end of your next turn. Nothing can lower your health until this effect fades."}
}
