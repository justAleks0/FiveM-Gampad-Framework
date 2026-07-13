-- gp-taxi client: order an NPC cab from the phone (call the taxi contact) or the
-- radial menu. The cab drives to you, waits, then takes you to your map waypoint
-- and charges a fare on arrival. Self-contained; only depends on gamepad-core
-- (ready check) and gp-economy (fare, server side).

local active = false
local cancel = false
local cab, driver, cabBlip

local function notify(msg)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(msg)
    EndTextCommandThefeedPostTicker(false, true)
end

local function gameplayReady()
    local ok, ready = pcall(function() return exports['gamepad-core']:IsGameplayReady() end)
    return ok and ready == true
end

local function clearBlip()
    if cabBlip and DoesBlipExist(cabBlip) then RemoveBlip(cabBlip) end
    cabBlip = nil
end

-- Hard delete (used on failure / resource stop)
local function removeEntities()
    clearBlip()
    if driver and DoesEntityExist(driver) then DeleteEntity(driver) end
    if cab and DoesEntityExist(cab) then DeleteEntity(cab) end
    cab, driver = nil, nil
end

-- Let the cab drive off and hand it back to the engine to despawn cleanly
local function releaseCab()
    clearBlip()
    if driver and DoesEntityExist(driver) and cab and DoesEntityExist(cab) then
        TaskVehicleDriveWander(driver, cab, 20.0, 786603)
    end
    if driver and DoesEntityExist(driver) then SetEntityAsNoLongerNeeded(driver) end
    if cab and DoesEntityExist(cab) then SetEntityAsNoLongerNeeded(cab) end
    cab, driver = nil, nil
end

local function waypointCoords()
    if not IsWaypointActive() then return nil end
    local b = GetFirstBlipInfoId(8)   -- 8 = the player's map waypoint
    if not DoesBlipExist(b) then return nil end
    local c = GetBlipInfoIdCoord(b)
    return vector3(c.x, c.y, c.z)
end

