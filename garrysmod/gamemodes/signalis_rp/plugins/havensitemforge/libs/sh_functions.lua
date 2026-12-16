-- function building blocks: id, name, tip, icon, code. stored in data, run on server in sandbox.
-- libs load before sh_plugin so ensure namespace exists
ix.itemforge = ix.itemforge or {}
ix.itemforge.functions = ix.itemforge.functions or {}

local FILE = "itemforge/functions.json"

function ix.itemforge._LoadFunctionsFromDisk()
    ix.itemforge.functions = ix.itemforge.functions or {}
    if file.Exists(FILE, "DATA") then
        local js = file.Read(FILE, "DATA")
        if js then
            local ok, data = pcall(util.JSONToTable, js)
            if ok and data then
                for id, fn in pairs(data) do
                    ix.itemforge.functions[tostring(id)] = fn
                end
            end
        end
    end
end

function ix.itemforge.LoadFunctions()
    if SERVER then return end
    ix.itemforge._LoadFunctionsFromDisk()
end

function ix.itemforge.SaveFunctions()
    if not ix.itemforge.functions then return end
    if ix.itemforge.InvalidateForgeCacheTree then
        ix.itemforge.InvalidateForgeCacheTree()
    end
    if SERVER and ix.itemforge.PersistFunctions then
        ix.itemforge.PersistFunctions()
        return
    end
    file.Write(FILE, util.TableToJSON(ix.itemforge.functions))
end

--- @return boolean ok, string|nil errCode ("duplicate"|"noid"|"missing")
function ix.itemforge.SaveFunction(payload)
    if not istable(payload) then return false end
    ix.itemforge.functions = ix.itemforge.functions or {}
    local clean = {
        name = payload.name,
        tip = payload.tip or "",
        icon = payload.icon or "icon16/cog.png",
        code = payload.code or "",
        createdBy = payload.createdBy,
        createdByName = payload.createdByName,
    }
    local existingId = payload.existingId
    if existingId and tostring(existingId) ~= "" then
        existingId = tostring(existingId):gsub("%s+", "_")
        if not ix.itemforge.functions[existingId] then
            return false, "missing"
        end
        local prev = ix.itemforge.functions[existingId]
        if prev then
            clean.createdBy = clean.createdBy or prev.createdBy
            clean.createdByName = clean.createdByName or prev.createdByName
        end
        clean.id = existingId
        ix.itemforge.functions[existingId] = clean
        ix.itemforge.SaveFunctions()
        if SERVER and ix.itemforge.RebuildTemplatesUsingFunction then
            ix.itemforge.RebuildTemplatesUsingFunction(existingId)
        end
        return true
    end
    local id = payload.id and tostring(payload.id):Trim():gsub("%s+", "_") or ""
    if id == "" then
        return false, "noid"
    end
    if ix.itemforge.functions[id] then
        return false, "duplicate"
    end
    clean.id = id
    ix.itemforge.functions[id] = clean
    ix.itemforge.SaveFunctions()
    if SERVER and ix.itemforge.RebuildTemplatesUsingFunction then
        ix.itemforge.RebuildTemplatesUsingFunction(id)
    end
    return true
end

function ix.itemforge.DeleteFunction(id)
    if not ix.itemforge.functions then return end
    ix.itemforge.functions[tostring(id)] = nil
    ix.itemforge.SaveFunctions()

    -- Removing a function should also strip it from any templates that
    -- referenced it. Rebuild those templates so item.functions updates.
    if SERVER and ix.itemforge.RebuildTemplatesUsingFunction then
        ix.itemforge.RebuildTemplatesUsingFunction(id)
    end
end

function ix.itemforge.GetFunction(id)
    if not id or id == "" then return nil end
    return ix.itemforge.functions and ix.itemforge.functions[tostring(id)]
end

