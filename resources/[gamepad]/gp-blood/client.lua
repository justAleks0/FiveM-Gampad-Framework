-- gp-blood: make getting hurt and dying look bloody.
--
--   * While alive: on top of GTA's own bullet wounds, notable hits smear extra
--     wound/blood decals onto the body so a fight leaves you visibly beaten up.
--   * On death: the corpse takes a heavy set of wounds, and a pool of blood
--     spreads out on the ground beneath the body and lingers there after you've
--     respawned — so where you died is marked.
--   * On respawn: the body is wiped clean again.
--
-- No dependencies. Everything here is a local cosmetic (GTA blood decals are
-- client-side, so these wounds/pools are what THIS player sees — they are not
-- networked to other players). It never touches health, damage or respawn.

local Config = {
    -- Live wounds ------------------------------------------------------------
    liveWounds          = true,
    -- Damage pack smeared on when you take a notable hit. Any GTA damage-pack
    -- name works, e.g. 'BigHitByVehicle', 'SCR_Dumpster', 'SCR_Torture'.
    liveWoundPack       = 'SCR_Dumpster',
    liveWoundMinDamage  = 8,      -- HP lost in one hit before it counts
    liveWoundThrottleMs = 350,    -- don't re-smear more often than this

    -- Corpse wounds ----------------------------------------------------------
    deathWounds         = true,
    deathWoundPack      = 'BigHitByVehicle',

    -- Blood pool -------------------------------------------------------------
    bloodPool           = true,
    -- Blood decal type. 1010 is the game's blood pool decal; if your build
    -- shows nothing, try 1023 / 1015 here.
    bloodPoolDecal      = 1010,
    bloodPoolStartSize  = 0.25,   -- metres across when it first appears
    bloodPoolMaxSize    = 1.3,    -- metres across once fully spread
    bloodPoolGrowMs     = 7000,   -- how long it takes to reach full size
    bloodPoolSettleMs   = 1200,   -- wait for the body to settle before it forms
    bloodPoolTimeoutS   = 300.0,  -- seconds the pool stays on the ground
}

-- Grow a blood pool under the body: sample where the corpse has settled, then
-- swell a single ground decal from small to full over a few seconds so it reads
-- as blood spreading outward rather than popping in at full size.
local function spreadBloodPool()
    CreateThread(function()
        Wait(Config.bloodPoolSettleMs)

        local ped = PlayerPedId()
        local c = GetEntityCoords(ped)
        local found, gz = GetGroundZFor_3dCoord(c.x, c.y, c.z + 0.5, false)
        local z = (found and gz or (c.z - 0.9)) + 0.02

        local start = GetGameTimer()
        local handle = nil
        while true do
            local t = (GetGameTimer() - start) / Config.bloodPoolGrowMs
            if t > 1.0 then t = 1.0 end
            local size = Config.bloodPoolStartSize
                + t * (Config.bloodPoolMaxSize - Config.bloodPoolStartSize)

            if handle then RemoveDecal(handle) end
            handle = AddDecal(Config.bloodPoolDecal, c.x, c.y, z,
                0.0, 0.0, -1.0, 1.0, 0.0, 0.0, size, size,
                1.0, 1.0, 1.0, 1.0, Config.bloodPoolTimeoutS, false, false, false)

            if t >= 1.0 then break end
            Wait(300)
        end
    end)
end

local function onDeath(ped)
    if Config.deathWounds then
        ApplyPedDamagePack(ped, Config.deathWoundPack, 100.0, 1.0)
    end
    if Config.bloodPool then
        spreadBloodPool()
    end
end

-- Single watcher: applies wounds on notable hits while alive, and fires the
-- corpse wounds + blood pool once on the frame the player dies.
CreateThread(function()
    local ped     = PlayerPedId()
    local lastHp  = GetEntityHealth(ped)
    local wasDead = IsEntityDead(ped)
    local nextWound = 0

    while true do
        ped = PlayerPedId()
        local dead = IsEntityDead(ped)
        local hp   = GetEntityHealth(ped)

        if dead and not wasDead then
            onDeath(ped)
        elseif not dead and Config.liveWounds and hp < lastHp then
            local dropped = lastHp - hp
            if dropped >= Config.liveWoundMinDamage and GetGameTimer() >= nextWound then
                ApplyPedDamagePack(ped, Config.liveWoundPack, 100.0, 1.0)
                nextWound = GetGameTimer() + Config.liveWoundThrottleMs
            end
        end

        wasDead = dead
        lastHp  = hp
        Wait(dead and 300 or 100)
    end
end)

-- Fresh body on respawn — wipe the wounds and blood off the skin.
AddEventHandler('gamepad:playerSpawned', function()
    ClearPedBloodDamage(PlayerPedId())
end)
