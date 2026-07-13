-- gp-blood: make getting hurt and dying look BLOODY.
--
--   * While alive: notable hits stack extra wound/blood decals onto the body and
--     kick off a blood-spray particle, so a fight leaves you a mess.
--   * On death: the corpse takes a heavy set of wounds, a pool of blood spreads
--     out beneath it, and splatter is thrown around the ground.
--   * Bleeding trail: while a downed/dead body slides (a crash yeet) or is carried
--     by the medics, it drips blood along the ground.
--   * On respawn: the body is wiped clean again.
--
-- No dependencies. Everything here is a LOCAL cosmetic (GTA blood decals/particles
-- are client-side, so this is what THIS player sees — not networked to others).
-- It never touches health, damage or respawn.

local Config = {
    -- Live wounds ------------------------------------------------------------
    liveWounds          = true,
    -- Damage packs stacked on when you take a notable hit (more packs = gorier).
    liveWoundPacks      = { 'SCR_Dumpster', 'BigHitByVehicle', 'SCR_Torture' },
    liveWoundMinDamage  = 6,      -- HP lost in one hit before it counts
    liveWoundThrottleMs = 250,    -- don't re-smear more often than this

    -- Blood spray particle on each notable hit
    bloodSpray          = true,

    -- Corpse wounds ----------------------------------------------------------
    deathWounds         = true,
    deathWoundPacks     = { 'BigHitByVehicle', 'SCR_Torture', 'Explosion_Med', 'SCR_Dumpster' },

    -- Blood pool -------------------------------------------------------------
    bloodPool           = true,
    -- Blood decal type. 1010 is the game's blood pool decal; if your build shows
    -- nothing, try 1023 / 1015 here.
    bloodPoolDecal      = 1010,
    -- Tint applied to EVERY blood decal (pool, splatter, drips). The old code used
    -- white (1,1,1) which looked like paint/other fluids — this is a dark blood red.
    bloodColor          = { r = 0.30, g = 0.0, b = 0.0 },
    bloodPoolStartSize  = 0.4,
    bloodPoolMaxSize    = 2.2,    -- big, spreading pool
    bloodPoolGrowMs     = 8000,
    bloodPoolSettleMs   = 1200,   -- wait for the body to settle before it forms
    bloodPoolTimeoutS   = 600.0,  -- seconds the pool stays on the ground

    -- Splatter flung around the body on death
    splatter            = true,
    splatterCount       = 9,
    splatterSpread      = 2.4,    -- metres out from the body
    splatterMinSize     = 0.3,
    splatterMaxSize     = 0.9,

    -- Bleeding trail: drips as a bleeding body slides, is carried, OR walks around
    -- wounded. Turns on when you take a notable hit and stays on until you heal
    -- back to full / respawn — so a bloodied body leaves drips wherever it goes.
    bloodTrail          = true,
    trailStepM          = 0.7,    -- drip every this many metres of movement
    trailMaxSpeed       = 8.0,    -- up to a jog leaves drips; sprint/vehicle doesn't
    trailSize           = 0.16,   -- small on-foot drips (the death pool is separate)
    trailTimeoutS       = 300.0,
    -- While alive: keep bleeding a trail until health regenerates to at least this
    -- fraction of max (GTA regen is slow, so a real wound bleeds for a good while).
    woundBleedHealFrac  = 0.99,

    -- Standing-still pool: when a bleeding body isn't moving, grow ONE puddle at the
    -- feet (it gets bigger over time) instead of stamping lone same-size drips.
    stillPool           = true,
    stillPoolMaxSize    = 1.2,
    stillPoolGrowStep   = 0.07,   -- size added each tick while standing and bleeding
    stillPoolTickMs     = 450,
}

local SPRAY_ASSET = 'scr_reconstructionaccident'
local SPRAY_FX    = 'scr_reconstruction_blood_spray'

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

local function applyPacks(ped, packs)
    for _, pk in ipairs(packs) do
        ApplyPedDamagePack(ped, pk, 100.0, 1.0)
    end
end

-- Drop a blood decal flat on the ground at x,y (z is snapped to the ground).
local function bloodDecalAt(x, y, z, size, timeout)
    local found, gz = GetGroundZFor_3dCoord(x, y, z + 0.5, false)
    local dz = (found and gz or z) + 0.02
    local col = Config.bloodColor
    return AddDecal(Config.bloodPoolDecal, x, y, dz,
        0.0, 0.0, -1.0, 1.0, 0.0, 0.0, size, size,
        col.r, col.g, col.b, 1.0, timeout, false, false, false)
end

local function bloodSprayAt(ped)
    if not Config.bloodSpray or not HasNamedPtfxAssetLoaded(SPRAY_ASSET) then return end
    UseParticleFxAssetNextCall(SPRAY_ASSET)
    StartParticleFxNonLoopedOnEntity(SPRAY_FX, ped, 0.0, 0.0, 0.2, 0.0, 0.0, 0.0, 1.3, false, false, false)
end

local function splatterAround(cx, cy, cz)
    if not Config.splatter then return end
    for i = 1, Config.splatterCount do
        local ang  = (i / Config.splatterCount) * math.pi * 2.0 + math.random() * 0.7
        local r    = 0.4 + math.random() * Config.splatterSpread
        local size = Config.splatterMinSize + math.random() * (Config.splatterMaxSize - Config.splatterMinSize)
        bloodDecalAt(cx + math.cos(ang) * r, cy + math.sin(ang) * r, cz, size, Config.bloodPoolTimeoutS)
    end
end

