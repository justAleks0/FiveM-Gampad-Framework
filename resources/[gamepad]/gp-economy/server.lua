-- gp-economy server: authoritative cash balances, JSON persistence

local BALANCES_FILE = 'balances.json'
local balances = json.decode(LoadResourceFile(GetCurrentResourceName(), BALANCES_FILE) or '{}') or {}

local function primaryIdOf(src)
    local ids = GetPlayerIdentifiers(src)
    for _, prefix in ipairs({ 'license:', 'fivem:', 'discord:' }) do
        for _, id in ipairs(ids) do
            if id:sub(1, #prefix) == prefix then return id end
        end
    end
    return 'name:' .. (GetPlayerName(src) or 'unknown')
end

local function keyFor(src)
    local primary = primaryIdOf(src)
    if balances[primary] == nil then
        local candidates = GetPlayerIdentifiers(src)
        candidates[#candidates + 1] = 'name:' .. (GetPlayerName(src) or 'unknown')
        for _, key in ipairs(candidates) do
            if balances[key] ~= nil then
                balances[primary], balances[key] = balances[key], nil
                break
            end
        end
    end
    return primary
end

local function save()
    SaveResourceFile(GetCurrentResourceName(), BALANCES_FILE, json.encode(balances), -1)
end

local function getBalance(src)
    return balances[keyFor(src)] or 0
end

local function addMoney(src, amount, reason)
    amount = math.floor(tonumber(amount) or 0)
    if amount == 0 then return getBalance(src) end

    local key = keyFor(src)
    balances[key] = math.max(0, (balances[key] or 0) + amount)
    save()
    TriggerClientEvent('gp-economy:balance', src, balances[key], amount, reason or '')
    return balances[key]
end

exports('GetBalance', getBalance)
exports('AddMoney', addMoney)

RegisterNetEvent('gp-economy:request', function()
    local src = source
    TriggerClientEvent('gp-economy:balance', src, getBalance(src), 0, '')
end)
