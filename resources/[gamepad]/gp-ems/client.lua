-- gp-ems: AI ambulance & medical rescue instead of an instant respawn.
--
-- When the player dies they are NOT auto-respawned. Instead:
--   1. They lie there (ragdoll + blood from gp-ragdoll / gp-blood play out).
--   2. An ambulance with two paramedics spawns at the EMS station and drives
--      itself to the body.
--   3. The medics dismount and walk over.
--   4. The player is loaded into the ambulance (short fade covers the lift).
--   5. The ambulance drives to the hospital bay.
--   6. The player is carried inside and laid in a recovery bed (short fade).
--   7. They heal up in the bed, then get up — good as new.
--
-- Every travelling leg has a timeout, and the whole thing is wrapped so any
-- failure falls through to "you wake up healed in the bed". The player is never
-- left stuck dead.
--
-- Placeable points (Admin menu -> Points Editor): ems_station, hospital_park,
-- hospital_bed. Until placed, the defaults in config.lua are used.

-- ---------------------------------------------------------------------------
-- Point overrides from gp-admin
-- ---------------------------------------------------------------------------

local overrides = {}
RegisterNetEvent('gp-admin:overrides', function(ov) overrides = ov or {} end)

local function getPoint(key)
    local o = overrides[key]
    if o and o.x then return o end
    return EmsConfig.Defaults[key]
end

-- ---------------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------------

local function waitUntil(pred, timeout, step)
    step = step or 100
    local deadline = GetGameTimer() + timeout
    while GetGameTimer() < deadline do
        if pred() then return true end
        Wait(step)
    end
    return false
end

local function loadModel(hash)
    if not IsModelInCdimage(hash) then return false end
    RequestModel(hash)
    return waitUntil(function() return HasModelLoaded(hash) end, 6000, 50)
end

local function loadAnim(dict)
    RequestAnimDict(dict)
    return waitUntil(function() return HasAnimDictLoaded(dict) end, 3000, 50)
end

local function fadeOut(ms)
    DoScreenFadeOut(ms)
    waitUntil(function() return IsScreenFadedOut() end, ms + 400, 0)
end

local function fadeIn(ms)
    DoScreenFadeIn(ms)
    waitUntil(function() return IsScreenFadedIn() end, ms + 400, 0)
end

local function dist(a, b)
    return #(a - b)
end

-- On-screen status line drawn along the bottom during a rescue.
local statusText = ''
local function setStatus(s) statusText = s or '' end

CreateThread(function()
    while true do
        if statusText ~= '' then
            SetTextFont(4)
            SetTextScale(0.5, 0.5)
            SetTextCentre(true)
            SetTextColour(255, 255, 255, 220)
            SetTextDropShadow()
            BeginTextCommandDisplayText('STRING')
            AddTextComponentSubstringPlayerName(statusText)
            EndTextCommandDisplayText(0.5, 0.86)
            Wait(0)
        else
            Wait(200)
        end
    end
end)

-- ---------------------------------------------------------------------------
-- Scene bookkeeping (so we can always clean up)
-- ---------------------------------------------------------------------------

local scene = { amb = nil, driver = nil, bed = nil, blip = nil }
local busy  = false

-- Scripted "downed" state. The player is technically ALIVE (so the game never
-- locks the pause menu / map / camera the way the native death state does), but
-- held limp and unable to act until the medics get them to a bed.
local downed        = false
local ragdollDowned = false
local clearing      = false   -- siren is running: shove traffic aside while true

-- Controls blocked while downed. Deliberately EXCLUDES pause (199/200), the map
-- and camera look — the entire point of leaving the death state is that those
-- keep working; we only stop the player acting and moving.
local DOWNED_DISABLE = {
    21, 22, 24, 25, 37, 44, 45, 47, 58,   -- sprint, jump, attack, aim, wheel, cover, reload, weapons
    140, 141, 142, 143, 257, 263, 264,    -- melee / attack variants
    23, 75,                               -- enter / exit vehicle
    30, 31, 32, 33, 34, 35,               -- movement axes
}

