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

-- Service contacts pinned to the top of the Contacts app. Unlike a normal
-- contact you don't text these — pressing A "calls" them. A service either:
--   event = '...'  -> fires that client event the instant the call connects
--                     (any resource can listen), then hangs up.
--   call  = 'id'   -> connects into a voiced back-and-forth conversation defined
--                     in Config.CallScripts below (you pick replies on the D-pad).
-- They can't be deleted.
Config.Services = {
    { name = 'Downtown Cab Co.', number = '555-8294', icon = '🚕', call = 'taxi' },
}

-- The dispatcher's lines are "voiced" with GTA's own ambient speech (there is no
-- custom recording). We spawn a hidden ped and play generic speech contexts
-- through it so you hear a real voice; the subtitle carries the actual words.
Config.CallVoice = {
    model = 'a_m_m_business_01',   -- ped whose in-game voice speaks the dispatcher lines
    -- voice = 'A_M_M_BUSINESS_01_WHITE_FULL_01', -- optional explicit ambient voice override
}

-- Voiced call scripts, keyed by the `call` id on a service. Each script is a set
-- of `nodes`; the call starts at `entry`. A node has:
--   line    - the dispatcher's line, shown as a subtitle on the call screen.
--   say     - a GTA ambient speech context played through the dispatcher ped so
--             you HEAR a voice (generic, not the literal words — see above).
--   choices - your possible replies, navigated with the D-pad. Each choice has:
--       reply - your line (subtitle), voiced through your own ped via `say`.
--       say   - GTA speech context for your spoken reply.
--       event - (optional) a client event fired when you pick it, e.g. order a cab.
--       to    - id of the next node, or nil/omitted to end the call (hang up).
Config.CallScripts = {
    taxi = {
        entry = 'greet',
        nodes = {
            greet = {
                line = "Downtown Cab Co. — where can we pick you up?",
                say  = 'GENERIC_HOWS_IT_GOING',
                choices = {
                    { reply = "Right where I'm standing now.", say = 'GENERIC_YES', to = 'dest' },
                    { reply = "Actually, forget it.",          say = 'GENERIC_NO', to = 'cancel' },
                },
            },
            dest = {
                line = "You got it. Where are you headed?",
                say  = 'GENERIC_YES',
                choices = {
                    { reply = "I've marked it on my map.",            say = 'GENERIC_YES', event = 'gp-taxi:order', to = 'onway' },
                    { reply = "Just get me moving, I'll direct him.", say = 'GENERIC_YES', event = 'gp-taxi:order', to = 'onway' },
                },
            },
            onway = {
                line = "Driver's on the way — look for the cab.",
                say  = 'GENERIC_THANKS',
                choices = {
                    { reply = "Thanks.", say = 'GENERIC_THANKS' },   -- no `to` -> ends the call
                },
            },
            cancel = {
                line = "No problem. Call back when you need a ride.",
                say  = 'GENERIC_BYE',
                choices = {
                    { reply = "Will do.", say = 'GENERIC_BYE' },
                },
            },
        },
    },
}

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
    inClip   = 'cellphone_text_in',          -- raise the phone
    idleClip = 'cellphone_text_read_base',   -- hold / browse (loops)
    outClip  = 'cellphone_text_out',         -- lower the phone
    callClip = 'cellphone_call_listen_base', -- hold to the ear during a call (loops)
    prop     = 'prop_npc_phone_02',        -- black smartphone
    bone     = 28422,                      -- right-hand bone (IK_R_Hand)
    -- The cellphone@ animation already curls the hand around the phone, so the
    -- prop sits correctly at the bone origin (0,0,0). Nudge these only if your
    -- prop looks slightly off — small values, e.g. 0.01, go a long way.
    pos      = { x = 0.0, y = 0.0, z = 0.0 },
    rot      = { x = 0.0, y = 0.0, z = 0.0 },
}

-- Ringtones — the tone you hear while a call rings before it connects. Each is
-- a GTA frontend sound (`sound` in `set`). `ringMs` is how long one ring plays,
-- `gapMs` the silence between rings. Pick one in the phone's Settings app; the
-- choice is remembered per machine (client KVP). Add your own by editing these.
Config.CallRings = 2   -- how many times it rings before connecting

Config.Ringtones = {
    { name = 'Classic',  sound = 'Remote_Ring', set = 'Phone_SoundSet_Default',  ringMs = 1500, gapMs = 500 },
    { name = 'Michael',  sound = 'Remote_Ring', set = 'Phone_SoundSet_Michael',  ringMs = 1500, gapMs = 500 },
    { name = 'Franklin', sound = 'Remote_Ring', set = 'Phone_SoundSet_Franklin', ringMs = 1500, gapMs = 500 },
    { name = 'Trevor',   sound = 'Remote_Ring', set = 'Phone_SoundSet_Trevor',   ringMs = 1500, gapMs = 500 },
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
