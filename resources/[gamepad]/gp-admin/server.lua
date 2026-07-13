-- gp-admin server: authoritative gating + movable points + world state +
-- live-editable admin list + player actions. All state is JSON on disk so it
-- survives restarts, and everything is re-checked server-side before it runs -
-- a client can ask for anything, but only real admins get it.

local RES = GetCurrentResourceName()

local OVERRIDES_FILE = 'point_overrides.json'
local ADMINS_FILE    = 'admins.json'
local WORLD_FILE     = 'world_state.json'

local overrides     = json.decode(LoadResourceFile(RES, OVERRIDES_FILE) or '{}') or {}
local runtimeAdmins = json.decode(LoadResourceFile(RES, ADMINS_FILE) or '[]') or {}
local world         = json.decode(LoadResourceFile(RES, WORLD_FILE) or '{}') or {}
world.freeze = world.freeze or false

-- ---------------------------------------------------------------------------
-- Identity / permission helpers
-- ---------------------------------------------------------------------------

local function matches(src, entry)
    if not entry or entry == '' then return false end
    if GetPlayerName(src) == entry then return true end
    for _, id in ipairs(GetPlayerIdentifiers(src)) do
        if id == entry then return true end
    end
    return false
end

local function primaryId(src)
    for _, id in ipairs(GetPlayerIdentifiers(src)) do
        if id:sub(1, 8) == 'license:' then return id end
    end
    return (GetPlayerIdentifiers(src) or {})[1] or GetPlayerName(src)
end

local function isOwner(src)
    return matches(src, AdminConfig.Owner)
end

-- Baked into config.lua (owner or the static Admins list) = can't be demoted in-game
local function isConfigAdmin(src)
    if isOwner(src) then return true end
    for _, e in ipairs(AdminConfig.Admins) do
        if matches(src, e) then return true end
    end
    return false
end

local function isAdmin(src)
    if isConfigAdmin(src) then return true end
    for _, e in ipairs(runtimeAdmins) do
        if matches(src, e) then return true end
    end
    return false
end

exports('IsAdmin', isAdmin)

-- ---------------------------------------------------------------------------
-- Persistence + broadcasting
-- ---------------------------------------------------------------------------

local function saveOverrides() SaveResourceFile(RES, OVERRIDES_FILE, json.encode(overrides), -1) end
local function saveAdmins()    SaveResourceFile(RES, ADMINS_FILE, json.encode(runtimeAdmins), -1) end
local function saveWorld()     SaveResourceFile(RES, WORLD_FILE, json.encode(world), -1) end

local function broadcastWorld() TriggerClientEvent('gp-admin:world', -1, world) end

-- The player roster the menu shows (Players + Admins screens), with each one's
-- permission tier so the client can render tags and gate the promote/demote.
local function playerList()
    local list = {}
    for _, pid in ipairs(GetPlayers()) do
        pid = tonumber(pid)
        list[#list + 1] = {
            id     = pid,
            name   = GetPlayerName(pid),
            admin  = isAdmin(pid),
            config = isConfigAdmin(pid),  -- protected: baked into config
            owner  = isOwner(pid),
        }
    end
    return list
end

local function pushPlayers(target)
    TriggerClientEvent('gp-admin:players', target or -1, playerList())
end

-- ---------------------------------------------------------------------------
-- Join handshake: hand every client its status, the overrides and world state
-- ---------------------------------------------------------------------------

RegisterNetEvent('gp-admin:requestOverrides', function()
    local src = source
    TriggerClientEvent('gp-admin:overrides', src, overrides)
    TriggerClientEvent('gp-admin:adminStatus', src, isAdmin(src))
    TriggerClientEvent('gp-admin:world', src, world)
end)

RegisterNetEvent('gp-admin:requestPlayers', function()
    local src = source
    if not isAdmin(src) then return end
    pushPlayers(src)
end)

-- ---------------------------------------------------------------------------
-- Movable points
-- ---------------------------------------------------------------------------

local function validKey(key)
    for _, point in ipairs(AdminConfig.Points) do
        if point.key == key then return true end
    end
    return false
end

RegisterNetEvent('gp-admin:setPoint', function(key)
    local src = source
    if not isAdmin(src) or not validKey(key) then return end

    local ped = GetPlayerPed(src)
    local coords = GetEntityCoords(ped)
    overrides[key] = { x = coords.x, y = coords.y, z = coords.z, h = GetEntityHeading(ped) }

    saveOverrides()
    TriggerClientEvent('gp-admin:overrides', -1, overrides)
    TriggerClientEvent('gp-admin:pointSet', src, key)
    print(('[gp-admin] %s (%s) moved point %s to %.2f, %.2f, %.2f'):format(
        GetPlayerName(src), src, key, coords.x, coords.y, coords.z))
end)

-- Ghost-placement: the client sends the exact spot it aimed the preview to.
-- Admin is trusted, so we take the coords as given (still gated + key-checked).
RegisterNetEvent('gp-admin:setPointAt', function(key, x, y, z, h)
    local src = source
    if not isAdmin(src) or not validKey(key) then return end
    x, y, z, h = tonumber(x), tonumber(y), tonumber(z), tonumber(h)
    if not (x and y and z and h) then return end

    overrides[key] = { x = x, y = y, z = z, h = h }
    saveOverrides()
    TriggerClientEvent('gp-admin:overrides', -1, overrides)
    TriggerClientEvent('gp-admin:pointSet', src, key)
    print(('[gp-admin] %s (%s) placed point %s at %.2f, %.2f, %.2f'):format(
        GetPlayerName(src), src, key, x, y, z))
end)

