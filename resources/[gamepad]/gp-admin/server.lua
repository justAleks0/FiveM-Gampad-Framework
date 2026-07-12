-- gp-admin server: authoritative point overrides + admin gating

local OVERRIDES_FILE = 'point_overrides.json'
local overrides = json.decode(LoadResourceFile(GetCurrentResourceName(), OVERRIDES_FILE) or '{}') or {}

local function isAdmin(src)
    local name = GetPlayerName(src) or ''
    local ids = GetPlayerIdentifiers(src)
    for _, entry in ipairs(AdminConfig.Admins) do
        if entry == name then return true end
        for _, id in ipairs(ids) do
            if id == entry then return true end
        end
    end
    return false
end

exports('IsAdmin', isAdmin)

local function validKey(key)
    for _, point in ipairs(AdminConfig.Points) do
        if point.key == key then return true end
    end
    return false
end

RegisterNetEvent('gp-admin:requestOverrides', function()
    local src = source
    TriggerClientEvent('gp-admin:overrides', src, overrides)
    TriggerClientEvent('gp-admin:adminStatus', src, isAdmin(src))
end)

RegisterNetEvent('gp-admin:setPoint', function(key)
    local src = source
    if not isAdmin(src) or not validKey(key) then return end

    local ped = GetPlayerPed(src)
    local coords = GetEntityCoords(ped)
    overrides[key] = { x = coords.x, y = coords.y, z = coords.z, h = GetEntityHeading(ped) }

    SaveResourceFile(GetCurrentResourceName(), OVERRIDES_FILE, json.encode(overrides), -1)
    TriggerClientEvent('gp-admin:overrides', -1, overrides)
    TriggerClientEvent('gp-admin:pointSet', src, key)
    print(('[gp-admin] %s (%s) moved point %s to %.2f, %.2f, %.2f'):format(
        GetPlayerName(src), src, key, coords.x, coords.y, coords.z))
end)
