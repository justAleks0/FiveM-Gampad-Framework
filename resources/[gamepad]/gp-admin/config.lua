AdminConfig = {}

-- ---------------------------------------------------------------------------
-- WHO CAN USE THE ADMIN MENU
-- ---------------------------------------------------------------------------

-- The server OWNER. Always an admin, and can NEVER be removed or demoted from
-- inside the game. Put YOUR identifier here (recommended) or your exact player
-- name. To find your license: join the server and look at the FXServer console
-- for a line like `[license:xxxx…]`, or run `/myid` (printed to your F8 console).
-- Set to your player NAME (LAN/dev, no license) or your full identifier
-- (a real license: is far more secure — anyone can pick a name). You connect
-- as a LAN client with only an ip:, so we match on your name here.
AdminConfig.Owner = 'justAleks'

-- Extra always-on admins baked into the config. Match a player NAME or any full
-- identifier (license:… / fivem:… / discord:… / ip:…). These can't be removed
-- in-game either. People you promote from the in-game Admins menu are saved
-- separately in admins.json and merged on top of this list.
AdminConfig.Admins = {
    'LazyFrog2122',
}

-- ---------------------------------------------------------------------------
-- MOVABLE POINTS (Points Editor)
-- ---------------------------------------------------------------------------
-- Every world point that can be live-repositioned. In-game: stand where the
-- point should be, open the menu → Points Editor, pick the point, press A.
-- The position (and heading) is stored in point_overrides.json, applies live
-- for everyone, and survives restarts.
--
-- To make a NEW point movable: add a { key, label } entry here, then have the
-- owning resource listen for the `gp-admin:overrides` client event and apply
-- overrides[key] (x, y, z, h) to its blip/marker/spawn. See gamepad-core
-- (spawn_legion) and gp-appearance (surgeon) for working templates.
--
-- `preview` controls the GHOST shown while placing (you aim it into position and
-- press A to commit - nothing is placed instantly). Kinds:
--   { kind = 'ped',     model = '...' }  a see-through person (spawn, shop staff)
--   { kind = 'vehicle', model = '...' }  a see-through car   (ambulance bay, etc.)
--   { kind = 'marker' }  or omit `preview`  just a ground ring (abstract spots)
AdminConfig.Points = {
    { key = 'spawn_legion',  label = 'Spawn: Legion Square',                 preview = { kind = 'ped',     model = 'a_m_y_business_01' } },
    { key = 'surgeon',       label = 'Plastic Surgeon (blip + shop)',        preview = { kind = 'ped',     model = 's_m_m_doctor_01' } },
    { key = 'ems_station',   label = 'EMS: Ambulance station (spawn)',       preview = { kind = 'vehicle', model = 'ambulance' } },
    { key = 'hospital_park', label = 'EMS: Hospital ambulance bay (drop-off)', preview = { kind = 'vehicle', model = 'ambulance' } },
    { key = 'hospital_bed',  label = 'EMS: Hospital recovery bed',           preview = { kind = 'ped',     model = 'a_m_y_business_01' } },
}

-- ---------------------------------------------------------------------------
-- WORLD PRESETS (World menu)
-- ---------------------------------------------------------------------------

-- Time-of-day presets, cycled with D-pad Left/Right in the World menu (24h).
AdminConfig.TimePresets = {
    { label = 'Dawn',    hour = 6 },
    { label = 'Morning', hour = 9 },
    { label = 'Noon',    hour = 12 },
    { label = 'Evening', hour = 18 },
    { label = 'Night',   hour = 0 },
}

-- Weather presets, cycled with D-pad Left/Right in the World menu.
AdminConfig.WeatherPresets = {
    { label = 'Clear',    type = 'CLEAR' },
    { label = 'Cloudy',   type = 'CLOUDS' },
    { label = 'Overcast', type = 'OVERCAST' },
    { label = 'Rain',     type = 'RAIN' },
    { label = 'Thunder',  type = 'THUNDER' },
    { label = 'Fog',      type = 'FOGGY' },
    { label = 'Snow',     type = 'XMAS' },
}

-- How much cash the "Give myself cash" button hands out each press.
AdminConfig.SelfCashAmount = 5000