RegisterNetEvent('gp-admin:resetPoint', function(key)
    local src = source
    if not isAdmin(src) or not validKey(key) then return end
    overrides[key] = nil
    saveOverrides()
    TriggerClientEvent('gp-admin:overrides', -1, overrides)
    TriggerClientEvent('gp-admin:pointSet', src, key .. ' (reset to default)')
end)

-- ---------------------------------------------------------------------------
-- World: time + weather, server-authoritative so every player sees the change
-- ---------------------------------------------------------------------------

RegisterNetEvent('gp-admin:setTime', function(hour)
    local src = source
    if not isAdmin(src) then return end
    hour = tonumber(hour); if not hour then return end
    world.hour = math.floor(hour) % 24
    saveWorld(); broadcastWorld()
end)

RegisterNetEvent('gp-admin:freezeTime', function(state)
    local src = source
    if not isAdmin(src) then return end
    world.freeze = state and true or false
    saveWorld(); broadcastWorld()
end)

RegisterNetEvent('gp-admin:setWeather', function(wtype)
    local src = source
    if not isAdmin(src) then return end
    world.weather = tostring(wtype)
    saveWorld(); broadcastWorld()
end)

-- ---------------------------------------------------------------------------
-- Self service
-- ---------------------------------------------------------------------------

RegisterNetEvent('gp-admin:giveSelf', function(amount)
    local src = source
    if not isAdmin(src) then return end
    amount = tonumber(amount) or 0
    if amount <= 0 or amount > 1000000 then return end
    pcall(function() exports['gp-economy']:AddMoney(src, amount, 'admin') end)
end)

-- ---------------------------------------------------------------------------
-- Player actions (goto / bring / heal / kick)
-- ---------------------------------------------------------------------------

RegisterNetEvent('gp-admin:goto', function(target)
    local src = source
    if not isAdmin(src) then return end
    target = tonumber(target)
    local ped = target and GetPlayerPed(target) or 0
    if ped == 0 then return end
    local c = GetEntityCoords(ped)
    TriggerClientEvent('gp-admin:teleport', src, c.x, c.y, c.z)
end)

RegisterNetEvent('gp-admin:bring', function(target)
    local src = source
    if not isAdmin(src) then return end
    target = tonumber(target)
    if not target or not GetPlayerName(target) then return end
    local c = GetEntityCoords(GetPlayerPed(src))
    TriggerClientEvent('gp-admin:teleport', target, c.x, c.y, c.z)
end)

RegisterNetEvent('gp-admin:healPlayer', function(target)
    local src = source
    if not isAdmin(src) then return end
    target = tonumber(target)
    if not target or not GetPlayerName(target) then return end
    TriggerClientEvent('gp-admin:healSelf', target)
end)

RegisterNetEvent('gp-admin:kick', function(target)
    local src = source
    if not isAdmin(src) then return end
    target = tonumber(target)
    if not target or not GetPlayerName(target) then return end
    if isOwner(target) then return end            -- never kick the owner
    print(('[gp-admin] %s kicked %s'):format(GetPlayerName(src), GetPlayerName(target)))
    DropPlayer(target, 'You were kicked by an admin.')
end)

-- ---------------------------------------------------------------------------
-- Live admin list management
-- ---------------------------------------------------------------------------

RegisterNetEvent('gp-admin:promote', function(target)
    local src = source
    if not isAdmin(src) then return end
    target = tonumber(target)
    if not target or not GetPlayerName(target) then return end
    if isAdmin(target) then return end            -- already an admin

    local id = primaryId(target)
    runtimeAdmins[#runtimeAdmins + 1] = id
    saveAdmins()
    TriggerClientEvent('gp-admin:adminStatus', target, true)
    TriggerClientEvent('gp-admin:pointSet', src, GetPlayerName(target) .. ' is now an admin')
    print(('[gp-admin] %s promoted %s (%s)'):format(GetPlayerName(src), GetPlayerName(target), id))
    pushPlayers()
end)

RegisterNetEvent('gp-admin:demote', function(target)
    local src = source
    if not isAdmin(src) then return end
    target = tonumber(target)
    if not target or not GetPlayerName(target) then return end
    if isConfigAdmin(target) then return end      -- owner / config admins are protected

    local ids = GetPlayerIdentifiers(target)
    local name = GetPlayerName(target)
    local kept = {}
    for _, e in ipairs(runtimeAdmins) do
        local drop = (e == name)
        for _, id in ipairs(ids) do if id == e then drop = true end end
        if not drop then kept[#kept + 1] = e end
    end
    runtimeAdmins = kept
    saveAdmins()
    TriggerClientEvent('gp-admin:adminStatus', target, isAdmin(target))
    TriggerClientEvent('gp-admin:pointSet', src, name .. ' is no longer an admin')
    print(('[gp-admin] %s demoted %s'):format(GetPlayerName(src), name))
    pushPlayers()
end)
