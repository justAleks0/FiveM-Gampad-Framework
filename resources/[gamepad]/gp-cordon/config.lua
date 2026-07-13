CordonConfig = {}

-- ---------------------------------------------------------------------------
-- Zone shape / lifetime
-- ---------------------------------------------------------------------------
CordonConfig.Radius       = 50.0      -- metres, initial radius of a fresh cordon
CordonConfig.MaxRadius    = 90.0      -- cap when a cordon escalates
CordonConfig.EscalateStep = 12.0      -- radius added each time a new incident lands inside
CordonConfig.LifetimeMs   = 300000    -- 5 minutes, then it despawns (refreshed by new incidents)

-- ---------------------------------------------------------------------------
-- What raises a cordon
-- ---------------------------------------------------------------------------
CordonConfig.TriggerOnDeath    = true     -- a player death (wired via gamepad:playerDied)
CordonConfig.TriggerOnShooting = false    -- the local player firing a weapon
CordonConfig.TriggerOnCrash    = false    -- a hard vehicle crash (big sudden deceleration)
CordonConfig.CrashDecel        = 12.0     -- m/s of speed lost in one tick to count as a crash
CordonConfig.IncidentThrottleMs = 8000    -- min gap between shooting/crash reports from one client

-- ---------------------------------------------------------------------------
-- Civilian player consequences for being inside an ACTIVE cordon
-- (the victim of the incident that made the cordon is exempt while down/recovering)
-- ---------------------------------------------------------------------------
CordonConfig.GraceMs      = 6000      -- warned first; this long inside before it bites
CordonConfig.TicketAmount = 250       -- cash fine via gp-economy (0 to disable)
CordonConfig.WantedOnStay = false     -- also raise the GTA police wanted level
CordonConfig.WantedLevel  = 2
-- Value handed to the `gamepad:heat` event (the hook a future heat/police system
-- listens to). Fired once on entry (warning) and once when the consequence bites.
CordonConfig.HeatOnEnter  = 1
CordonConfig.HeatOnStay   = 2

-- ---------------------------------------------------------------------------
-- Map display
-- ---------------------------------------------------------------------------
CordonConfig.ShowBlips  = true
CordonConfig.BlipColour = 1           -- red
CordonConfig.BlipAlpha  = 110