local function delEntity(e)
    if e and DoesEntityExist(e) then
        SetEntityAsMissionEntity(e, true, true)
        DeleteEntity(e)
    end
end

local function cleanupScene()
    clearing = false
    if scene.blip and DoesBlipExist(scene.blip) then RemoveBlip(scene.blip) end
    delEntity(scene.bed)
    -- Let the crew and truck drive off, then bin them a little later so they
    -- don't pop out of existence in front of the player.
    local amb, driver = scene.amb, scene.driver
    CreateThread(function()
        if driver and DoesEntityExist(driver) and amb and DoesEntityExist(amb) then
            TaskVehicleDriveWander(driver, amb, 15.0, 786603)
        end
        Wait(15000)
        delEntity(driver)
        delEntity(amb)
    end)
    scene = { amb = nil, driver = nil, bed = nil, blip = nil }
end

-- ---------------------------------------------------------------------------
-- Sequence steps
-- ---------------------------------------------------------------------------

local function spawnResponse(station)
    if not loadModel(EmsConfig.AmbulanceModel) then return end
    local amb = CreateVehicle(EmsConfig.AmbulanceModel,
        station.x, station.y, station.z, station.h or 0.0, true, false)
    SetVehicleOnGroundProperly(amb)
    SetEntityAsMissionEntity(amb, true, true)
    SetVehicleSiren(amb, true)
    SetVehicleHasMutedSirens(amb, false)
    SetVehicleEngineOn(amb, true, true, false)
    -- Keep the rescue vehicle drivable through knocks: no explosion, no dead engine.
    SetVehicleStrong(amb, true)
    SetEntityProofs(amb, false, false, false, false, false, false, true, false)
    SetVehicleEngineCanDegrade(amb, false)
    SetVehicleWheelsCanBreak(amb, false)
    scene.amb = amb

    if loadModel(EmsConfig.MedicModel) then
        scene.driver = CreatePedInsideVehicle(amb, 26, EmsConfig.MedicModel, -1, true, false)
        for _, m in ipairs({ scene.driver }) do
            if m and DoesEntityExist(m) then
                SetEntityAsMissionEntity(m, true, true)
                SetBlockingOfNonTemporaryEvents(m, true)
                SetPedKeepTask(m, true)
                SetPedCanBeTargetted(m, false)
                -- The medic must survive the whole rescue — a crash, gunfire or the
                -- ambulance flipping used to kill him and strand the sequence.
                SetEntityInvincible(m, true)
                SetPedCanRagdoll(m, false)
                SetPedCanBeKnockedOffVehicle(m, 1)
                SetPedSuffersCriticalHits(m, false)
                SetPedDiesWhenInjured(m, false)
                SetEntityProofs(m, true, true, true, true, true, true, true, true)
            end
        end
        if scene.driver and DoesEntityExist(scene.driver) then
            SetDriverAbility(scene.driver, 1.0)          -- skilled: keeps it on the road
            SetDriverAggressiveness(scene.driver, 0.5)   -- urgent but not reckless
        end
    end

    SetModelAsNoLongerNeeded(EmsConfig.AmbulanceModel)
    SetModelAsNoLongerNeeded(EmsConfig.MedicModel)

    scene.blip = AddBlipForEntity(amb)
    SetBlipSprite(scene.blip, 61)
    SetBlipColour(scene.blip, 1)
    SetBlipAsShortRange(scene.blip, false)
end

-- Cars we've recently eased aside, so we don't re-issue the pull-over every tick.
-- (Spamming temp actions is exactly what turns a road into a pile-up: the cars
-- never get to finish the move, so they just jam against the truck.) Keyed by
-- vehicle handle -> earliest gametime we may nudge that car again.
local nudged = {}

