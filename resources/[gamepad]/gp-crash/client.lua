-- gp-crash: make car crashes hurt.
--
-- Vanilla FiveM lets you ram a wall at 120 and drive off with a scratch. This
-- reads how hard you hit something each frame and turns a real impact into real
-- consequences:
--
--   * Deformation & damage — every car you enter gets its crumple/damage
--     handling multiplied up, so panels fold and engines die from hits.
--   * Seatbelt — buckle up (D-pad Down / 'B') or a hard stop throws you through
--     the windscreen. Belted, the belt eats most of the hit.
--   * Injury — the impact is applied to YOU as damage, which feeds straight into
--     gp-blood (wounds) and gp-ems (bleed-out → ambulance) if they're running.
--   * Dead engine — a bad enough hit kills the motor for good; no magic restart.
--   * Feel — camera shake/whip, screen blur and controller rumble scaled to how
--     hard you hit.
--
-- No dependencies. It only ever damages the LOCAL player and the vehicle they're
-- driving, so it stays out of the death/respawn flow that gamepad-core owns.

-- ---------------------------------------------------------------------------
-- Seatbelt
-- ---------------------------------------------------------------------------

local belted = false

local function notify(msg)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(msg)
    EndTextCommandThefeedPostTicker(false, false)
end

local function setBelt(on, ped)
    belted = on
    -- CPED_CONFIG_FLAG_WillFlyThroughWindscreen (32): true = the engine will
    -- launch an unbelted ped out of the seat on a hard frontal hit. Belt on =
    -- flag off = you stay put.
    SetPedConfigFlag(ped, 32, not on)
    notify(on and '~g~Seatbelt fastened' or '~r~Seatbelt off')
    if Config.rumble and not IsInputDisabled(2) then SetPadShake(0, 90, 60) end
end

-- Keyboard binding (rebindable in Settings > Key Bindings). +command fires on
-- key-down; we just toggle.
RegisterCommand('+gpbelt', function()
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then setBelt(not belted, ped) end
end, false)
RegisterCommand('-gpbelt', function() end, false)
RegisterKeyMapping('+gpbelt', 'Toggle seatbelt', 'keyboard', 'B')

