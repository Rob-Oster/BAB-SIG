--[[
        © Asterion Project 2021.
        This script was created from the developers of the AsterionTeam.
        You can get more information from one of the links below:
            Site - https://asterionproject.ru
            Discord - https://discord.gg/Cz3EQJ7WrF

        developer(s):
            Selenter - https://steamcommunity.com/id/selenter

        ——— Chop your own wood and it will warm you twice.
]]--

local PLUGIN = PLUGIN

--[[
    Players
]]--
PLUGIN:AddPlayerESPCustomization("name_pl", {
    dist = 0,
    config = {
        name = "Player Name",
        desc = "Включить показатель имени персонажа"
    },
    data = function(entity)
        return entity:Name()
    end
})

PLUGIN:AddPlayerESPCustomization("steamname_pl", {
    dist = 0,
    config = {
        name = "Player Steamname",
        desc = "Включить показатель стим ника игрока"
    },
    data = function(entity)
        return entity:SteamName()
    end
})

PLUGIN:AddPlayerESPCustomization("rank_pl", {
    dist = 1500,
    config = {
        name = "Player Rank",
        desc = "Включить показатель ранга игрока"
    },
    data = function(entity)
        return entity:GetUserGroup()
    end
})

PLUGIN:AddPlayerESPCustomization("faction_pl", {
    dist = 1500,
    config = {
        name = "Player Faction",
        desc = "Включить показатель фракции игрока"
    },
    data = function(entity)
        return ix.faction.indices[entity:Team()].name
    end
})

PLUGIN:AddPlayerESPCustomization("hp_armor_pl", {
    dist = 1000,
    config = {
        name = "Player HP/ARMOR",
        desc = "Включить показатель состояния игрока"
    },
    data = function(entity)
        return entity:Health() .. "/" .. entity:Armor()
    end
})

PLUGIN:AddPlayerESPCustomization("weapon_pl", {
    dist = 1000,
    config = {
        name = "Player Weapon",
        desc = "Включить показатель информации о оружии игрока"
    },
    data = function(entity)
        local weapon = entity:GetActiveWeapon()
        if weapon and IsValid(weapon) then
            return weapon:GetPrintName() .. "[" .. weapon:GetClass() .. "] — " .. weapon:Clip1() .. "/" .. entity:GetAmmoCount(weapon:GetPrimaryAmmoType())
        end
    end
})

PLUGIN:AddPlayerESPCustomization("vector_pl", {
    dist = 500,
    config = {
        name = "Player Vector",
        desc = "Включить показатель позиции игрока"
    },
    data = function(entity)
        return "Vector(" .. math.Round(entity:GetPos().x, 2) .. ", " .. math.Round(entity:GetPos().y, 2) .. ", " .. math.Round(entity:GetPos().z, 2) .. ")"
    end
})

PLUGIN:AddPlayerESPCustomization("dist_pl", {
    dist = 0,
    config = {
        name = "Player Distance",
        desc = "Включить показатель дистанции игрока"
    },
    data = function(entity)
        return math.Round(LocalPlayer():GetPos():Distance(entity:GetPos()), 1)
    end
})

PLUGIN:AddPlayerESPCustomization("chams_pl", {
    dist = 1000,
    config = {
        name = "Player Chams",
        desc = "Включить чамсы игроков"
    },
    data = function(entity)
        local col = team.GetColor(entity:Team())

        cam.Start3D(EyePos(), EyeAngles())
            render.SuppressEngineLighting(true)
            render.MaterialOverride(PLUGIN.mat)
            render.SetColorModulation(col.r / 255, col.g / 255, col.b / 255)
            entity:DrawModel()
            render.MaterialOverride()
            render.SuppressEngineLighting(false)
        cam.End3D()
    end
})

PLUGIN:AddPlayerESPCustomization("trace_pl", {
    dist = 1000,
    config = {
        name = "Player Trace",
        desc = "Показывать куда смотрит игрок"
    },
    data = function(entity)
        local col = team.GetColor(entity:Team())

        local tr = {}
        tr.start = entity:EyePos()
        tr.endpos = (entity:GetAimVector() * 99999)
        tr.filter = {entity}

        local trace = util.TraceLine(tr).HitPos

        surface.SetDrawColor(col)
        if trace:ToScreen().visible and entity:EyePos():ToScreen().visible then
            surface.DrawLine(entity:EyePos():ToScreen().x, entity:EyePos():ToScreen().y, trace:ToScreen().x, trace:ToScreen().y)
        end
        surface.DrawRect(trace:ToScreen().x - 2.5, trace:ToScreen().y - 2.5, 5, 5)
    end
})

