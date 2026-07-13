-- gp-vehiclehud client
--
-- Two jobs, one loop:
--   1. The HUD — while you're seated in a vehicle it reads speed, fuel, engine
--      health, seatbelt (from gp-crash), and the street/heading, and streams
--      them to the NUI. It fades in when you get in and out when you leave.
--   2. Fuel — every car carries a 0..100 tank on a networked state bag, so the
--      level follows the car and everyone sees the same number. Driving burns
--      it (harder when you're on the throttle); at a gas station you hold a
--      button to refill and pay per percent through gp-economy.
--
-- No hard dependencies: gp-crash (belt) and gp-economy (money) are read through
-- pcall'd exports, so the HUD still runs if either is absent.

local MPS_TO_KMH = 3.6
local MPS_TO_MPH = 2.236936

-- ---------------------------------------------------------------------------
-- Money mirror — gp-economy already broadcasts the balance to us; listen in so
-- refuelling knows when the wallet runs dry without another round-trip.
-- ---------------------------------------------------------------------------
local myBalance = 0
RegisterNetEvent('gp-economy:balance', function(bal) myBalance = bal or 0 end)

-- ---------------------------------------------------------------------------
-- Seatbelt state comes from gp-crash if it's running.
-- ---------------------------------------------------------------------------
local function isBelted()
    local ok, v = pcall(function() return exports['gp-crash']:IsBelted() end)
    return ok and v or false
end

-- ---------------------------------------------------------------------------
-- Gas-station blips
-- ---------------------------------------------------------------------------
CreateThread(function()
    for _, s in ipairs(Config.stations) do
        local blip = AddBlipForCoord(s.x, s.y, s.z)
        SetBlipSprite(blip, Config.stationBlip.sprite)
        SetBlipColour(blip, Config.stationBlip.colour)
        SetBlipScale(blip, Config.stationBlip.scale)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(Config.stationBlip.name)
        EndTextCommandSetBlipName(blip)
    end
end)

local function nearestStation(x, y)
    local best, bestD = nil, math.huge
    for _, s in ipairs(Config.stations) do
        local dx, dy = s.x - x, s.y - y
        local d = dx * dx + dy * dy         -- squared; we only compare
        if d < bestD then best, bestD = s, d end
    end
    return best, math.sqrt(bestD)
end

-- ---------------------------------------------------------------------------
-- Fuel: stored on the vehicle's networked state bag as gpFuel (0..100).
-- ---------------------------------------------------------------------------
local function ensureFuel(veh)
    local st = Entity(veh).state
    if st.gpFuel == nil then
        local f = Config.defaultFuel
        if Config.randomizeFuel then
            f = Config.fuelMin + math.random() * (Config.fuelMax - Config.fuelMin)
        end
        st:set('gpFuel', f, true)   -- replicated = everyone sees the same tank
    end
    return st.gpFuel
end

local function setFuel(veh, f)
    f = math.max(0.0, math.min(100.0, f))
    Entity(veh).state:set('gpFuel', f, true)
    SetVehicleFuelLevel(veh, f + 0.0)   -- so the engine actually sputters at 0
    return f
end

-- ---------------------------------------------------------------------------
-- Direction helpers
-- ---------------------------------------------------------------------------
local COMPASS = { 'N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW' }
local function headingToBearing(h)
    -- GTA heading: 0 = North, grows counter-clockwise. A compass bearing grows
    -- clockwise, so flip it.
    return (360.0 - (h % 360.0)) % 360.0
end
local function bearingLabel(b)
    return COMPASS[(math.floor((b + 22.5) % 360.0 / 45.0)) + 1]
end

-- ---------------------------------------------------------------------------
-- HUD show/hide (drives the CSS fade)
-- ---------------------------------------------------------------------------
local hudShown = false
local function showHud(on)
    if on == hudShown then return end
    hudShown = on
    SendNUIMessage({ action = on and 'show' or 'hide' })
end

local function notify(msg)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(msg)
    EndTextCommandThefeedPostTicker(false, false)
end

-- ---------------------------------------------------------------------------
-- Main loop
-- ---------------------------------------------------------------------------
CreateThread(function()
    local lastTick   = GetGameTimer()
    local streetAcc  = 0
    local streetStr  = ''
    local warnedLow  = false
    local warnedLeak = false
    local costCarry  = 0.0          -- fractional dollars not yet charged
    local refuelState = 'hidden'

    -- Fill one vehicle's tank while the refuel control is held. Used from both
    -- the driver's seat and on foot at a pump. Shares costCarry/myBalance with
    -- the loop so billing is pay-as-you-pump. Returns 'pumping' or 'prompt'.
    local function pumpVehicle(veh, dt)
        local fuel = ensureFuel(veh)
        if fuel >= 99.9 then
            SendNUIMessage({ action = 'refuel', state = 'prompt', msg = 'Tank full' })
            return 'prompt'
        end
        DisableControlAction(0, 86, true)   -- mute the horn on this key (in-car)
        local canPay = myBalance - costCarry >= 1
        if canPay and IsControlPressed(0, Config.refuelControl) then
            local add = math.min(Config.refuelRate * dt, 100.0 - fuel)
            fuel = setFuel(veh, fuel + add)

            -- pay-as-you-pump: charge whole dollars as they accrue
            costCarry = costCarry + add * Config.pricePerPercent
            local whole = math.floor(costCarry)
            if whole >= 1 then
                costCarry = costCarry - whole
                myBalance = myBalance - whole
                TriggerServerEvent('gp-vehiclehud:refuelCharge', whole)
            end
            SendNUIMessage({
                action = 'refuel', state = 'pumping', fuel = fuel,
                msg = ('Refuelling — <b>%d%%</b> · $%d/%%')
                    :format(math.floor(fuel), Config.pricePerPercent),
            })
            return 'pumping'
        end
        local msg = (not canPay) and 'Out of cash — can\'t refuel'
            or ('Hold <b>[E]</b> / <b>[→]</b> to refuel · $%d/%%'):format(Config.pricePerPercent)
        SendNUIMessage({ action = 'refuel', state = 'prompt', msg = msg })
        return 'prompt'
    end

    -- Called each frame with this frame's refuel state (against last frame's
    -- refuelState): settle any fractional dollar left when a pump stops, and
    -- tell the NUI to hide the prompt when we've moved away.
    local function settleRefuel(newRefuel)
        if refuelState == 'pumping' and newRefuel ~= 'pumping' and costCarry >= 0.01 then
            local owe = math.ceil(costCarry)
            costCarry = 0.0
            myBalance = myBalance - owe
            TriggerServerEvent('gp-vehiclehud:refuelCharge', owe)
        end
        if newRefuel == 'hidden' and refuelState ~= 'hidden' then
            SendNUIMessage({ action = 'refuel', state = 'hidden' })
        end
    end

    while true do
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        local now = GetGameTimer()
        local dt  = (now - lastTick) / 1000.0
        lastTick  = now

        local inVeh = veh ~= 0 and not IsPedInAnyBoat(ped) and not IsPedInAnyHeli(ped)
            and not IsPedInAnyPlane(ped)
        local isDriver = inVeh and GetPedInVehicleSeat(veh, -1) == ped
        local visible = inVeh and (isDriver or Config.fadeForPassengers)

        if visible then
            showHud(true)

            -- Our cluster owns the bottom-right corner and our compass shows the
            -- street, so hide the vanilla vehicle-name / area / street readout
            -- that lives in the same spot (must be re-hidden every frame).
            HideHudComponentThisFrame(6)   -- VEHICLE_NAME
            HideHudComponentThisFrame(7)   -- AREA_NAME
            HideHudComponentThisFrame(8)   -- VEHICLE_CLASS
            HideHudComponentThisFrame(9)   -- STREET_NAME

            local fuel = ensureFuel(veh)

            -- ---- burn fuel (driver only, engine running) -----------------
            if isDriver and GetIsVehicleEngineRunning(veh) and fuel > 0 then
                local rpm  = GetVehicleCurrentRpm(veh)         -- 0..1
                local burn = (Config.baseConsumption + Config.rpmConsumption * rpm) * dt
                fuel = setFuel(veh, fuel - burn)
            end

            -- ---- fuel leak (tank ruptured by a gp-crash) -----------------
            -- Bleeds even with the engine off — a punctured tank empties itself.
            local leaking = Entity(veh).state.gpFuelLeak == true
            if isDriver and leaking and fuel > 0 then
                fuel = setFuel(veh, fuel - Config.leakRate * dt)
                if not warnedLeak then
                    warnedLeak = true
                    notify('~r~Fuel tank ruptured~s~ — you\'re leaking fuel')
                end
            end

            if fuel <= Config.lowFuelWarn and not warnedLow then
                warnedLow = true
                notify('~o~Low fuel~s~ — find a gas station')
            elseif fuel > Config.lowFuelWarn + 5 then
                warnedLow = false
            end

            -- ---- readouts -----------------------------------------------
            local mps   = GetEntitySpeed(veh)
            local conv  = Config.speedUnit == 'kmh' and MPS_TO_KMH or MPS_TO_MPH
            local disp  = math.floor(mps * conv + 0.5)
            local engine = math.max(0.0, math.min(1000.0, GetVehicleEngineHealth(veh))) / 10.0

            local heading = GetEntityHeading(veh)
            local bearing = headingToBearing(heading)

            -- gear: reverse when actually rolling backwards
            local localVel = GetEntitySpeedVector(veh, true)
            local gearNum  = GetVehicleCurrentGear(veh)
            local gear = (localVel.y < -0.5) and 'R' or (gearNum == 0 and 'N' or tostring(gearNum))

            -- street name — refreshed a couple times a second, not every frame
            streetAcc = streetAcc + dt
            if streetAcc >= 0.4 then
                streetAcc = 0
                local pos = GetEntityCoords(veh)
                local h1, h2 = GetStreetNameAtCoord(pos.x, pos.y, pos.z)
                streetStr = GetStreetNameFromHashKey(h1)
                if h2 ~= 0 then
                    streetStr = streetStr .. ' / ' .. GetStreetNameFromHashKey(h2)
                end
            end

            SendNUIMessage({
                action   = 'update',
                speed    = disp,
                speedPct = math.min(100, mps * conv / Config.maxSpeed * 100),
                unit     = Config.speedUnit == 'kmh' and 'KM/H' or 'MPH',
                gear     = gear,
                fuel     = fuel,
                lowFuel  = Config.lowFuelWarn,
                engine   = engine,
                belt     = isBelted(),
                bearing  = bearing,
                heading  = bearingLabel(bearing),
                street   = streetStr,
            })

            -- ---- refuelling: driver, near-stopped, on a forecourt ---------
            local newRefuel = 'hidden'
            if isDriver and mps <= Config.refuelSpeedMax then
                local pos = GetEntityCoords(veh)
                local _, dist = nearestStation(pos.x, pos.y)
                if dist <= Config.stationRadius then
                    newRefuel = pumpVehicle(veh, dt)
                end
            end

            settleRefuel(newRefuel)
            refuelState = newRefuel
            Wait(0)
        else
            if hudShown then showHud(false) end

            -- ---- refuelling on foot: stand next to your car at a pump -----
            local newRefuel = 'hidden'
            local pos = GetEntityCoords(ped)
            local _, dist = nearestStation(pos.x, pos.y)
            if dist <= Config.stationRadius then
                local target = GetClosestVehicle(pos.x, pos.y, pos.z, 6.0, 0, 71)
                if target ~= 0 and DoesEntityExist(target) then
                    newRefuel = pumpVehicle(target, dt)
                end
            end

            settleRefuel(newRefuel)
            refuelState = newRefuel
            Wait(newRefuel == 'hidden' and 250 or 0)   -- responsive while pumping
        end
    end
end)
