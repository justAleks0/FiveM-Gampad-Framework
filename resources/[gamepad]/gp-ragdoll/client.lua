-- gp-ragdoll: make death feel physical.
--
--   * The body goes limp the instant the player dies and stays a loose,
--     physics-driven corpse for the whole death-cam — it tumbles down slopes,
--     folds over kerbs and slumps against walls instead of snapping into a
--     stiff canned death pose.
--   * Whatever the player was holding at the moment of death (a gun, and via
--     the `gamepad:playerDied` event any prop-holder like the phone) leaves the
--     hand and falls to the ground with its own physics.
--
-- No dependencies. Purely cosmetic — it never touches health, damage or the
-- respawn flow that gamepad-core owns; once the player is resurrected the
-- corpse handling simply stops.

local Config = {
    -- How long (ms) to keep re-asserting the limp ragdoll after death. Long
    -- enough to cover the death-cam; the resurrect in gamepad-core clears it
    -- anyway, so this is just an upper bound if a body is left lying around.
    ragdollHoldMs = 10000,

    -- Refresh cadence (ms) for the ragdoll while dead. SetPedToRagdoll only
    -- lasts a couple of seconds per call, so we top it up on this interval to
    -- stop the engine settling the corpse into a rigid pose.
    ragdollRefreshMs = 400,
}

-- Weapon the player is holding, sampled every frame they are alive so we still
-- know it on the single frame they die (by then the ped may already be
-- disarmed by the engine).
local heldWeapon = `WEAPON_UNARMED`
local heldAmmo   = 0

-- Drop the weapon that was in hand as a real, physics-driven world object.
-- SetPedDropsInventoryWeapon spawns the weapon model at a small offset from the
-- ped and hands it to the physics engine, so it falls out of the collapsing
-- hand and clatters to the floor. Tiny random offsets keep it from looking
-- like every death drops the gun in the exact same spot.
local function dropHeldWeapon(ped)
    if heldWeapon == `WEAPON_UNARMED` or heldWeapon == 0 then return end

    local jx = (math.random() - 0.5) * 0.2
    local jy = 0.15 + math.random() * 0.15
    local jz = 0.05 + math.random() * 0.1

    SetPedDropsInventoryWeapon(ped, heldWeapon, jx, jy, jz, heldAmmo)
end

-- Fired once, on the frame the player transitions from alive to dead.
local function onDeath(ped)
    -- Let the falling body react to the world (slopes, kerbs, props) instead of
    -- clipping through it in a fixed pose.
    SetPedRagdollOnCollision(ped, true)
    SetPedCanRagdoll(ped, true)

    -- Kick the corpse into a limp ragdoll straight away.
    SetPedToRagdoll(ped, Config.ragdollHoldMs, Config.ragdollHoldMs, 0, false, false, false)

    -- The gun leaves the hand...
    dropHeldWeapon(ped)

    -- ...and anything else the player was holding (phone, etc.) is told to fall
    -- too. Prop-owning resources listen for this and drop their own props.
    TriggerEvent('gamepad:playerDied')
end

CreateThread(function()
    local wasDead = false
    local ragdollUntil = 0

    while true do
        local ped = PlayerPedId()

        if IsEntityDead(ped) then
            if not wasDead then
                wasDead = true
                ragdollUntil = GetGameTimer() + Config.ragdollHoldMs
                onDeath(ped)
            end

            -- Keep topping up the ragdoll so the body stays limp and physical
            -- for the death-cam rather than settling stiff.
            if GetGameTimer() < ragdollUntil and not IsPedRagdoll(ped) then
                SetPedToRagdoll(ped, 2000, 2000, 0, false, false, false)
            end

            Wait(Config.ragdollRefreshMs)
        else
            wasDead = false
            -- Remember what's in hand while alive so we can drop it on death.
            heldWeapon = GetSelectedPedWeapon(ped)
            heldAmmo   = (heldWeapon ~= `WEAPON_UNARMED`) and GetAmmoInPedWeapon(ped, heldWeapon) or 0
            Wait(150)
        end
    end
end)