PLUGIN:AddPlayerESPCustomization("observer_pl", {
    dist = 0,
    config = {
        name = "Observer Check",
        desc = "Включить показатель состояния ОбСервера игрока"
    },
    data = function(entity)
        if entity:GetMoveType() == MOVETYPE_NOCLIP then
            return "[OBSERVER]"
        end
    end
})

--[[
    Entity
]]--
PLUGIN:AddEntityESPCustomization("name_en", {
    dist = 3000,
    config = {
        name = "Entity Name",
        desc = "Включить показатель названия энтити"
    },
    data = function(entity)
        if entity:GetClass() == "ix_item" then
            local itemTable = entity:GetItemTable()
            return itemTable:GetName()
        elseif entity:GetClass() == "ix_vendor" then
            local name = entity:GetDisplayName()
            return name
        elseif entity:GetClass() == "ix_container" then
            local name = entity:GetDisplayName()
            return name
        elseif entity:GetClass() == "ix_contplus_container" or entity:GetClass() == "ix_contplus_locker" then
            local name = entity:GetDisplayName()

            if name and name ~= "" then
                return name
            end
        elseif entity:GetClass() == "ix_station" and entity.GetStationTable then
            local station = entity:GetStationTable()

            if station and station.name then
                return station.name
            end
        elseif entity:GetClass() == "ix_buildable" then
            local name = entity.GetDisplayName and entity:GetDisplayName()

            if name and name ~= "" then
                return name
            end
        elseif entity:GetClass() == "ix_build_site" then
            local recipe = ix.buildmode and ix.buildmode.GetRecipe and ix.buildmode.GetRecipe(entity:GetRecipeID())

            if recipe and recipe.name then
                return recipe.name
            end

            return "Build Site"
        elseif entity:GetClass() == "ix_loot" then
            local name = entity:GetNetVar("name"):gsub("^%l", string.upper)
            return name
        elseif entity:GetClass() == "ix_lootent" then
            if entity.GetToolDisplayAttribute then
                local data = entity:GetToolDisplayAttribute()
                local name = data and data.displayName

                if name and name ~= "" then
                    return name
                end
            end

            local name = entity.GetDisplayName and entity:GetDisplayName()

            if name and name ~= "" then
                return name
            end
        elseif entity:GetClass() == "ix_teledoor" then
            local name = entity.GetTDName and entity:GetTDName()

            if name and name ~= "" then
                return name
            end

            return "TeleDoor"
        end
    end
})

PLUGIN:AddEntityESPCustomization("class_en", {
    dist = 1000,
    config = {
        name = "Entity Class",
        desc = "Включить показатель класса энтити"
    },
    data = function(entity)
        return entity:GetClass()
    end
})

PLUGIN:AddEntityESPCustomization("hp_en", {
    dist = 1000,
    config = {
        name = "Entity HP",
        desc = "Включить показатель состояния энтити"
    },
    data = function(entity)
        return entity:Health() .. "/" .. entity:GetMaxHealth()
    end
})

PLUGIN:AddEntityESPCustomization("model_en", {
    dist = 200,
    config = {
        name = "Entity Model",
        desc = "Включить показатель модели энтити"
    },
    data = function(entity)
        return entity:GetModel()
    end
})

PLUGIN:AddEntityESPCustomization("vector_en", {
    dist = 500,
    config = {
        name = "Entity Vector",
        desc = "Включить показатель энтити"
    },
    data = function(entity)
        return "Vector(" .. math.Round(entity:GetPos().x, 2) .. ", " .. math.Round(entity:GetPos().y, 2) .. ", " .. math.Round(entity:GetPos().z, 2) .. ")"
    end
})

PLUGIN:AddEntityESPCustomization("chams_en", {
    dist = 1000,
    config = {
        name = "Entity Chams",
        desc = "Включить чамсы энтити"
    },
    data = function(entity)
        local col = PLUGIN.entslist[entity:GetClass()] or Color(255, 255, 255)

        cam.Start3D(EyePos(), EyeAngles())
            render.SuppressEngineLighting(true)
            render.MaterialOverride(PLUGIN.mat)
            render.SetColorModulation(col.r / 255, col.g / 255, col.b / 255)
            entity:DrawModel()
            render.MaterialOverride()
            render.SuppressEngineLighting(false)
        cam.End3D()
    end
})
