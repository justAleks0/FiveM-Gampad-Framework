Config = {}

-- Selectable spawn points (first entry is the default). Add one per job hub
-- as the server grows; 'Last Location' is appended automatically when known.
Config.SpawnPoints = {
    { label = 'Legion Square',  coords = vector4(215.76, -810.12, 30.73, 340.0) },
}

-- Ped model for fresh spawns
Config.DefaultModel = 'mp_m_freemode_01'

-- Seconds to wait before respawning after death
Config.RespawnDelay = 5

-- Milliseconds the camera takes to glide from the spawn-selector bird's-eye
-- view down into the gameplay camera (eased, no fades or cuts)
Config.SpawnCamGlideMs = 1500

-- Aim assist for controller players:
-- 0 = full assisted aim, 1 = partial assisted aim,
-- 2 = free aim with assist, 3 = pure free aim
Config.GamepadTargetingMode = 2

-- Targeting mode forced on keyboard/mouse players (keeps fights fair)
Config.KeyboardTargetingMode = 3

-- Controller vibration on taking damage
Config.VibrateOnDamage = true
