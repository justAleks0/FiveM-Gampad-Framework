Config = {}

-- How often paychecks go out, in milliseconds. "Every 2nd minute" = 120000ms.
Config.PaycheckInterval = 2 * 60 * 1000

-- Flat state support paid to UNEMPLOYED players each interval.
-- Set to 0 to switch welfare off entirely.
Config.Unemployment = 50

-- Job registry. EMPTY for now — we have no jobs yet, so everyone is
-- unemployed and lives on state support. This is the seed for later.
--
-- When you add a job, give it a stable key, a `label` (shown in the paycheck
-- feed) and a `pay` (dollars paid each interval while employed):
--
--   Config.Jobs = {
--       police  = { label = 'Police Officer', pay = 250 },
--       trucker = { label = 'Trucker',         pay = 120 },
--   }
--
-- A future job resource assigns/clears jobs through the exports:
--   exports['gp-jobs']:SetJob(src, 'police')  -- hire
--   exports['gp-jobs']:SetJob(src, nil)       -- fire (back to unemployed)
Config.Jobs = {}
