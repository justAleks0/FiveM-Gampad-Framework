-- gp-cordon (server): the authoritative registry of active emergency cordons.
-- Incidents (death, shooting, crash, or any system firing gp-cordon:report)
-- create or refresh a cordon here; the list is broadcast to every client, which
-- apply the road-blocking and consequences locally. Expiry is managed here.

local cordons = {}   -- id -> { id, x, y, z, radius, expiresAt }
local nextId  = 1

local function activeList()
    local t = {}
    for _, c in pairs(cordons) do t[#t + 1] = c end
    return t
end

local function broadcast()
    TriggerClientEvent('gp-cordon:sync', -1, activeList())
end

-- Create a cordon at the incident, or refresh + escalate the one it lands in.
local function reportIncident(x, y, z)
    if type(x) ~= 'number' or type(y) ~= 'number' or type(z) ~= 'number' then return end

    for _, c in pairs(cordons) do
        local dx, dy = x - c.x, y - c.y
        if (dx * dx + dy * dy) <= (c.radius * c.radius) then
            c.expiresAt = GetGameTimer() + CordonConfig.LifetimeMs
            c.radius    = math.min(c.radius + CordonConfig.EscalateStep, CordonConfig.MaxRadius)
            broadcast()
            return
        end
    end

    local id = nextId; nextId = nextId + 1
    cordons[id] = {
        id = id, x = x, y = y, z = z,
        radius = CordonConfig.Radius,
        expiresAt = GetGameTimer() + CordonConfig.LifetimeMs,
    }
    broadcast()
end

RegisterNetEvent('gp-cordon:report', function(x, y, z)
    reportIncident(x, y, z)
end)

RegisterNetEvent('gp-cordon:request', function()
    TriggerClientEvent('gp-cordon:sync', source, activeList())
end)

-- Ticket a player who lingered inside a cordon (deduct via gp-economy).
RegisterNetEvent('gp-cordon:ticket', function(amount)
    local src = source
    if type(amount) ~= 'number' or amount <= 0 then return end
    pcall(function()
        local bal = exports['gp-economy']:GetBalance(src) or 0
        exports['gp-economy']:AddMoney(src, -math.min(amount, bal))
    end)
    TriggerClientEvent('gp-cordon:ticketed', src, amount)
end)

-- Expiry sweep.
CreateThread(function()
    while true do
        Wait(2000)
        local now = GetGameTimer()
        local changed = false
        for id, c in pairs(cordons) do
            if now >= c.expiresAt then cordons[id] = nil; changed = true end
        end
        if changed then broadcast() end
    end
end)

-- Central query for other SERVER systems: is this point inside an active cordon?
exports('IsPointInCordon', function(x, y, z)
    for _, c in pairs(cordons) do
        local dx, dy = x - c.x, y - c.y
        if (dx * dx + dy * dy) <= (c.radius * c.radius) then return true end
    end
    return false
end)

-- Let other server systems raise a cordon directly.
exports('ReportIncident', reportIncident)
exports('GetCordons', activeList)