-- Ease ONLY the car(s) directly in the ambulance's nose out of the way — a tight
-- cone a few metres ahead, each car at most once every few seconds. Anything
-- wider or more frequent walls the truck in with the very cars it's passing.
local function clearPathAhead()
    if not scene.amb or not DoesEntityExist(scene.amb) then return end
    local ac  = GetEntityCoords(scene.amb)
    local fwd = GetEntityForwardVector(scene.amb)
    local now = GetGameTimer()
    for _, veh in ipairs(GetGamePool('CVehicle')) do
        if veh ~= scene.amb and DoesEntityExist(veh) then
            local to = GetEntityCoords(veh) - ac
            local d  = #(to)
            if d > 3.5 and d < EmsConfig.ClearPathRadius then
                local ahead = (to.x * fwd.x + to.y * fwd.y) / d   -- 1.0 = dead ahead
                if ahead > 0.7 and (not nudged[veh] or now >= nudged[veh]) then
                    local drv = GetPedInVehicleSeat(veh, -1)
                    if drv ~= 0 and DoesEntityExist(drv) and not IsPedAPlayer(drv) then
                        TaskVehicleTempAction(drv, veh, 7, 2000)  -- ease right, then resume
                        nudged[veh] = now + 5000
                    end
                end
            end
        end
    end
end

-- Runs only while the ambulance is driving, gated on `clearing`. Clears the
-- recently-nudged set once it stops so it can't grow unbounded.
CreateThread(function()
    while true do
        if clearing and scene.amb and DoesEntityExist(scene.amb) then
            clearPathAhead()
            Wait(500)
        else
            if next(nudged) then nudged = {} end
            Wait(600)
        end
    end
end)

-- A medic physically carries the (limp) player to a point. The player is
-- attached in front of the medic and both play a carry animation while the medic
-- walks there on the navmesh, re-pathing if it snags. Gives up after a while so a
-- bad route can't hang the rescue — the caller then just places the player.
local function carryPlayerTo(medic, x, y, z)
    local p = PlayerPedId()
    ragdollDowned = false
    ClearPedTasksImmediately(p)
    ClearPedTasksImmediately(medic)

    -- The player rides attached in front of the medic, limp.
    local o, r = EmsConfig.CarryOffset, EmsConfig.CarryRot
    AttachEntityToEntity(p, medic, 0, o.x, o.y, o.z, r.x, r.y, r.z,
        false, false, false, true, 2, true)
    if loadAnim(EmsConfig.CarryPlayerAnim.dict) then
        TaskPlayAnim(p, EmsConfig.CarryPlayerAnim.dict, EmsConfig.CarryPlayerAnim.clip,
            8.0, -8.0, -1, 1, 0, false, false, false)
    end

    -- Walk the medic there with plain locomotion. Issue the move task ONCE and
    -- do NOT layer a carry animation on the medic — an upper-body clip cancels the
    -- nav task, which made the medic either freeze or shuffle back and forth.
    SetPedPathCanUseClimbovers(medic, true)
    TaskFollowNavMeshToCoord(medic, x, y, z, EmsConfig.CarryWalkSpeed, 20000, 1.5, false, 0.0)

    local deadline  = GetGameTimer() + 20000
    local lastPos   = GetEntityCoords(medic)
    local lastMoveT = GetGameTimer()
    while GetGameTimer() < deadline do
        if not DoesEntityExist(medic) then break end
        local mc = GetEntityCoords(medic)
        if #(mc - vector3(x, y, z)) < 2.0 then break end        -- close enough
        if #(mc - lastPos) > 0.35 then
            lastPos = mc; lastMoveT = GetGameTimer()
        elseif GetGameTimer() - lastMoveT > 2500 then
            break                                               -- can't get nearer; stop here
        end
        Wait(200)
    end

    DetachEntity(p, true, false)
    if DoesEntityExist(medic) then ClearPedTasks(medic) end
