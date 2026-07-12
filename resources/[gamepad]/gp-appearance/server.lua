-- gp-appearance server: JSON-file persistence keyed by license identifier

local SAVE_FILE = 'appearances.json'
local MODELS = { ['mp_m_freemode_01'] = true, ['mp_f_freemode_01'] = true }

local appearances = json.decode(LoadResourceFile(GetCurrentResourceName(), SAVE_FILE) or '{}') or {}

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

-- Find this player's record, migrating it from any older key (other
-- identifiers, name key, or a lone legacy ip: record) to the primary key
local function keyFor(store, src)
    local primary = primaryIdOf(src)
    if store[primary] == nil then
        local candidates = GetPlayerIdentifiers(src)
        candidates[#candidates + 1] = 'name:' .. (GetPlayerName(src) or 'unknown')
        for _, key in ipairs(candidates) do
            if store[key] ~= nil then
                store[primary], store[key] = store[key], nil
                return primary
            end
        end
        local only, count = nil, 0
        for k in pairs(store) do count = count + 1; only = k end
        if count == 1 and only:sub(1, 3) == 'ip:' then
            store[primary], store[only] = store[only], nil
        end
    end
    return primary
end

local function licenseOf(src)
    return keyFor(appearances, src)
end

local function clampNumber(v, min, max, fallback)
    if type(v) ~= 'number' then return fallback end
    return math.floor(math.min(max, math.max(min, v)))
end

-- Whitelist + clamp everything the client sends; never trust raw tables
local function sanitize(app)
    if type(app) ~= 'table' or not MODELS[app.model] then return nil end
    return {
        model      = app.model,
        dad        = clampNumber(app.dad, 0, 45, 0),
        mom        = clampNumber(app.mom, 0, 45, 21),
        shapeMix   = clampNumber(app.shapeMix, 0, 10, 5),
        skinMix    = clampNumber(app.skinMix, 0, 10, 5),
        hair       = clampNumber(app.hair, 0, 200, 0),
        hairColor  = clampNumber(app.hairColor, 0, 63, 0),
        brows      = clampNumber(app.brows, -1, 60, 0),
        beard      = clampNumber(app.beard, -1, 60, -1),
        beardColor = clampNumber(app.beardColor, 0, 63, 0),
        top        = clampNumber(app.top, 0, 500, 0),
        topTex     = clampNumber(app.topTex, 0, 30, 0),
        under      = clampNumber(app.under, 0, 500, 15),
        arms       = clampNumber(app.arms, 0, 500, 0),
        hat        = clampNumber(app.hat, -1, 300, -1),
        hatTex     = clampNumber(app.hatTex, 0, 30, 0),
        glasses    = clampNumber(app.glasses, -1, 100, -1),
        glassesTex = clampNumber(app.glassesTex, 0, 30, 0),
        ears       = clampNumber(app.ears, -1, 100, -1),
        watch      = clampNumber(app.watch, -1, 100, -1),
        bracelet   = clampNumber(app.bracelet, -1, 100, -1),
        pants      = clampNumber(app.pants, 0, 300, 0),
        pantsTex   = clampNumber(app.pantsTex, 0, 30, 0),
        shoes      = clampNumber(app.shoes, 0, 300, 0),
    }
end

RegisterNetEvent('gp-appearance:server:save', function(app)
    local src = source
    local license = licenseOf(src)
    local clean = sanitize(app)
    if not license or not clean then return end

    appearances[license] = clean
    SaveResourceFile(GetCurrentResourceName(), SAVE_FILE, json.encode(appearances), -1)
    print(('[gp-appearance] saved appearance for %s (%s)'):format(GetPlayerName(src), src))
end)

RegisterNetEvent('gp-appearance:server:request', function()
    local src = source
    local license = licenseOf(src)
    SaveResourceFile(GetCurrentResourceName(), SAVE_FILE, json.encode(appearances), -1) -- persist any key migration
    TriggerClientEvent('gp-appearance:client:load', src, license and appearances[license] or nil)
end)
