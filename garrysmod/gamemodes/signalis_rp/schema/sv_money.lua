
local function StampMoneyOwnership(money, client)
	money.ixCharID = client:GetCharacter():GetID()
	money.ixSteamID = client:SteamID()
end

function ix.currency.SpawnDroppedRationmarks(client, amount, model)
	local money = ix.currency.Spawn(client, amount, angle_zero, model)

	if (IsValid(money)) then
		StampMoneyOwnership(money, client)
	end

	return money
end

function ix.currency.Spawn(pos, amount, angle, mdl)
	if (!amount or amount < 0) then
		print("[Helix] Can't create currency entity: Invalid Amount of money")
		return
	end

	local money = ents.Create("ix_money")
	money:Spawn()

	if (IsValid(pos) and pos:IsPlayer()) then
		pos = pos:GetItemDropPos(money)
	elseif (!isvector(pos)) then
		print("[Helix] Can't create currency entity: Invalid Position")

		money:Remove()
		return
	end

	money:SetPos(pos)
	money:SetAmount(ix.currency.ToUnits(ix.currency.NormalizeAmount(math.abs(amount))))
	money:SetAngles(angle or angle_zero)

	if (mdl) then
		money:SetModel(mdl)
	end

	money:Activate()

	return money
end

function Schema:OnPickupMoney(client, moneyEntity)
	if (IsValid(moneyEntity)) then
		client:GetCharacter():GiveMoney(ix.currency.FromUnits(moneyEntity:GetAmount()))

		return true
	end
end

function Schema:SaveRationmarks()
	local data = {}

	for _, entity in ipairs(ents.FindByClass("ix_money")) do
		if (!IsValid(entity)) then
			continue
		end

		local physicsObject = entity:GetPhysicsObject()
		local frozen = IsValid(physicsObject) and !physicsObject:IsMoveable() or false

		data[#data + 1] = {
			entity:GetPos(),
			entity:GetAngles(),
			entity:GetModel(),
			entity:GetAmount(),
			entity.ixCharID,
			entity.ixSteamID,
			frozen
		}
	end

	ix.data.Set("rationmarks", data)
end

function Schema:LoadRationmarks()
	local migrateQuarters = !ix.data.Get("rationmarksInUnits")

	for _, v in ipairs(ix.data.Get("rationmarks") or {}) do
		local money = ents.Create("ix_money")
		local amount = v[4]

		if (migrateQuarters) then
			amount = amount * 25
		end

		money:SetPos(v[1])
		money:SetAngles(v[2])
		money:SetModel(v[3])
		money:Spawn()
		money:SetAmount(amount)
		money:Activate()

		money.ixCharID = v[5]
		money.ixSteamID = v[6]

		local physicsObject = money:GetPhysicsObject()

		if (IsValid(physicsObject)) then
			if (v[7]) then
				physicsObject:EnableMotion(false)
			else
				physicsObject:EnableMotion(true)
				physicsObject:Wake()
			end
		end
	end

	if (migrateQuarters) then
		ix.data.Set("rationmarksInUnits", true)
	end
end

hook.Add("SaveData", "SignalisRationmarkPersistence", function()
	Schema:SaveRationmarks()
end)

hook.Add("LoadData", "SignalisRationmarkPersistence", function()
	Schema:LoadRationmarks()
end)
