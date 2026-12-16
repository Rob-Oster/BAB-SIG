local CHAR = ix.meta.character

function CHAR:GetOuterwear()
	for _, v in pairs(self:GetCharPanel():GetItems()) do
		if (v.outfitCategory == "outerwear" or v.outfitCategory == "kevlar") then
			return v
		end
	end
end

function CHAR:GetKevlar()
	return self:GetOuterwear()
end
