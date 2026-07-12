-- gamepad-core server: join/leave logging + last-location persistence

local LOC_FILE = 'lastlocations.json'
local lastLocations = json.decode(LoadResourceFile(GetCurrentResourceName(), LOC_FILE) or '{}') or {}

-- Stable identity: license/fivem/discord if present, else the player NAME
-- (never the ip: identifier - IPs change between networks and 'delete' saves)
local function primaryIdOf(src)
    local ids = GetPlayerIdentifiers(src)
    for _, prefix in ipairs({ 'license:', 'fivem:', 'discord:' }) do
        for _, id in ipairs(ids) do
            if id:sub(1, #prefix) == prefix then return id end
        end
    end
    return 'name:' .. (GetPlayerName(src) or 'unknown')
end

local function idOf(src)
    local primary = primaryIdOf(src)
    if lastLocations[primary] == nil then
        local candidates = GetPlayerIdentifiers(src)
        candidates[#candidates + 1] = 'name:' .. (GetPlayerName(src) or 'unknown')
        for _, key in ipairs(candidates) do
            if lastLocations[key] ~= nil then
                lastLocations[primary], lastLocations[key] = lastLocations[key], nil
                return primary
            end
        end
        local only, count = nil, 0
        for k in pairs(lastLocations) do count = count + 1; only = k end
        if count == 1 and only:sub(1, 3) == 'ip:' then
            lastLocations[primary], lastLocations[only] = lastLocations[only], nil
        end
    end
    return primary
end

RegisterNetEvent('gamepad:updateLocation', function(loc)
    local src = source
    if type(loc) ~= 'table' then return end
    local id = idOf(src)
    local x, y, z = tonumber(loc.x), tonumber(loc.y), tonumber(loc.z)
    if not id or not (x and y and z) then return end

    lastLocations[id] = { x = x, y = y, z = z, h = tonumber(loc.h) or 0.0 }
    SaveResourceFile(GetCurrentResourceName(), LOC_FILE, json.encode(lastLocations), -1)
end)

RegisterNetEvent('gamepad:requestSpawnProfile', function()
    local src = source
    local id = idOf(src)
    TriggerClientEvent('gamepad:spawnProfile', src, id and lastLocations[id] or nil)
end)

AddEventHandler('playerJoining', function()
    local src = source
    print(('[gamepad-core] %s is joining (id %s), identifiers: %s'):format(
        GetPlayerName(src) or 'unknown', src, table.concat(GetPlayerIdentifiers(src), ', ')))
end)

AddEventHandler('playerDropped', function(reason)
    local src = source
    print(('[gamepad-core] %s left (%s)'):format(GetPlayerName(src) or 'unknown', reason))
end)
