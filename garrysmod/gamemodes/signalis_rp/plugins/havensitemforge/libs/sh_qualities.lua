-- qualities: id, name, color, tooltipColor, backgroundColor. nil quality = no quality.
-- libs load before sh_plugin so ensure namespace exists
ix.itemforge = ix.itemforge or {}
ix.itemforge.qualities = ix.itemforge.qualities or {}

local BASE = "itemforge/qualities/"
local FILE = "itemforge/qualities.json"

function ix.itemforge._LoadQualitiesFromDisk()
    ix.itemforge.qualities = ix.itemforge.qualities or {}
    local path = FILE
    if file.Exists(path, "DATA") then
        local js = file.Read(path, "DATA")
        if js then
            local ok, data = pcall(util.JSONToTable, js)
            if ok and data then
                for id, q in pairs(data) do
                    ix.itemforge.qualities[tostring(id)] = q
                end
            end
        end
    end
    -- ensure we always have a "nil" option conceptually - we just don't store it, items use quality = nil or ""
end

function ix.itemforge.LoadQualities()
    if SERVER then return end
    ix.itemforge._LoadQualitiesFromDisk()
end

function ix.itemforge.SaveQualities()
    if not ix.itemforge.qualities then return end
    if ix.itemforge.InvalidateForgeCacheTree then
        ix.itemforge.InvalidateForgeCacheTree()
    end
    if SERVER and ix.itemforge.PersistQualities then
        -- Quiet no-op while forge KV is still loading (RPG ladder used to spam Persist skips every boot).
        if ix.itemforge._forgeKvLoadOk == false then
            return
        end
        ix.itemforge.PersistQualities()
        return
    end
    file.Write(FILE, util.TableToJSON(ix.itemforge.qualities))
end

function ix.itemforge.SaveQuality(payload)
    ix.itemforge.qualities = ix.itemforge.qualities or {}
    local id = payload.id or payload.name
    if not id or id == "" then id = "quality_" .. os.time() end
    id = tostring(id):gsub("%s+", "_")
    local prev = ix.itemforge.qualities[id]
    if prev then
        payload.createdBy = payload.createdBy or prev.createdBy
        payload.createdByName = payload.createdByName or prev.createdByName
    end
    payload.id = id
    ix.itemforge.qualities[id] = payload
    ix.itemforge.SaveQualities()
end

function ix.itemforge.DeleteQuality(id)
    if not ix.itemforge.qualities then return end
    ix.itemforge.qualities[tostring(id)] = nil
    ix.itemforge.SaveQualities()
end

function ix.itemforge.GetQuality(id)
    if not id or id == "" then return nil end
    return ix.itemforge.qualities and ix.itemforge.qualities[tostring(id)]
end

--- Quality id for UI (tooltip rows, etc.): instance data first, then definition/template, then GetQuality.
--- Non-forge schema items often lack GetQuality that reads data.quality; browser spawn only sets data.
function ix.itemforge.ResolveInstanceQualityId(item)
    if not item then return nil end
    local q = nil
    if item.GetData and type(item.GetData) == "function" then
        q = item:GetData("quality", nil)
    end
    if (q == nil or q == "") and item.data and item.data.quality ~= nil and item.data.quality ~= "" then
        q = item.data.quality
    end
    if q ~= nil and q ~= "" then return tostring(q) end
    local rq = rawget(item, "quality")
    if rq ~= nil and rq ~= "" then return tostring(rq) end
    local uid = item.uniqueID
    local def = uid and ix.item and ix.item.list and ix.item.list[uid]
    if def and def.quality ~= nil and def.quality ~= "" then return tostring(def.quality) end
    if item.forgeTemplate and item.forgeTemplate.quality then
        return tostring(item.forgeTemplate.quality)
    end
    local tpl = uid and ix.itemforge and ix.itemforge.templates and ix.itemforge.templates[uid]
    if tpl and tpl.quality then return tostring(tpl.quality) end
    if item.GetQuality and type(item.GetQuality) == "function" then
        local ok, r = pcall(function() return item:GetQuality() end)
        if ok and r ~= nil and tostring(r) ~= "" then return tostring(r) end
    end
    return nil
end
