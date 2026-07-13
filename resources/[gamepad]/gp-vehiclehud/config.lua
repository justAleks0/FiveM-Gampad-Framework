-- gp-vehiclehud configuration. Two things live here: how the HUD reads, and how
-- the standalone fuel system behaves. Tune freely — the logic reads it all.

Config = {
    -- ---- HUD ------------------------------------------------------------
    -- 'kmh' or 'mph'. Only changes the number + label; the speedo needle is
    -- scaled to maxSpeed in the same unit.
    speedUnit   = 'mph',
    maxSpeed    = 180,          -- full-scale of the speedo dial, in speedUnit
    fadeForPassengers = true,   -- show the HUD in any seat (false = driver only)

    -- ---- Fuel ------------------------------------------------------------
    -- Fuel is a 0..100 tank percentage stored on each vehicle (a networked
    -- state bag, so it follows the car and every player sees the same level).
    randomizeFuel = true,       -- new/unseen cars spawn with a random tank...
    fuelMin       = 35.0,       --   ...between these two (percent)...
    fuelMax       = 95.0,
    defaultFuel   = 80.0,       --   ...or exactly this if randomizeFuel = false

    -- Burn rate. Consumption per second at idle, scaled up with engine RPM and
    -- throttle, so flooring it drinks fuel and coasting sips it. Percent/sec.
    baseConsumption = 0.03,     -- idle drain
    rpmConsumption  = 0.22,     -- extra drain at full revs
    lowFuelWarn     = 15.0,     -- HUD fuel ring turns red at/below this percent
    leakRate        = 0.7,      -- extra percent/sec bled out when gp-crash has
                                -- ruptured the tank (flags gpFuelLeak on the car)

    -- ---- Refuelling ------------------------------------------------------
    -- Drive onto a station forecourt, sit in the driver's seat, come to a stop,
    -- and hold the refuel control to fill up. You pay per percent through
    -- gp-economy as the tank rises (pay-as-you-pump — no huge surprise bill).
    refuelControl   = 51,       -- INPUT_CONTEXT: 'E' on keyboard / D-pad Right on a pad
    stationRadius   = 28.0,     -- how close the car must be to a station centre (m)
    refuelSpeedMax  = 2.0,      -- must be near-stopped to pump (m/s)
    refuelRate      = 12.0,     -- tank percent added per second while holding
    pricePerPercent = 3,        -- dollars charged per 1% of tank filled
    chargeCap       = 60,       -- server-side clamp: max dollars per pump tick

    -- Gas stations. Forecourt centres — the stationRadius covers the pumps
    -- around each one. Trimmed from the standard GTA V station list; add/remove
    -- freely (each also gets a small map blip).
    stations = {
        vector3(49.4, 2778.7, 58.0),      vector3(263.8, 2606.4, 46.0),
        vector3(1039.9, 2671.1, 39.6),    vector3(1207.2, 2660.2, 37.9),
        vector3(2539.7, 2594.2, 37.9),    vector3(2679.9, 3263.9, 55.2),
        vector3(2005.0, 3773.9, 32.4),    vector3(1687.2, 4929.4, 42.1),
        vector3(1701.3, 6416.0, 32.8),    vector3(179.9, 6602.8, 31.9),
        vector3(-94.5, 6419.6, 31.5),     vector3(-2554.9, 2334.4, 33.1),
        vector3(-1800.4, 803.7, 138.7),   vector3(-1437.6, -276.7, 46.2),
        vector3(-2096.2, -320.3, 13.2),   vector3(-724.6, -935.1, 19.2),
        vector3(-526.0, -1211.0, 18.2),   vector3(-70.2, -1761.8, 29.5),
        vector3(265.6, -1261.3, 29.3),    vector3(819.6, -1028.8, 26.4),
        vector3(1208.9, -1402.6, 35.2),   vector3(1181.0, -330.8, 69.3),
        vector3(620.8, 268.1, 103.1),     vector3(2581.3, 362.0, 108.5),
        vector3(176.6, -1562.1, 29.3),    vector3(-319.3, -1471.7, 30.6),
    },
    stationBlip = {
        sprite = 361, colour = 23, scale = 0.7, name = 'Gas Station',
    },
}
