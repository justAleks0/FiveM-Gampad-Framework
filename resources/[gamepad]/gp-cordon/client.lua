-- gp-cordon (client): mirrors the server's active-cordon list and, for each one:
--   * marks the roads inside as non-navigable so civilian AI reroutes around it
--     (and traffic already inside heads back out) -- emergency vehicles get in via
--     the gp-ems park-and-walk fallback, since GTA can't exempt a class from this;
--   * draws it on the map;
--   * warns and then penalises the LOCAL player for lingering inside (unless they
--     are the incident's victim, who is exempt while down / recovering).
--
-- Other resources can query `exports['gp-cordon']:IsPointInCordon(x,y,z)` or fire
-- `TriggerEvent('gamepad:incident', vector3)` to raise one.

local Config  = CordonConfig
local cordons = {}          -- array of { id, x, y, z, radius, expiresAt }
local blips   = {}
local boxes   = {}          -- id -> road-box we disabled, so we can restore on expiry

-- True while the LOCAL player is the victim of an incident (dead until revived).
-- We don't block roads on our own client during this, so the ambulance coming
-- for US can drive right up instead of parking outside our own cordon. Other
-- players' clients still block their traffic around the scene.
local isVictim = false
AddEventHandler('gamepad:playerDied',   function() isVictim = true end)
AddEventHandler('gamepad:playerSpawned', function() isVictim = false end)

local function notify(msg)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(msg)
    EndTextCommandThefeedPostTicker(false, true)
end

-- ---------------------------------------------------------------------------
-- Central query + hooks
-- ---------------------------------------------------------------------------

local function pointInCordon(x, y, z)
    for _, c in ipairs(cordons) do
        local dx, dy = x - c.x, y - c.y
        if (dx * dx + dy * dy) <= (c.radius * c.radius) then return true end
    end
    return false
end

exports('IsPointInCordon', pointInCordon)
exports('GetCordons', function() return cordons end)
exports('ReportIncident', function(x, y, z) TriggerServerEvent('gp-cordon:report', x, y, z) end)

-- Generic incident hook any resource can fire.
AddEventHandler('gamepad:incident', function(coords)
    if coords and coords.x then TriggerServerEvent('gp-cordon:report', coords.x, coords.y, coords.z) end
end)

-- A death raises a cordon at the body.
AddEventHandler('gamepad:playerDied', function()
    if not Config.TriggerOnDeath then return end
    local c = GetEntityCoords(PlayerPedId())
    TriggerServerEvent('gp-cordon:report', c.x, c.y, c.z)
end)

RegisterNetEvent('gp-cordon:ticketed', function(amount)
    notify(('~r~Cordon violation:~s~ fined $%d.'):format(amount))
end)

-- ---------------------------------------------------------------------------
-- Sync: rebuild blips + road boxes when the active set changes
-- ---------------------------------------------------------------------------

local function rebuildBlips()
    for _, b in ipairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    blips = {}
    if not Config.ShowBlips then return end
    for _, c in ipairs(cordons) do
        local rb = AddBlipForRadius(c.x, c.y, c.z, c.radius)
        SetBlipColour(rb, Config.BlipColour)
        SetBlipAlpha(rb, Config.BlipAlpha)
        blips[#blips + 1] = rb

        local cb = AddBlipForCoord(c.x, c.y, c.z)
        SetBlipSprite(cb, 544)               -- incident marker
        SetBlipColour(cb, Config.BlipColour)
        SetBlipScale(cb, 0.85)
        SetBlipAsShortRange(cb, false)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName('Emergency Cordon')
        EndTextCommandSetBlipName(cb)
        blips[#blips + 1] = cb
    end
end

RegisterNetEvent('gp-cordon:sync', function(list)
    local newSet = {}
    for _, c in ipairs(list or {}) do newSet[c.id] = c end

    -- Restore roads for cordons that have ended.
    for id, box in pairs(boxes) do
        if not newSet[id] then
            SetRoadsBackToOriginalInArea(box.x1, box.y1, box.z1, box.x2, box.y2, box.z2)
            boxes[id] = nil
        end
    end

    cordons = list or {}
    for _, c in ipairs(cordons) do
        local r = c.radius
        boxes[c.id] = { x1 = c.x - r, y1 = c.y - r, z1 = c.z - 60.0,
                        x2 = c.x + r, y2 = c.y + r, z2 = c.z + 60.0 }
    end
    rebuildBlips()
end)

CreateThread(function()
    Wait(1000)
    TriggerServerEvent('gp-cordon:request')
end)

-- ---------------------------------------------------------------------------
-- Keep the roads inside every active cordon disabled (must be re-asserted; the
-- engine restores them as the world streams). Civilian AI then reroutes around.
-- ---------------------------------------------------------------------------
CreateThread(function()
    while true do
        if isVictim then
            -- Being rescued: keep OUR roads open so the ambulance can reach us.
            for _, box in pairs(boxes) do
                SetRoadsBackToOriginalInArea(box.x1, box.y1, box.z1, box.x2, box.y2, box.z2)
            end
        else
            for _, box in pairs(boxes) do
                SetRoadsInArea(box.x1, box.y1, box.z1, box.x2, box.y2, box.z2, false, true)
            end
        end
        Wait(1500)
    end
end)

-- ---------------------------------------------------------------------------
-- Incident detection: local player shooting / crashing
-- ---------------------------------------------------------------------------
CreateThread(function()
    local lastReport = 0
    local lastSpeed  = 0.0
    while true do
        local ped = PlayerPedId()
        local now = GetGameTimer()

        if not IsEntityDead(ped) and now - lastReport > Config.IncidentThrottleMs then
            if Config.TriggerOnShooting and IsPedShooting(ped) then
                local c = GetEntityCoords(ped)
                TriggerServerEvent('gp-cordon:report', c.x, c.y, c.z)
                lastReport = now
            elseif Config.TriggerOnCrash and IsPedInAnyVehicle(ped, false) then
                local v = GetEntitySpeed(ped)
                if lastSpeed - v > Config.CrashDecel then
                    local c = GetEntityCoords(ped)
                    TriggerServerEvent('gp-cordon:report', c.x, c.y, c.z)
                    lastReport = now
                end
            end
        end

        lastSpeed = IsPedInAnyVehicle(ped, false) and GetEntitySpeed(ped) or 0.0
        Wait(200)
    end
end)

-- ---------------------------------------------------------------------------
-- Consequences for a civilian player lingering inside a cordon. The victim of an
-- incident is exempt from death until they're revived (they didn't "enter").
-- ---------------------------------------------------------------------------
CreateThread(function()
    local wasInside = false
    local enteredAt = 0
    local bitten    = false
    while true do
        local wait = 800
        local ped  = PlayerPedId()

        if not IsEntityDead(ped) and not isVictim and #cordons > 0 then
            local c = GetEntityCoords(ped)
            local inside = pointInCordon(c.x, c.y, c.z)

            if inside then
                wait = 300
                if not wasInside then
                    wasInside = true
                    enteredAt = GetGameTimer()
                    bitten    = false
                    notify('~r~Emergency cordon — restricted area. Clear the scene.')
                    TriggerEvent('gamepad:heat', Config.HeatOnEnter)
                elseif not bitten and GetGameTimer() - enteredAt > Config.GraceMs then
                    bitten = true
                    TriggerEvent('gamepad:heat', Config.HeatOnStay)
                    if Config.TicketAmount > 0 then
                        TriggerServerEvent('gp-cordon:ticket', Config.TicketAmount)
                    end
                    if Config.WantedOnStay and GetPlayerWantedLevel(PlayerId()) < Config.WantedLevel then
                        SetPlayerWantedLevel(PlayerId(), Config.WantedLevel, false)
                        SetPlayerWantedLevelNow(PlayerId(), false)
                    end
                    notify('~r~You ignored the cordon. Consequences applied.')
                end
            else
                wasInside = false
            end
        else
            wasInside = false
        end

        Wait(wait)
    end
end)

-- Restore any roads we disabled if the resource stops.
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, box in pairs(boxes) do
        SetRoadsBackToOriginalInArea(box.x1, box.y1, box.z1, box.x2, box.y2, box.z2)
    end
    for _, b in ipairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
end)