end

-- Lay the patient in the BACK of the ambulance (on a stretcher), attached so
-- they ride along, instead of sitting upright in the front passenger seat.
local function loadPatientIntoAmbulance(p)
    local o, r = EmsConfig.AmbulanceBayOffset, EmsConfig.AmbulanceBayRot
    FreezeEntityPosition(p, false)
    AttachEntityToEntity(p, scene.amb, 0,
        o.x, o.y, o.z, r.x, r.y, r.z,
        false, false, false, true, 2, true)
    if loadAnim(EmsConfig.PatientAnim.dict) then
        TaskPlayAnim(p, EmsConfig.PatientAnim.dict, EmsConfig.PatientAnim.clip,
            2.0, 2.0, -1, 1, 0, false, false, false)
    end
end

local function placeInBed(bedPt)
    local p = PlayerPedId()

    if EmsConfig.BedProp and loadModel(EmsConfig.BedProp) then
        scene.bed = CreateObject(EmsConfig.BedProp,
            bedPt.x, bedPt.y, bedPt.z - EmsConfig.BedPropZDrop, true, true, false)
        SetEntityHeading(scene.bed, bedPt.h or 0.0)
        PlaceObjectOnGroundProperly(scene.bed)
        FreezeEntityPosition(scene.bed, true)
        SetModelAsNoLongerNeeded(EmsConfig.BedProp)
    end

    local bedZ = bedPt.z
    if scene.bed and DoesEntityExist(scene.bed) then
        bedZ = GetEntityCoords(scene.bed).z + EmsConfig.BedLieHeight
    end

    DetachEntity(p, true, false)          -- off the ambulance stretcher first
    SetEntityCoords(p, bedPt.x, bedPt.y, bedZ, false, false, false, false)
    SetEntityHeading(p, bedPt.h or 0.0)
    FreezeEntityPosition(p, true)

    if loadAnim(EmsConfig.PatientAnim.dict) then
        TaskPlayAnim(p, EmsConfig.PatientAnim.dict, EmsConfig.PatientAnim.clip,
            2.0, 2.0, -1, 1, 0, false, false, false)
    end

    SetEntityHealth(p, math.floor(EmsConfig.ReviveHealth * 0.6))
end

local function recoverInBed()
    local p     = PlayerPedId()
    local dur   = EmsConfig.RecoverSeconds * 1000
    local start = GetGameTimer()
    local from  = GetEntityHealth(p)

    while GetGameTimer() - start < dur do
        local t = (GetGameTimer() - start) / dur
        SetEntityHealth(p, math.floor(from + (EmsConfig.ReviveHealth - from) * t))
        setStatus(('~b~Recovering...  %d%%'):format(math.floor(t * 100)))
        Wait(200)
    end
    SetEntityHealth(p, EmsConfig.ReviveHealth)
end

local endDowned  -- fwd decl; defined with the downed-state helpers below

local function wakeUp(bedPt)
    local p = PlayerPedId()
    ClearPedTasksImmediately(p)
    DetachEntity(p, true, false)
    delEntity(scene.bed); scene.bed = nil
    FreezeEntityPosition(p, false)
    SetEntityCollision(p, true, true)
    -- Stand up BESIDE the bed, not on top of it: step to the bed's right-hand
    -- side. Right vector for heading h is (cos h, sin h).
    local rad = math.rad(bedPt.h or 0.0)
    local off = EmsConfig.WakeSideOffset or 1.0
    SetEntityCoords(p, bedPt.x + math.cos(rad) * off, bedPt.y + math.sin(rad) * off, bedPt.z,
        false, false, false, false)
    SetEntityHeading(p, bedPt.h or 0.0)
    ClearPedBloodDamage(p)
    SetEntityHealth(p, EmsConfig.ReviveHealth)
    if endDowned then endDowned() end        -- alive, control back, lock cleared
    SetPlayerControl(PlayerId(), true, 0)
    SetBigmapActive(false, false)
    setStatus('')
    -- Let other resources refresh against the "new" body (phone portrait etc.)
    TriggerEvent('gamepad:playerSpawned')