-- run function code on server. item = item instance, ply = player, options = table from attached options
if SERVER then
    -- Use CompileString for environments – loadstring may be disabled in some schemas.
    local function compileForgeFunction(src, funcId, env)
        local chunkName = "ItemForgeFunction_" .. tostring(funcId or "unknown")
        local compiled = CompileString(src, chunkName, false)

        -- CompileString returns a string on syntax error.
        if isstring(compiled) then
            return nil, compiled
        end

        if env then
            setfenv(compiled, env)
        end

        return compiled, nil
    end

    function ix.itemforge.RunFunction(funcId, item, ply, options)
        local fn = ix.itemforge.GetFunction(funcId)
        if not fn or not fn.code or fn.code == "" then return false end
        options = options or {}
        -- sandbox so they can't do dumb stuff - just item, ply, options and our helpers
        local env = {
            item = item,
            ply = ply,
            player = ply,
            options = options,
            Notify = function(msg) if IsValid(ply) then ply:Notify(tostring(msg)) end end,
            GiveItem = function(uniqueID, qty)
                if not ix.item.list[uniqueID] or not IsValid(ply) then return end
                local char = ply:GetCharacter()
                if not char then return end
                local inv = char:GetInventory()
                if not inv then return end
                local itemTable = ix.item.list[uniqueID]
                local amount = tonumber(qty)

                if amount == nil and ix.itemforge and ix.itemforge.IsAmmoItemDef and ix.itemforge.IsAmmoItemDef(itemTable) and item then
                    if item.GetData and type(item.GetData) == "function" then
                        amount = tonumber(item:GetData("ammo", nil))
                    end

                    if amount == nil and item.data then
                        amount = tonumber(item.data.ammo)
                    end

                    if amount == nil then
                        amount = tonumber(rawget(item, "ammo"))
                    end
                end

                amount = math.max(math.floor(amount or 1), 1)

                if ix.itemforge and ix.itemforge.IsAmmoItemDef and ix.itemforge.IsAmmoItemDef(itemTable)
                and ix.itemforge.GetAmmoType and ix.itemforge.GetAmmoItemDefinitions
                and ix.itemforge.BuildAmmoDenominationPlan then
                    local ammoType = ix.itemforge.GetAmmoType(itemTable)
                    local plan = ammoType and ix.itemforge.BuildAmmoDenominationPlan(ix.itemforge.GetAmmoItemDefinitions(ammoType), amount) or nil

                    if istable(plan) and #plan > 0 then
                        for _, entry in ipairs(plan) do
                            local rounds = math.max(math.floor(tonumber(entry.rounds) or 0), 0)
                            if rounds > 0 then
                                local data = {
                                    rounds = rounds,
                                    _ixforgePreserveCount = true,
                                }

                                if inv:Add(entry.uniqueID, 1, data) == false then
                                    break
                                end
                            end
                        end

                        return
                    end
                end

                if ix.itemforge and ix.itemforge.AddStackableToInventory then
                    ix.itemforge.AddStackableToInventory(inv, uniqueID, amount, nil)
                else
                    inv:Add(uniqueID, amount)
                end
            end,
            OpenURL = function(url)
                if not url or url == "" then return end
                net.Start("ixItemForgeOpenURL")
                net.WriteString(tostring(url))
                net.Send(ply)
            end,
            _G = nil,
            file = nil,
            io = nil,
            os = nil,
            RunString = nil,
            debug = nil,
            package = nil,
        }
        setmetatable(env, { __index = _G })
        local src = "return function(item, ply, options) " .. fn.code .. " end"
        local fn_runner, err = compileForgeFunction(src, funcId, env)
        if not fn_runner then
            if IsValid(ply) then ply:Notify("[Forge] Function error: " .. tostring(err)) end
            return false
        end
        local ok, result = pcall(fn_runner)
        if not ok then
            if IsValid(ply) then ply:Notify("[Forge] Function error: " .. tostring(result)) end
            return false
        end
        if type(result) == "function" then
            local ok2, ret = pcall(result, item, ply, options)
            if not ok2 then
                if IsValid(ply) then ply:Notify("[Forge] Runtime: " .. tostring(ret)) end
                return false
            end
            -- if ret is true, consume item
            return ret == true
        end
        return false
    end
end
