AdminConfig = {}

-- Who can use the admin menu. Entries match the player NAME or any full
-- identifier string (license:..., fivem:..., discord:...).
AdminConfig.Admins = {
    'LazyFrog2122',
}

-- Every point that can be live-repositioned from the admin menu.
-- 'Set here' stores the admin's current position (and heading where relevant);
-- overrides persist in point_overrides.json and beat the resource configs.
AdminConfig.Points = {
    { key = 'spawn_legion',   label = 'Spawn: Legion Square (uses heading)' },
}