end

-- The bed half of the sequence, shared by the normal flow and the fallback.
-- No fades — the carry and lie-down are shown.
local function bedRecovery(bedPt)
    placeInBed(bedPt)
    recoverInBed()
    wakeUp(bedPt)
end

-- While the player lies waiting, blow the minimap up to the expanded view,
-- draw a GPS route to the ambulance, and keep a live distance/ETA readout on
-- screen so they can see where help is and how far off it is.
local function beginMapFocus()
    SetBigmapActive(true, false)
    if scene.blip and DoesBlipExist(scene.blip) then
        SetBlipRoute(scene.blip, true)
        SetBlipRouteColour(scene.blip, 1) -- red route to the ambulance
    end
end

local function endMapFocus()
    SetBigmapActive(false, false)
    if scene.blip and DoesBlipExist(scene.blip) then
        SetBlipRoute(scene.blip, false)
    end
end

-- Wait for the ambulance to actually reach the patient. NO time limit — the
-- crew take as long as they need. If the truck stops making progress it re-routes
-- (and rights itself if flipped) so it can't quietly give up. Returns true once
-- it arrives, or false only if the truck/driver is destroyed (then we bail to a
-- bed recovery rather than wait forever on nothing).
local function waitForArrival(dc)
    local smooth   = EmsConfig.DriveSpeed * 0.5   -- smoothed speed => a steady ETA
    local lastPos  = GetEntityCoords(scene.amb)
    local lastMove = GetGameTimer()
    local bestDist = dist(lastPos, dc)            -- closest the truck has managed
    local bestAt   = GetGameTimer()
    while true do
        if not scene.amb or not DoesEntityExist(scene.amb) then return false end
        if not scene.driver or not DoesEntityExist(scene.driver) or IsEntityDead(scene.driver) then
            return false
        end

        SetBigmapActive(true, false)              -- re-assert: the game auto-collapses it
        local ac = GetEntityCoords(scene.amb)
        local d  = dist(ac, dc)
        if d < EmsConfig.ArriveRadius then return true end

        -- A car can't reach everywhere. Track the closest approach; if it can't
        -- get any nearer for a while, it's parked as close as the roads allow —
        -- the medics finish on foot from here. BUT only hand off on foot once the
        -- truck is genuinely CLOSE: while it's still far, "no progress" means it's
        -- stuck in traffic / hunting an off-ramp, so we keep re-routing (below)
        -- rather than making the crew hike a block. A much longer last-resort timer
        -- still frees a truly unreachable spot.
        if d < bestDist - 1.0 then bestDist = d; bestAt = GetGameTimer() end
        local patience = (d < EmsConfig.OnFootMaxDist) and EmsConfig.OnFootAfterMs or EmsConfig.FarStuckMs
        if GetGameTimer() - bestAt > patience then return true end

        -- Stall recovery: made progress? reset the timer. Stuck too long? unflip
        -- it if needed and re-issue the route so it keeps coming.
        if #(ac - lastPos) > 2.0 then
            lastPos = ac; lastMove = GetGameTimer()
        elseif GetGameTimer() - lastMove > EmsConfig.StallRetaskMs then
            if not IsVehicleOnAllWheels(scene.amb) then SetVehicleOnGroundProperly(scene.amb) end
            TaskVehicleDriveToCoordLongrange(scene.driver, scene.amb, dc.x, dc.y, dc.z,
                EmsConfig.DriveSpeed, EmsConfig.DriveStyle, EmsConfig.ArriveRadius * 0.6)
            lastMove = GetGameTimer()
        end

        local spd = GetEntitySpeed(scene.amb)     -- m/s
        smooth = smooth * 0.7 + spd * 0.3
        -- Road is longer than the straight line, so pad the distance for the ETA,
        -- and floor the speed so red lights / stalls don't spike it.
        local eta = (d * 1.4) / math.max(smooth, 6.0)
        setStatus(('~y~Ambulance en route   —   %dm   •   ETA ~%ds'):format(
            math.floor(d), math.ceil(eta)))
        Wait(200)
    end
