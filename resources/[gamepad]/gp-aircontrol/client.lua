-- gp-aircontrol: a bit more control while falling.
--
-- Vanilla GTA gives you almost no say over where you land once you're off a
-- ledge — you fall wherever your jump momentum carried you. This lets you lean
-- your body through the air: push the Left Stick (or WASD) while falling and you
-- steer, camera-relative, toward where you're looking. It's deliberately gentle
-- ("a bit more"), not a jetpack — you nudge your drift and shave/build a little
-- horizontal speed to pick a safer landing spot.
--
-- No dependencies. Purely a movement feel tweak: it never touches gravity, the
-- downward fall speed, health or ragdoll. Skydiving/parachuting is left alone
-- because the game already steers those.

local Config = {
    -- Top horizontal speed (m/s) you can reach through pure air-steering. Higher
    -- = you can glide further sideways. Kept modest so falls still feel weighty.
    maxAirSpeed = 6.5,

    -- How snappily your drift swings toward the pushed direction, per second.
    -- Think of it as the strength of the "lean". Bigger = more responsive/arcadey,
    -- smaller = subtle. 3.0 gives a noticeable-but-earned amount of control.
    responsiveness = 3.0,

    -- Ignore the first moments of a fall so tiny hops, stair-steps and stumbles
    -- don't hand you steering. Only real falls (past this drop) get air control.
    minFallHeight = 3.0,
}

-- Digital move controls read analog on a stick, on/off on a keyboard. They rest
-- cleanly at 0.0 (unlike the LR/UD axes 30/31), so no phantom-input math needed.
local INPUT_MOVE_UP    = 32 -- W / stick forward
local INPUT_MOVE_DOWN  = 33 -- S / stick back
local INPUT_MOVE_LEFT  = 34 -- A / stick left
local INPUT_MOVE_RIGHT = 35 -- D / stick right

-- Can this ped currently be air-steered? Must be a live, on-foot, genuinely
-- free-falling ped — not swimming, not in a car, and not under the game's own
-- skydive/parachute control.
local function canSteer(ped)
    return IsPedFalling(ped)
        and not IsEntityDead(ped)
        and not IsPedRagdoll(ped)
        and not IsPedInAnyVehicle(ped, false)
        and not IsPedInParachuteFreeFall(ped)
        and not IsPedSwimming(ped)
        and GetEntityHeightAboveGround(ped) > Config.minFallHeight
end

CreateThread(function()
    while true do
        local ped = PlayerPedId()

        if canSteer(ped) then
            -- Camera-relative push. GetControlNormal on the digital move controls
            -- gives 0..1 stick deflection on a pad, 0/1 on keys.
            local fwd   = GetControlNormal(0, INPUT_MOVE_UP)   - GetControlNormal(0, INPUT_MOVE_DOWN)
            local right = GetControlNormal(0, INPUT_MOVE_RIGHT) - GetControlNormal(0, INPUT_MOVE_LEFT)

            if fwd ~= 0.0 or right ~= 0.0 then
                -- Turn "forward/right relative to where the camera looks" into a
                -- world-space horizontal direction.
                local h = math.rad(GetGameplayCamRot(2).z)
                local fX, fY = -math.sin(h), math.cos(h)  -- camera forward on ground plane
                local rX, rY =  math.cos(h), math.sin(h)  -- camera right

                local dx = fX * fwd + rX * right
                local dy = fY * fwd + rY * right
                local mag = math.sqrt(dx * dx + dy * dy)
                if mag > 1.0 then dx, dy = dx / mag, dy / mag end  -- clamp diagonals

                -- Ease the CURRENT horizontal velocity toward the pushed target,
                -- leaving the vertical (gravity) component untouched. Pushing with
                -- your momentum speeds the glide; pushing against it brakes — both
                -- give you a way to reposition before you hit the ground.
                local vel = GetEntityVelocity(ped)
                local t = math.min(Config.responsiveness * GetFrameTime(), 1.0)
                local targetX = dx * Config.maxAirSpeed
                local targetY = dy * Config.maxAirSpeed
                local newX = vel.x + (targetX - vel.x) * t
                local newY = vel.y + (targetY - vel.y) * t

                SetEntityVelocity(ped, newX, newY, vel.z)
            end

            Wait(0) -- steer every frame while falling
        else
            Wait(120)
        end
    end
end)
