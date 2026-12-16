--[[
	ix.container.Register(model, {
		name = "Crate",
		description = "A simple wooden create.",
		width = 4,
		height = 4,
		locksound = "",
		opensound = ""
	})
]]--

ix.container.Register("models/plasticbox/plasticbox.mdl", {
	name = "Crate",
	description = "A simple plastic crate.",
	width = 4,
	height = 4,
})

ix.container.Register("models/shelving 1x2/shelving 1x2.mdl", {
	name = "Shipment Pallet",
	description = "A stack of ratchet strapped shipment crates.",
	width = 4,
	height = 4,
})

ix.container.Register("models/shelving 1x3/shelving 1x3.mdl", {
	name = "Shipment Pallet",
	description = "A stack of ratchet strapped shipment crates.",
	width = 4,
	height = 6,
})

ix.container.Register("models/shelving 1x4/shelving 1x4.mdl", {
	name = "Shipment Pallet",
	description = "A stack of ratchet strapped shipment crates.",
	width = 4,
	height = 8,
})

ix.container.Register("models/shelving 2x2/shelving 2x2.mdl", {
	name = "Shipment Pallet",
	description = "A stack of ratchet strapped shipment crates.",
	width = 8,
	height = 4,
})

ix.container.Register("models/shelving 2x3/shelving 2x3.mdl", {
	name = "Shipment Pallet",
	description = "A stack of ratchet strapped shipment crates.",
	width = 8,
	height = 6,
})

ix.container.Register("models/shelving 2x4/shelving 2x4.mdl", {
	name = "Shipment Pallet",
	description = "A stack of ratchet strapped shipment crates.",
	width = 8,
	height = 8,
})

ix.container.Register("models/tool cabinet b/tool cabinet b.mdl", {
	name = "Metal Cabinet",
	description = "A blue metal cabinet.",
	width = 5,
	height = 7,
})

ix.container.Register("models/tool cabinet be/tool cabinet be.mdl", {
	name = "Metal Cabinet",
	description = "A blue metal cabinet.",
	width = 5,
	height = 7,
})

ix.container.Register("models/tool cabinet ae/tool cabinet ae.mdl", {
	name = "Metal Cabinet",
	description = "A blue metal cabinet.",
	width = 5,
	height = 7,
})

ix.container.Register("models/tool cabinet a/tool cabinet a.mdl", {
	name = "Metal Cabinet",
	description = "A blue metal cabinet.",
	width = 5,
	height = 7,
})

ix.container.Register("models/office/sig_rack/sig_rack.mdl", {
	name = "Metal Shelf",
	description = "A metal shelf for storing boxes.",
	width = 4,
	height = 6,
})

ix.container.Register("models/shelf_standing_boxes/shelf_standing_boxes.mdl", {
	name = "Metal Shelf",
	description = "A metal shelf for storing boxes.",
	width = 4,
	height = 6,
})

ix.container.Register("models/sig_rack/sig_rack.mdl", {
	name = "Metal Shelf",
	description = "A metal shelf for storing boxes.",
	width = 4,
	height = 6,
})

ix.container.Register("models/cabinet/cabinet.mdl", {
	name = "Medical Cabinet",
	description = "A metal medical cabinet on wheels.",
	width = 3,
	height = 4
})

ix.container.Register("models/sig_medhting/sig_medhting.mdl", {
	name = "Medical Cabinet",
	description = "A metal medical cabinet on wheels.",
	width = 3,
	height = 5
})

ix.container.Register("models/sig_medcabwall/sig_medcabwall.mdl", {
	name = "Medical Wall Cabinet",
	description = "A metal medical wall cabinet.",
	width = 3,
	height = 4
})

ix.container.Register("models/signalis/furniture/sig_firstaidcabinet.mdl", {
	name = "Medical Wall Cabinet",
	description = "A metal medical wall cabinet.",
	width = 3,
	height = 3
})

