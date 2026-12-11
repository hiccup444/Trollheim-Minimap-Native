local M = {}
M.rows = {
    {key="size", label="Map size", min=65, max=145, step=5, default=100, suffix="%"},
    {key="zoom", label="Zoom", min=1, max=6, step=1, default=3},
    {key="x", label="Horizontal position", min=0, max=100, step=5, default=100, suffix="%"},
    {key="y", label="Vertical position", min=0, max=100, step=5, default=5, suffix="%"}
}
M.zoom = {12, 20, 32, 48, 72, 108}
M.pageSize = 4

local keysByTag = {}
local function toggle(key, label, pin)
    M.rows[#M.rows+1] = {key=key, label=label, kind="boolean", default=true}
    if pin then keysByTag["UI.Map.Pin."..pin] = key end
end

toggle("dynamicColors", "Day and night colors")
toggle("players", "Other players", "Player")
toggle("questNPCs", "Quest conversations")
toggle("questObjectives", "Quest objectives")
toggle("searchAreas", "Lost gnome search areas", "LostGnomeSearchArea")
toggle("foundGnomes", "Found gnomes", "FoundGnome")
toggle("dwellingPoints", "Dwelling points", "DwellingHub")
toggle("valin", "Valin", "Valin")
toggle("caves", "Starting caves", "StartArea")
toggle("tarns", "Lysta's Tjarn", "LystasTjaern")
toggle("birdNests", "Bird nests", "BirdsNest")
toggle("moose", "Moose", "Moose")
toggle("rotinnFlowers", "Rotinn flowers", "RotinnFlower")
toggle("runes", "Rune waypoints", "Rune")
toggle("cairns", "Marker cairns", "MarkerCairn")
toggle("droppedLoot", "Dropped items", "DroppedLootContainer")
toggle("beds", "Beds", "Bed")
toggle("storage", "Storage", "Storage")
toggle("hearths", "Hearths", "Hearth")
toggle("fireplaces", "Fireplaces", "Fireplace")
toggle("workbenches", "Workbenches", "Workbench")
toggle("anvils", "Anvils", "Anvil")
toggle("kilns", "Kilns", "Kiln")
toggle("dryingRacks", "Drying racks", "DryingRack")
toggle("fermenters", "Fermentation barrels", "Fermenter")
toggle("graters", "Graters", "Grinder")
toggle("mortars", "Mortars and pestles", "Mortar")
toggle("scrapers", "Scrapers", "Scraper")
toggle("weavers", "Weavers", "Weaver")
toggle("ownHeading", "Your heading arrow")
toggle("otherMarkers", "Other map markers")

function M.keyForTag(tag)
    if tag=="UI.Map.Pin.Quest" or tag:match("^UI%.Map%.Pin%.Quest%.") then return "questObjectives" end
    return keysByTag[tag] or "otherMarkers"
end

function M.adjust(row, value, direction)
    if row.kind=="boolean" then return direction>0 end
    return math.max(row.min,math.min(row.max,value+direction*row.step))
end

function M.pageStep(selected, direction)
    local pageCount = math.ceil(#M.rows/M.pageSize)
    local page = (math.floor((selected-1)/M.pageSize)+direction)%pageCount
    return math.min(#M.rows,page*M.pageSize+(selected-1)%M.pageSize+1)
end

function M.load(path)
    local values = {}
    local f = io.open(path,"r") or io.open(path..".bak","r")
    if f then
        for line in f:lines() do
            local key, value = line:match("^(%w+)=(%w+)%s*$")
            if key then values[key] = value end
        end
        f:close()
    end
    for _,r in ipairs(M.rows) do
        local raw = values[r.key]
        if r.kind=="boolean" then
            if raw=="false" then values[r.key]=false
            elseif raw=="true" then values[r.key]=true
            else values[r.key]=r.default end
        else
            local n = math.tointeger(tonumber(raw))
            values[r.key] = math.max(r.min,math.min(r.max,n or r.default))
        end
    end
    return values
end

function M.save(path, values)
    local temp,backup=path..".tmp",path..".bak"
    local f,err = io.open(temp,"w")
    if not f then return false,err end
    for _,r in ipairs(M.rows) do
        if not f:write(r.key,"=",tostring(values[r.key]),"\n") then f:close();os.remove(temp);return false,"write failed" end
    end
    if not f:close() then os.remove(temp);return false,"write failed" end
    local original,reason,code=io.open(path,"r")
    if not original and code~=2 then os.remove(temp);return false,reason end
    if original then
        original:close()
        os.remove(backup)
        local moved,message=os.rename(path,backup)
        if not moved then os.remove(temp);return false,message end
    end
    local ok,message = os.rename(temp,path)
    if not ok then
        if original then os.rename(backup,path) end
        os.remove(temp)
    end
    return ok,message
end
-- Both menus use the same file. The map shortcut remains available without the API.
function M.connect(api)
    if not api or not api.settings or not api.settings.write then return end
    local schema = {}
    for i, row in ipairs(M.rows) do
        schema[row.key] = {kind=row.kind or "integer", label=row.label, min=row.min, max=row.max,
            step=row.step, default=row.default, suffix=row.suffix, order=i}
    end
    local handle = api.settings.register("TrollheimMinimap", schema, {label="Trollheim Minimap", file="settings.ini"})
    handle.revision = api.settings.revision
    return handle
end

function M.sync(handle, values)
    if not handle then return end
    local revision = handle.revision and handle.revision("TrollheimMinimap")
    if revision and handle.syncedValues==values and revision==handle.syncedRevision then return end
    for _, row in ipairs(M.rows) do values[row.key] = handle:get(row.key) end
    handle.syncedValues,handle.syncedRevision = values,revision
end

function M.apply(handle, path, values, original)
    if not handle then return M.save(path, values) end
    local changes = {}
    for _, row in ipairs(M.rows) do
        if values[row.key] ~= original[row.key] then changes[row.key] = values[row.key] end
    end
    return handle:setMany(changes)
end
return M