-- Let other resources (e.g. gp-vehiclehud's seatbelt indicator) read belt state.
exports('IsBelted', function() return belted end)

-- ---------------------------------------------------------------------------
-- Per-vehicle handling: crumple harder, break easier
-- ---------------------------------------------------------------------------

local tunedVehicles = {}  -- [handle] = true, so we only tune each car once

local function tuneHandling(veh)
    if not Config.applyHandling or tunedVehicles[veh] then return end
    tunedVehicles[veh] = true
    SetVehicleHandlingFloat(veh, 'CHandlingData', 'fDeformationDamageMult', Config.deformationMult)
    SetVehicleHandlingFloat(veh, 'CHandlingData', 'fCollisionDamageMult',   Config.collisionMult)
    SetVehicleHandlingFloat(veh, 'CHandlingData', 'fEngineDamageMult',      Config.engineDamageMult)
    SetVehicleHandlingFloat(veh, 'CHandlingData', 'fWeaponDamageMult',      Config.weaponDamageMult)
end

-- ---------------------------------------------------------------------------
-- Dead engines stay dead
-- ---------------------------------------------------------------------------

local wreckedEngines = {}  -- [handle] = true; the game keeps trying to restart,
                           -- so we keep shutting these off every frame.

local function killEngine(veh)
    wreckedEngines[veh] = true
    if Config.engineSmoke then
        -- Trashed but not annihilated: a negative-health engine can't turn over
        -- (so no magic restart) yet still pours black smoke as it fails. The
        -- undriveable flag pins it — you're going nowhere without a tow.
        SetVehicleEngineHealth(veh, -250.0)
    else
        SetVehicleEngineHealth(veh, -4000.0)
        SetVehicleEngineOn(veh, false, true, true)
    end
    SetVehicleUndriveable(veh, true)
end

-- ---------------------------------------------------------------------------
-- Ejection: unbelted + fast enough = through the windscreen
-- ---------------------------------------------------------------------------

-- Physics point of a seatbelt: the car stops on the wall, but the unbelted body
-- keeps the car's pre-crash speed and carries on — straight out the front glass.
-- We reproduce that: shatter the windscreen, pop the ragdolling body out onto/
-- past the hood, and launch it forward at (most of) the speed it was doing.
local function ejectThroughWindscreen(ped, veh, preSpeed)
    SmashVehicleWindow(veh, 6)  -- 6 = front windscreen

    local dir = GetEntityForwardVector(veh)              -- direction of travel
    local out = GetOffsetFromEntityInWorldCoords(veh, 0.0, 1.6, 0.4)  -- onto the hood

    ClearPedTasksImmediately(ped)
    SetEntityCoordsNoOffset(ped, out.x, out.y, out.z, false, false, false)
    SetPedToRagdoll(ped, 5000, 5000, 0, false, false, false)

    local launch = preSpeed * Config.ejectLaunch
    SetEntityVelocity(ped, dir.x * launch, dir.y * launch, 2.5 + launch * 0.12)

    if Config.rumble and not IsInputDisabled(2) then SetPadShake(0, 500, 255) end
end

-- ---------------------------------------------------------------------------
-- Feedback layer
-- ---------------------------------------------------------------------------

local function crashFeedback(severity)  -- severity: 1 minor, 2 major, 3 severe
    if Config.rumble and not IsInputDisabled(2) then
        SetPadShake(0, 200 + severity * 120, math.min(80 + severity * 60, 255))
    end
    if Config.camShake then
        local shake = severity >= 3 and 'LARGE_EXPLOSION_SHAKE'
            or severity == 2 and 'MEDIUM_EXPLOSION_SHAKE' or 'ROAD_VIBRATION_SHAKE'
        ShakeGameplayCam(shake, severity >= 3 and 1.2 or 0.6)
    end
    if Config.screenBlur and severity >= 2 then
        -- Brief disorientation: blur fades in on the hit, then back out.
        TriggerScreenblurFadeIn(200.0)
        SetTimeout(severity >= 3 and 2200 or 1200, function()
            TriggerScreenblurFadeOut(400.0)
        end)
    end
end

-- ---------------------------------------------------------------------------
-- Destruction layer: turn a hit into visible + functional wreckage
-- ---------------------------------------------------------------------------

-- Cars only expose wheels at these indices (0/1 front, 4/5 rear, 2/3 on 6-wheelers).
local WHEEL_IDX = { 0, 1, 4, 5, 2, 3 }

local function burstTyres(veh, n)
    -- Blow n distinct tyres, front/rear-weighted random. Flat-on-rim so you
    -- feel it in the handling, not just see it.
    local order = { table.unpack(WHEEL_IDX) }
    for i = #order, 2, -1 do
        local j = math.random(i)
        order[i], order[j] = order[j], order[i]
    end
    for i = 1, math.min(n, #order) do
        if not IsVehicleTyreBurst(veh, order[i], false) then
            SetVehicleTyreBurst(veh, order[i], true, 1000.0)
        end
    end
end

-- dir = the vehicle-local velocity just before impact (x = sideways, y = forward).
-- We crumple the panel that actually took the hit rather than a random spot.
local function applyDestruction(veh, severity, dir)
    if Config.dentDamage then
        local ax, ay = 0.0, 0.0
        if math.abs(dir.y) >= math.abs(dir.x) then
            ay = dir.y >= 0 and 2.2 or -2.2       -- front / rear
        else
            ax = dir.x >= 0 and 1.2 or -1.2       -- right / left flank
        end
        SetVehicleDamage(veh, ax, ay, 0.3, Config.dentForce * severity, 360.0, true)
    end

    if severity >= 2 then
        if Config.smashWindows then
            SmashVehicleWindow(veh, 0)            -- front-left
            SmashVehicleWindow(veh, 1)            -- front-right
        end
        burstTyres(veh, Config.tyreBurstMajor)
    end

    if severity >= 3 then
        burstTyres(veh, Config.tyreBurstSevere)
        if Config.detachParts then
            SetVehicleDoorBroken(veh, 4, true)                 -- hood tears off
            SetVehicleDoorBroken(veh, math.random(0, 1), true) -- a front door too
        end
        if Config.fuelLeak then
            SetVehiclePetrolTankHealth(veh, 250.0)             -- ruptured tank
            local st = Entity(veh).state
            if st.gpFuel ~= nil then st:set('gpFuelLeak', true, true) end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Main loop: watch speed, react to sudden loss while colliding
-- ---------------------------------------------------------------------------

CreateThread(function()
    local prevSpeed = 0.0
    local prevLocalVel = vector3(0.0, 0.0, 0.0)
    local wasInVehicle = false

    while true do
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        local inVehicle = veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped  -- driver only

        if inVehicle then
            tuneHandling(veh)

            -- Just got in: start unbelted, and make sure the engine's windscreen
            -- ejection flag matches (true = unbelted = can be thrown out).
            if not wasInVehicle then
                belted = false
                SetPedConfigFlag(ped, 32, true)
            end

            -- Keep a wrecked engine wrecked no matter how hard the game tries.
            -- (Skip when engineSmoke is on: the negative health already keeps it
            -- dead, and forcing it fully off would kill the smoke plume.)
            if wreckedEngines[veh] and not Config.engineSmoke then
                SetVehicleEngineOn(veh, false, true, true)
            end

            -- Gamepad seatbelt toggle (keyboard goes through the keymapping).
            if IsControlJustPressed(0, Config.beltPadControl) then
                setBelt(not belted, ped)
            end

            local speed = GetEntitySpeed(veh)  -- m/s
            local drop = prevSpeed - speed      -- how much we lost this frame

            -- A real crash: big single-frame speed loss while touching something.
            if drop >= Config.minorImpact and HasEntityCollidedWithAnything(veh) then
                local severity = drop >= Config.severeImpact and 3
                    or drop >= Config.majorImpact and 2 or 1

                crashFeedback(severity)

                -- Wreck the car itself: crumple the struck panel, blow tyres,
                -- shatter glass, tear parts off, rupture the tank — scaled by
                -- severity. Uses the direction we were travelling to hit the
                -- right panel.
                applyDestruction(veh, severity, prevLocalVel)

                -- Unbelted and hit hard enough: out through the glass. Do this
                -- before the damage so the launch reads as the cause of injury.
                if not belted and drop >= Config.ejectImpact then
                    ejectThroughWindscreen(ped, veh, prevSpeed)
                end

                if severity >= 2 then
                    -- Hurt the driver in proportion to the hit. The belt (if worn)
                    -- soaks up most of it. This damage flows into gp-blood/gp-ems.
                    local raw = (drop - Config.minorImpact) * Config.healthPerImpact
                    if belted then raw = raw * Config.beltDamageReduce end
                    if raw >= 1.0 then
                        ApplyDamageToPed(ped, math.floor(raw), false)
                    end

                    -- Kill the motor for good if this hit trashed it.
                    if GetVehicleEngineHealth(veh) < Config.engineDeadBelow then
                        killEngine(veh)
                    end
                end
            end

            prevSpeed = speed
            prevLocalVel = GetEntitySpeedVector(veh, true)  -- for next frame's hit
            wasInVehicle = true
            Wait(0)
        else
            if wasInVehicle then
                -- Left the car / changed seat: reset belt state for next time.
                belted = false
                wasInVehicle = false
                prevSpeed = 0.0
            end
            Wait(200)
        end
    end
end)