ix.container.Register("models/signalis/furniture/sig_firstaidcabinet1.mdl", {
	name = "Medical Wall Cabinet",
	description = "A metal medical wall cabinet.",
	width = 3,
	height = 3
})

ix.container.Register("models/signalis/furniture/sig_filingcabinet.mdl", {
	name = "File Cabinet",
	description = "A metal filing cabinet.",
	width = 3,
	height = 5
})

ix.container.Register("models/carto_cabinet/carto_cabinet.mdl", {
	name = "File Cabinet",
	description = "A metal filing cabinet.",
	width = 3,
	height = 5
})

ix.container.Register("models/sig_filecab/sig_filecab.mdl", {
	name = "File Cabinet",
	description = "A metal filing cabinet.",
	width = 3,
	height = 6,
})

ix.container.Register("models/props/signalis_props_largefilecab/signalis_props_largefilecab.mdl", {
	name = "File Cabinets",
	description = "Metal filing cabinets.",
	width = 9,
	height = 6
})

ix.container.Register("models/sig_fridgers/sig_fridgers.mdl", {
	name = "Refrigerator",
	description = "A metal box for keeping food in.",
	width = 3,
	height = 4,
})

ix.container.Register("models/det_kitchen_tall_freeze/det_kitchen_tall_freeze.mdl", {
	name = "Large Refrigerator",
	description = "A large metal box for storing even more food in.",
	width = 4,
	height = 7,
})

ix.container.Register("models/sig_fridgerb/sig_fridgerb.mdl", {
	name = "Large Freezer",
	description = "A large metal box for storing even more food in.",
	width = 4,
	height = 7,
})

ix.container.Register("models/trashcan/trashcan.mdl", {
	name = "Trash Bin",
	description = "What do you expect to find in here?",
	width = 2,
	height = 3,
})

ix.container.Register("models/props_trainstation/trashcan_indoor001a.mdl", {
	name = "Trash Bin",
	description = "What do you expect to find in here?",
	width = 2,
	height = 3,
})

ix.container.Register("models/props_junk/trashdumpster01a.mdl", {
	name = "Dumpster",
	description = "A dumpster meant to stow away trash. It emanates an unpleasant smell.",
	width = 6,
	height = 3
})

ix.container.Register("models/sig_thing/sig_thing.mdl", {
	name = "Small Metal Counter",
	description = "A smaller heavy metal countertop with included storage.",
	width = 5,
	height = 3,
	OnOpen = function(entity, activator)
		local closeSeq = entity:LookupSequence("Close")
		entity:ResetSequence(closeSeq)

		timer.Simple(2, function()
			if (entity and IsValid(entity)) then
				local openSeq = entity:LookupSequence("Open")
				entity:ResetSequence(openSeq)
			end
		end)
	end
})

ix.container.Register("models/det_kitchen_work/det_kitchen_work.mdl", {
	name = "Large Metal Counter",
	description = "A large heavy metal countertop with included storage.",
	width = 5,
	height = 4
})

ix.container.Register("models/sig_cabinet/sig_cabinet.mdl", {
	name = "Footlocker",
	description = "A small chest to store belongings in.",
	width = 6,
	height = 3
})

ix.container.Register("models/misc/signalis_misc_ei_ckitsmall/signalis_misc_ei_ckitsmall.mdl", {
	name = "Small Shipping Crate",
	description = "A small portable crate to store some belongings in.",
	width = 6,
	height = 3
})

ix.container.Register("models/misc/signalis_misc_ei_ckitbig/signalis_misc_ei_ckitbig.mdl", {
	name = "Large Shipping Crate",
	description = "A large portable crate to store some belongings in.",
	width = 8,
	height = 5
})

ix.container.Register("models/signalis/furniture/sig_lettertray.mdl", {
	name = "Paper Tray",
	description = "A flat tray for ingoing and outgoing mail.",
	width = 2,
	height = 3
})

ix.container.Register("models/props_c17/cashregister01a.mdl", {
	name = "Cash Register",
	description = "A register with some buttons and a drawer.",
	width = 2,
	height = 1
})