local function fareFor(a, b)
    return math.floor(math.min(Config.FareMax, Config.FareBase + #(a - b) * Config.FarePerMeter))
end

local function endedEarly(msg)
    if msg then notify(msg) end
    releaseCab()
    active, cancel = false, false
end

local function orderTaxi()
    if active then notify('~y~A cab is already on the way.'); return end
    if not gameplayReady() or IsEntityDead(PlayerPedId()) then return end
    active, cancel = true, false

    CreateThread(function()
        local pc = GetEntityCoords(PlayerPedId())

        -- Find a road node a little way off to spawn the cab on
        local angle = math.rad(math.random(0, 359))
        local ok, nodePos, nodeHeading = GetClosestVehicleNodeWithHeading(
            pc.x + math.cos(angle) * Config.SpawnDistance,
            pc.y + math.sin(angle) * Config.SpawnDistance, pc.z, 1, 3.0, 0)
        if not ok then
            notify('~r~No road nearby for a cab to reach you.'); active = false; return
        end

        local cabModel, drvModel = joaat(Config.CabModel), joaat(Config.DriverModel)
        RequestModel(cabModel); RequestModel(drvModel)
        local dl = GetGameTimer() + 5000
        while (not HasModelLoaded(cabModel) or not HasModelLoaded(drvModel)) and GetGameTimer() < dl do Wait(50) end
        if not HasModelLoaded(cabModel) or not HasModelLoaded(drvModel) then
            notify('~r~The cab company is busy right now.'); active = false; return
        end

        cab = CreateVehicle(cabModel, nodePos.x, nodePos.y, nodePos.z, nodeHeading, true, false)
        SetVehicleOnGroundProperly(cab)
        SetEntityAsMissionEntity(cab, true, true)
        SetVehicleNumberPlateText(cab, 'GPTAXI')
        driver = CreatePedInsideVehicle(cab, 4, drvModel, -1, true, false)
        SetEntityAsMissionEntity(driver, true, true)
        SetBlockingOfNonTemporaryEvents(driver, true)
        SetPedKeepTask(driver, true)
        SetPedCanBeDraggedOut(driver, false)
        SetDriverAbility(driver, 1.0)
        SetDriverAggressiveness(driver, 0.0)
        SetModelAsNoLongerNeeded(cabModel); SetModelAsNoLongerNeeded(drvModel)

        cabBlip = AddBlipForEntity(cab)
        SetBlipSprite(cabBlip, 198)
        SetBlipColour(cabBlip, 5)
        SetBlipAsShortRange(cabBlip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName('Your Taxi')
        EndTextCommandSetBlipName(cabBlip)

        notify('~g~A cab is on the way to your location.')
        TaskVehicleDriveToCoordLongrange(driver, cab, pc.x, pc.y, pc.z, Config.DriveSpeed, 786603, Config.ArriveDist)

        -- Drive to the player (re-targeting them in case they move)
        local giveUp = GetGameTimer() + 90000
        while active and not cancel do
            if not DoesEntityExist(cab) then active = false; return end
            if IsEntityDead(PlayerPedId()) then removeEntities(); active = false; return end
            if #(GetEntityCoords(cab) - GetEntityCoords(PlayerPedId())) < Config.ArriveDist
                or GetGameTimer() > giveUp then break end
            Wait(1500)
            local np = GetEntityCoords(PlayerPedId())
            TaskVehicleDriveToCoordLongrange(driver, cab, np.x, np.y, np.z, Config.DriveSpeed, 786603, Config.ArriveDist)
        end
        if cancel then return endedEarly('~y~Taxi cancelled.') end

        notify('~g~Your cab has arrived. ~w~Hop in the back.')
        StartVehicleHorn(cab, 600, `HELDDOWN`, false)
        SetVehicleDoorsLocked(cab, 1)          -- unlocked for the player
        SetVehicleDoorsLockedForPlayer(cab, PlayerId(), false)

        -- Wait for the player to climb in. Standing at the driver's door does
        -- nothing (the driver can't be jacked), so we route them into a rear
        -- seat with a proper button prompt instead of hoping proximity-enter
        -- picks the right door.
        local waitUntil = GetGameTimer() + Config.PickupTimeout * 1000
        while active and not cancel and not IsPedInVehicle(PlayerPedId(), cab, false) do
            local ped = PlayerPedId()
            if IsEntityDead(ped) then removeEntities(); active = false; return end
            if GetGameTimer() > waitUntil then return endedEarly('~r~Your cab gave up waiting and drove off.') end
            if #(GetEntityCoords(ped) - GetEntityCoords(cab)) < 6.0 then
                BeginTextCommandDisplayHelp('STRING')
                AddTextComponentSubstringPlayerName('Press ~INPUT_CONTEXT~ to get in the taxi.')
                EndTextCommandDisplayHelp(0, false, true, -1)
                if IsControlJustPressed(0, 51) then     -- INPUT_CONTEXT (E / gamepad)
                    local seat = IsVehicleSeatFree(cab, 1) and 1 or 2   -- rear left, else rear right
                    TaskEnterVehicle(ped, cab, 15000, seat, 2.0, 1, 0)
                end
            end
            Wait(0)
        end
        if cancel then return endedEarly('~y~Taxi cancelled.') end

        -- Destination from the map waypoint
        notify('~b~Set a waypoint on the map for your destination.')
        local dest
        while active and not cancel and IsPedInVehicle(PlayerPedId(), cab, false) do
            dest = waypointCoords()
            if dest then break end
            Wait(500)
        end
        if not dest or not IsPedInVehicle(PlayerPedId(), cab, false) then
            return endedEarly('~y~Ride ended.')
        end

        local pickup = GetEntityCoords(cab)
        notify('~g~En route to your destination.')
        TaskVehicleDriveToCoordLongrange(driver, cab, dest.x, dest.y, dest.z, Config.DriveSpeed + 8.0, 786603, Config.DropoffDist)

        while active and IsPedInVehicle(PlayerPedId(), cab, false) do
            if #(GetEntityCoords(cab) - dest) < Config.DropoffDist then break end
            Wait(500)
        end

        if IsPedInVehicle(PlayerPedId(), cab, false) then
            local fare = fareFor(pickup, dest)
            TriggerServerEvent('gp-taxi:charge', fare)
            notify(('~g~You have arrived.~w~  Fare: ~y~$%d'):format(fare))
        else
            notify('~y~You left the cab.')
        end

        Wait(1200)
        releaseCab()
        active = false
    end)
end

AddEventHandler('gp-taxi:order', orderTaxi)
AddEventHandler('gp-taxi:cancel', function() if active then cancel = true end end)
RegisterCommand('taxi', function() orderTaxi() end, false)

-- Radial-menu entry (optional; only if gp-radial is running)
CreateThread(function()
    Wait(500)
    pcall(function()
        exports['gp-radial']:AddProvider(function()
            if active then return { { label = 'Cancel Taxi', event = 'gp-taxi:cancel' } } end
            return { { label = 'Order Taxi', event = 'gp-taxi:order' } }
        end)
    end)
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then removeEntities() end
end)