end

-- Walk the medics to the patient — however far the truck had to stop short. They
-- re-path if they snag on geometry, and take as long as they need (up to a
-- generous cap so a truly unreachable spot still eventually loads). Returns true
-- once a medic is beside the patient.
local function waitForMedics(dc)
    local medics = {}
    for _, m in ipairs({ scene.driver }) do
        if m and DoesEntityExist(m) then medics[#medics + 1] = m end
    end
    if #medics == 0 then return false end

    local deadline = GetGameTimer() + EmsConfig.MedicApproachTimeout
    local lastPos, lastMove = {}, {}
    for i, m in ipairs(medics) do
        lastPos[i]  = GetEntityCoords(m)
        lastMove[i] = GetGameTimer()
        TaskGoToEntity(m, PlayerPedId(), -1, 1.2, 2.0, 1073741824, 0)
    end

    while GetGameTimer() < deadline do
        local pc = GetEntityCoords(PlayerPedId())
        for i, m in ipairs(medics) do
            if DoesEntityExist(m) and not IsEntityDead(m) then
                if dist(GetEntityCoords(m), pc) < 2.5 then return true end
                local mc = GetEntityCoords(m)
                if #(mc - lastPos[i]) > 1.5 then
                    lastPos[i] = mc; lastMove[i] = GetGameTimer()
                elseif GetGameTimer() - lastMove[i] > EmsConfig.StallRetaskMs then
                    TaskGoToEntity(m, PlayerPedId(), -1, 1.2, 2.0, 1073741824, 0)
                    lastMove[i] = GetGameTimer()
                end
            end
        end
        Wait(250)
    end
    return false
end

local function setDownedMenuLock(state)
    pcall(function() exports['gamepad-core']:SetMenuOpen('gp-ems', state) end)
end

-- Persistent "downed" driver: while active, keep the body limp on the ground
-- and block acting/moving — but never touch pause/map/camera. Gated on `downed`
-- so it costs nothing when no rescue is running.
CreateThread(function()
    while true do
        if downed then
            local ped = PlayerPedId()
            if ragdollDowned and not IsPedRagdoll(ped) then
                SetPedToRagdoll(ped, 1500, 1500, 0, false, false, false)
            end
            for _, c in ipairs(DOWNED_DISABLE) do DisableControlAction(0, c, true) end
            Wait(0)
        else
            Wait(200)
        end
    end
end)

-- Wait for the death ragdoll to come to rest before we take over. A normal
-- death settles almost instantly; a crash that flings the body through the
-- windscreen keeps flying/tumbling for a while — we let that whole arc play out
-- (natural euphoria physics from gp-ragdoll) so it never freezes mid-air. Also
-- covers the brief dead window gp-ragdoll / gp-blood need to catch the death.
local function waitForBodyToSettle()
    local cap = GetGameTimer() + EmsConfig.SettleMaxMs
    local calmSince = nil
    while GetGameTimer() < cap do
        local ped = PlayerPedId()
        if not IsEntityDead(ped) then return end
        local restless = IsEntityInAir(ped) or IsPedFalling(ped) or GetEntitySpeed(ped) > 1.2
        if restless then
            calmSince = nil
        else
            if not calmSince then calmSince = GetGameTimer() end
            if GetGameTimer() - calmSince >= EmsConfig.SettleQuietMs then return end
        end
        Wait(50)
    end
end

-- Leave the native death state and hold the player in the scripted downed state
-- instead. Being technically alive is what keeps the pause menu, map and camera
-- working — and stops that state leaking after recovery.
local function becomeDowned(dc, h)
    NetworkResurrectLocalPlayer(dc.x, dc.y, dc.z, h, true, false)
    local p = PlayerPedId()
    SetEntityInvincible(p, true)          -- can't be re-killed mid-rescue
    SetEntityHealth(p, math.floor(EmsConfig.ReviveHealth * 0.5))
    ragdollDowned = true
    downed = true
    setDownedMenuLock(true)               -- keep phone/radial/admin from opening
    SetPedToRagdoll(p, 2000, 2000, 0, false, false, false)
end

-- End the downed state and hand full control back. Safe to call repeatedly.
-- (Assigns the forward-declared `endDowned` so wakeUp above can see it.)
endDowned = function()
    downed = false
    ragdollDowned = false
    setDownedMenuLock(false)
    local p = PlayerPedId()
    SetEntityInvincible(p, false)
    SetPlayerControl(PlayerId(), true, 0)
end

local function runEmsInner()
    local station = getPoint('ems_station')
    local park    = getPoint('hospital_park')
    local bedPt   = getPoint('hospital_bed')

    -- Let the death ragdoll finish flying/tumbling first (crash yeet), THEN read
    -- where the body actually came to rest — not where it died mid-flight.
    waitForBodyToSettle()
    local dc = GetEntityCoords(PlayerPedId())
    local h  = GetEntityHeading(PlayerPedId())

    -- Come out of the death state at the resting spot; lie downed (alive).
    becomeDowned(dc, h)
    Wait(EmsConfig.BleedOutSeconds * 1000)

    setStatus('~r~Ambulance dispatched...')
    spawnResponse(station)

    -- No truck/crew? Skip straight to waking up healed in the bed.
    if not scene.amb or not scene.driver or not DoesEntityExist(scene.driver) then
        bedRecovery(bedPt)
        return
    end

    -- Drive to the body — siren clears traffic, minimap expands, live ETA shows.
    setStatus('~y~Ambulance en route')
    beginMapFocus()
    clearing = true
    TaskVehicleDriveToCoordLongrange(scene.driver, scene.amb, dc.x, dc.y, dc.z,
        EmsConfig.DriveSpeed, EmsConfig.DriveStyle, EmsConfig.ArriveRadius * 0.6)
    local arrived = waitForArrival(dc)
    endMapFocus()

    -- Lost the truck or crew? Don't wait forever on nothing — recover in bed.
    if not arrived then
        clearing = false
        bedRecovery(bedPt)
        return
    end

    -- Medics dismount and walk to the patient — however far the truck had to stop
    -- short. They re-path if they snag, and take as long as they need.
    setStatus('~y~Paramedic reaching you')
    TaskLeaveVehicle(scene.driver, scene.amb, 0)
    Wait(1000)
    waitForMedics(dc)
    Wait(500)

    -- The medic picks the player up and carries them to the back of the ambulance.
    setStatus('~y~Carrying you to the ambulance')
    local carrier = scene.driver
    if carrier and DoesEntityExist(carrier) then
        local rear = GetOffsetFromEntityInWorldCoords(scene.amb, 0.0, -3.2, 0.0)
        carryPlayerTo(carrier, rear.x, rear.y, rear.z)
    end
    -- Lay the patient in the back and put the driver back at the wheel.
    ragdollDowned = false
    local p = PlayerPedId()
    ClearPedTasksImmediately(p)
    if DoesEntityExist(scene.driver) then SetPedIntoVehicle(scene.driver, scene.amb, -1) end
    loadPatientIntoAmbulance(p)

    -- Drive to the hospital bay
    setStatus('~y~En route to hospital')
    TaskVehicleDriveToCoordLongrange(scene.driver, scene.amb, park.x, park.y, park.z,
        EmsConfig.DriveSpeed, EmsConfig.DriveStyle, 6.0)
    waitUntil(function()
        return DoesEntityExist(scene.amb)
            and dist(GetEntityCoords(scene.amb), vector3(park.x, park.y, park.z)) < 8.0
    end, EmsConfig.DriveToHospitalTimeout, 250)
    clearing = false

    -- A medic gets the player out of the ambulance and carries them to the bed.
    setStatus('~y~Carrying you inside')
    local carrier2 = scene.driver
    if carrier2 and DoesEntityExist(carrier2) then
        TaskLeaveVehicle(carrier2, scene.amb, 0)
        Wait(1600)
        DetachEntity(PlayerPedId(), true, false)
        carryPlayerTo(carrier2, bedPt.x, bedPt.y, bedPt.z)
    end

    -- Laid in the bed, heal, get up
    bedRecovery(bedPt)
end

local function runEms()
    local ok, err = pcall(runEmsInner)
    if not ok then
        print('[gp-ems] rescue error, reviving at bed: ' .. tostring(err))
        pcall(function()
            local bedPt = getPoint('hospital_bed')
            local p = PlayerPedId()
            NetworkResurrectLocalPlayer(bedPt.x, bedPt.y, bedPt.z, bedPt.h or 0.0, true, false)
            ClearPedTasksImmediately(p)
            DetachEntity(p, true, false)
            FreezeEntityPosition(p, false)
            SetEntityCollision(p, true, true)
            ClearPedBloodDamage(p)
            SetEntityHealth(p, EmsConfig.ReviveHealth)
            endDowned()
            SetBigmapActive(false, false)
            setStatus('')
            DoScreenFadeIn(600)
            TriggerEvent('gamepad:playerSpawned')
        end)
    end

    -- Whatever path we took, hand a clean state back: downed state ended, control
    -- on, not frozen, collision on, minimap normal, screen visible. Backstop for
    -- the "no menus / no pause / no map after recovery" class of bug.
    clearing = false
    endDowned()
    local pp = PlayerPedId()
    DetachEntity(pp, true, false)
    SetBigmapActive(false, false)
    FreezeEntityPosition(pp, false)
    SetEntityCollision(pp, true, true)
    SetPlayerControl(PlayerId(), true, 0)
    if not IsScreenFadedIn() then DoScreenFadeIn(400) end

    cleanupScene()
    busy = false
end

-- ---------------------------------------------------------------------------
-- Death watcher
-- ---------------------------------------------------------------------------

CreateThread(function()
    -- Don't fight the game's own auto-spawn if spawnmanager is present.
    pcall(function() exports.spawnmanager:setAutoSpawn(false) end)
    -- Keep the screen visible on death so the player watches the response.
    SetFadeOutAfterDeath(false)
    -- Grab whatever points the admin has already placed.
    TriggerServerEvent('gp-admin:requestOverrides')

    local wasDead = false
    while true do
        local dead = IsEntityDead(PlayerPedId())
        if dead and not wasDead and not busy then
            busy = true
            CreateThread(runEms)
        end
        wasDead = dead
        Wait(300)
    end
end)

-- Safety net: once no rescue is running and the player is up, they must have
-- control. If any step (a disabled control at load, an interrupted sequence)
-- left it off, turn it back on. This is what guarantees pause/map/menus work
-- again after recovery even if something upstream misbehaved.
CreateThread(function()
    while true do
        Wait(750)
        if not busy and not IsEntityDead(PlayerPedId()) then
            if downed then endDowned() end   -- never leave the downed state latched when idle
            if not IsPlayerControlOn(PlayerId()) then
                SetPlayerControl(PlayerId(), true, 0)
                SetBigmapActive(false, false)
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if scene.blip and DoesBlipExist(scene.blip) then RemoveBlip(scene.blip) end
    delEntity(scene.bed)
    delEntity(scene.driver)
    delEntity(scene.amb)
end)
