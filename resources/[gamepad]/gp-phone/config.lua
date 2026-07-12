-- gp-phone config. Shared between client and server.

Config = {}

-- Button that toggles the phone. 27 = INPUT_PHONE (D-pad Up / Up Arrow) —
-- the real GTA phone key. We suppress the native phone and use this instead.
Config.OpenControl = 27

-- Phone numbers are assigned on first use as "<Prefix>-XXXX" (4 random digits).
Config.NumberPrefix = '555'

-- Let the player keep walking while the phone is up (like GTA:O). Attack, aim
-- and vehicle-enter are always blocked so the phone can't be used as a weapon.
Config.AllowMovement = true

-- Home-screen apps, in grid order (3 per row). `id` is matched in client.lua.
Config.Apps = {
    { id = 'messages', label = 'Messages', icon = '💬' },
    { id = 'contacts', label = 'Contacts', icon = '👥' },
    { id = 'bank',     label = 'Bank',     icon = '🏦' },
    { id = 'me',       label = 'Me',       icon = '🪪' },
    { id = 'settings', label = 'Settings', icon = '⚙️' },
}

-- "Pull out the phone" animation + hand prop, played while the phone is open.
-- The prop offset/rotation are fiddly; tweak `pos`/`rot` if the phone doesn't
-- sit right in your ped's hand. Set enabled = false for no animation.
Config.Animation = {
    enabled  = true,
    dict     = 'cellphone@',
    inClip   = 'cellphone_text_in',        -- raise the phone
    idleClip = 'cellphone_text_read_base', -- hold / browse (loops)
    outClip  = 'cellphone_text_out',       -- lower the phone
    prop     = 'prop_npc_phone_02',        -- black smartphone
    bone     = 28422,                      -- right-hand bone (IK_R_Hand)
    pos      = { x = 0.145, y = 0.028, z = -0.005 },
    rot      = { x = 90.0,  y = 60.0,   z = 0.0 },
}

-- Wallpapers the Settings app can switch between. `css` is any CSS background
-- value. The choice is remembered per machine (client KVP), not on the server.
Config.Wallpapers = {
    { name = 'Midnight', css = 'linear-gradient(160deg, #0b1220 0%, #1a2740 100%)' },
    { name = 'Sunset',   css = 'linear-gradient(160deg, #3a1c40 0%, #b5423b 100%)' },
    { name = 'Mint',     css = 'linear-gradient(160deg, #0c2b26 0%, #1f6f5c 100%)' },
    { name = 'Graphite', css = 'linear-gradient(160deg, #17181c 0%, #34363d 100%)' },
    { name = 'Ocean',    css = 'linear-gradient(160deg, #06263b 0%, #1f7ab0 100%)' },
}