-- Grow a big blood pool under the settled body, plus splatter around it.
local function spreadBloodPool()
    CreateThread(function()
        Wait(Config.bloodPoolSettleMs)

        local ped = PlayerPedId()
        local c   = GetEntityCoords(ped)
        local found, gz = GetGroundZFor_3dCoord(c.x, c.y, c.z + 0.5, false)
        local z = (found and gz or (c.z - 0.9)) + 0.02

        splatterAround(c.x, c.y, c.z)

        local start  = GetGameTimer()
        local handle = nil
        while true do
            local t = (GetGameTimer() - start) / Config.bloodPoolGrowMs
            if t > 1.0 then t = 1.0 end
            local size = Config.bloodPoolStartSize + t * (Config.bloodPoolMaxSize - Config.bloodPoolStartSize)

            if handle then RemoveDecal(handle) end
            local col = Config.bloodColor
            handle = AddDecal(Config.bloodPoolDecal, c.x, c.y, z,
                0.0, 0.0, -1.0, 1.0, 0.0, 0.0, size, size,
                col.r, col.g, col.b, 1.0, Config.bloodPoolTimeoutS, false, false, false)

            if t >= 1.0 then break end
            Wait(300)
        end
    end)
end

local function onDeath(ped)
    if Config.deathWounds then applyPacks(ped, Config.deathWoundPacks) end
    if Config.bloodPool then spreadBloodPool() end
end

-- ---------------------------------------------------------------------------
-- Load the blood-spray particle asset
-- ---------------------------------------------------------------------------

CreateThread(function()
    if not Config.bloodSpray then return end
    RequestNamedPtfxAsset(SPRAY_ASSET)
    local deadline = GetGameTimer() + 8000
    while not HasNamedPtfxAssetLoaded(SPRAY_ASSET) and GetGameTimer() < deadline do Wait(100) end
end)

-- ---------------------------------------------------------------------------
-- Damage / death watcher
-- ---------------------------------------------------------------------------

-- True while alive-but-hurt: a notable hit sets it, and it clears once health
-- regenerates back to (near) full or on respawn. Drives the on-foot blood trail.
local wounded = false

CreateThread(function()
    local lastHp    = GetEntityHealth(PlayerPedId())
    local wasDead   = IsEntityDead(PlayerPedId())
    local nextWound = 0

    while true do
        local ped  = PlayerPedId()
        local dead = IsEntityDead(ped)
        local hp   = GetEntityHealth(ped)

        if dead and not wasDead then
            onDeath(ped)
        elseif not dead and Config.liveWounds and hp < lastHp then
            local dropped = lastHp - hp
            if dropped >= Config.liveWoundMinDamage and GetGameTimer() >= nextWound then
                applyPacks(ped, Config.liveWoundPacks)
                bloodSprayAt(ped)
                wounded   = true
                nextWound = GetGameTimer() + Config.liveWoundThrottleMs
            end
        end

        -- Stop bleeding once we've healed back up near full.
        if wounded and not dead then
            local maxHp = GetEntityMaxHealth(ped)
            if hp >= maxHp * Config.woundBleedHealFrac then wounded = false end
        end

        wasDead = dead
        lastHp  = hp
        Wait(dead and 300 or 100)
    end
end)

-- ---------------------------------------------------------------------------
-- Bleeding trail: from death until the hospital revive, a body that's moving at
-- a slow (slide/carry) pace drips blood. The speed gate keeps it from smearing a
-- trail down the whole road while riding in the ambulance.
-- ---------------------------------------------------------------------------

local bleeding = false
AddEventHandler('gamepad:playerDied', function() bleeding = true end)

CreateThread(function()
    local lastDrip   = nil
    local poolPos    = nil    -- where the standing pool is growing
    local poolSize   = 0.0
    local poolHandle = nil
    local nextPool   = 0
    while true do
        local ped = PlayerPedId()
        if Config.bloodTrail and (bleeding or wounded or IsEntityDead(ped)) then
            local c     = GetEntityCoords(ped)
            local speed = GetEntitySpeed(ped)

            if IsPedInAnyVehicle(ped, false) then
                -- No ground blood from inside a vehicle.
                lastDrip, poolPos = nil, nil
            elseif speed >= 0.15 then
                -- Moving on foot: leave a trail of small drips; drop any standing pool.
                poolPos = nil
                if speed < Config.trailMaxSpeed and (not lastDrip or #(c - lastDrip) > Config.trailStepM) then
                    bloodDecalAt(c.x, c.y, c.z, Config.trailSize, Config.trailTimeoutS)
                    lastDrip = c
                end
            elseif Config.stillPool then
                -- Standing still & bleeding: grow ONE puddle under the feet.
                if not poolPos or #(c - poolPos) > 0.5 then
                    poolPos, poolSize, poolHandle = c, Config.trailSize, nil
                    nextPool = 0
                end
                if GetGameTimer() >= nextPool then
                    poolSize = math.min(poolSize + Config.stillPoolGrowStep, Config.stillPoolMaxSize)
                    if poolHandle then RemoveDecal(poolHandle) end
                    poolHandle = bloodDecalAt(poolPos.x, poolPos.y, poolPos.z, poolSize, Config.bloodPoolTimeoutS)
                    nextPool = GetGameTimer() + Config.stillPoolTickMs
                end
            end
            Wait(120)
        else
            lastDrip, poolPos = nil, nil
            Wait(300)
        end
    end
end)

-- Fresh body on respawn — stop bleeding and wipe the wounds/blood off the skin.
AddEventHandler('gamepad:playerSpawned', function()
    bleeding = false
    wounded  = false
    ClearPedBloodDamage(PlayerPedId())
end)
