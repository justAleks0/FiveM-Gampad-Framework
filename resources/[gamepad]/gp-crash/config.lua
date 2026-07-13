-- gp-crash configuration. Everything tunable lives here so the server owner can
-- dial the brutality up or down without touching the logic.

Config = {
    -- ---- Seatbelt --------------------------------------------------------
    -- Gamepad: tap D-pad Down while in a vehicle. Keyboard: 'B' (rebindable in
    -- Settings > Key Bindings > FiveM, look for "Toggle seatbelt").
    beltPadControl = 173,       -- INPUT_CELLPHONE_DOWN = D-pad Down on a pad

    -- ---- Impact detection ------------------------------------------------
    -- A crash is measured as how much speed you lost in a single frame while
    -- touching something (m/s). Tune the bands to taste.
    minorImpact  = 8.0,         -- rattle: shake + rumble only
    majorImpact  = 16.0,        -- hurt: real damage, engine takes a hit
    severeImpact = 26.0,        -- catastrophic: heavy damage

    -- Unbelted, a single-frame speed loss this big launches you clean through
    -- the windscreen (~80 km/h into a wall). Belted, you never fly.
    ejectImpact  = 22.0,
    ejectLaunch  = 0.9,         -- how much of your pre-crash speed is thrown forward

    -- ---- Damage ----------------------------------------------------------
    -- Health lost per (m/s) of impact above minorImpact. 200 = full health.
    healthPerImpact   = 6.0,
    beltDamageReduce  = 0.35,   -- belted, you take 35% of the hit (belt saves you)

    -- ---- Engine ----------------------------------------------------------
    -- Below this engine health after a big hit, the motor is dead for good —
    -- no magic self-restart. Needs a mechanic/tow (see notes in README).
    engineDeadBelow   = 300.0,  -- engine health scale is -4000..1000

    -- ---- Runtime handling (bucket 1: deformation & damage) ---------------
    -- Applied to every vehicle you get into, so bodies crumple and mechanicals
    -- suffer instead of shrugging hits off. Multipliers on the vehicle's own
    -- handling — 1.0 = stock.
    applyHandling     = true,
    deformationMult   = 3.4,    -- fDeformationDamageMult: how much metal folds
    collisionMult     = 2.3,    -- fCollisionDamageMult
    engineDamageMult  = 2.6,    -- fEngineDamageMult: hits kill the engine faster
    weaponDamageMult  = 1.8,    -- fWeaponDamageMult

    -- ---- Destruction (visual + functional) -------------------------------
    -- Layered by the same severity bands above. Each is a real, owner-side
    -- change to the car — dents you can see, tyres you have to limp on.
    dentDamage        = true,   -- punch a crumple into the actual panel you hit
    dentForce         = 90.0,   -- deformation strength per severity level
    smashWindows      = true,   -- side windows shatter on a major+ hit
    tyreBurstMajor    = 1,      -- tyres blown on a major hit
    tyreBurstSevere   = 3,      -- tyres blown on a severe hit
    detachParts       = true,   -- hood + a door can tear off on a severe hit
    fuelLeak          = true,   -- severe hits rupture the tank; the gp fuel
                                -- system (if running) then bleeds the tank dry
    engineSmoke       = true,   -- leave a wrecked engine smoking/burning

    -- ---- Feel ------------------------------------------------------------
    camShake          = true,
    screenBlur        = true,   -- brief blur/disorientation on major+ hits
    rumble            = true,
}
