-- gp-phone client: a smartphone you drive entirely with the D-pad. Press the
-- phone button (D-pad Up) to open; navigate with the D-pad, A to select, B to
-- go back (B on the home screen closes it). Text is entered with the game's
-- on-screen keyboard so it works on a controller too.

-- Frontend controls: these map cleanly to BOTH the D-pad and the arrow keys and
-- never move the character (movement is the left stick / WASD).
local NAV_UP, NAV_DOWN, NAV_LEFT, NAV_RIGHT = 188, 187, 189, 190
local ACCEPT, BACK, SECONDARY = 201, 202, 203  -- A / B / X (Enter / Backspace / X)

local HOME_COLS = 3

local State = {
    open = false,
    screen = 'home',   -- home | contacts | threads | thread | bank | me | settings
    sel = 0,
    wallpaper = 1,
    balance = 0,
    data = { number = '...', contacts = {}, threads = {} },
    thread = { number = nil, name = nil, messages = {} },
    pendingThread = nil,
    meExpanded = false,
    calling = nil,   -- { name, number } while the "Calling…" (ringing) screen is up
    callId = 0,      -- invalidates a pending call-connect / conversation if you hang up
    call = nil,      -- { scriptId, nodeId, sel, id, name, number, busy } during a voiced call
    ringtone = 1,    -- index into Config.Ringtones
}

-- Live character headshot, shown on the Me screen. FiveM exposes a registered
-- pedheadshot to NUI as an <img> via the built-in https://nui-img/<txd>/<txd>
-- scheme, so no screenshot resource or dependency is needed.
local portrait = { txd = nil, version = 0, handle = nil, busy = false }

-- Forward declarations (defined further down).
local render                       -- portrait capture re-renders when a shot is ready
local startCall                    -- handleAccept starts a call before close() is defined
local playCallPose, playBrowsePose -- call animation (defined in the anim section)
local beginConversation            -- startCall enters a voiced conversation after ringing
local hangUp, removeDispatcher     -- close()/handleBack end a call & clean up its ped

-- ---------------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------------

local function notify(msg)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(msg)
    EndTextCommandThefeedPostTicker(false, true)
end

local function beep(sound)
    PlaySoundFrontend(-1, sound, 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
end

-- Ringtone playback. We hold onto the sound id so a single ring can be stopped
-- (on hang-up, or between rings) rather than left looping.
local ringSoundId = nil

local function stopRing()
    if ringSoundId then
        StopSound(ringSoundId)
        ReleaseSoundId(ringSoundId)
        ringSoundId = nil
    end
end

local function playRing(rt)
    if not rt then return end
    stopRing()
    ringSoundId = GetSoundId()
    PlaySoundFrontend(ringSoundId, rt.sound, rt.set, true)
end

-- Normal gameplay? (spawned, alive, not in the pause menu / spawn selector.)
-- Deliberately ignores the shared menu lock, so a menu that's already open —
-- including the phone itself — still counts as "ready". Use this to decide
-- whether to STAY open.
local function gameplayReady()
    if IsEntityDead(PlayerPedId()) or IsPauseMenuActive() then return false end
    local ok, ready = pcall(function() return exports['gamepad-core']:IsGameplayReady() end)
    return ok and ready == true
end

-- Can we OPEN the phone right now? gameplayReady, plus a refusal to open on top
-- of another full-screen menu (admin hub, radial…). Only use this to decide
-- whether to open — NEVER inside the open loop, or the phone's own menu lock
-- would class it as "busy" and slam itself shut the instant it opened.
local function canUse()
    if not gameplayReady() then return false end
    local busyOk, busy = pcall(function() return exports['gamepad-core']:IsMenuOpen() end)
    return not (busyOk and busy == true)
end

local function clockString()
    return ('%02d:%02d'):format(GetClockHours(), GetClockMinutes())
end

-- Blocking on-screen keyboard. Returns the entered string, or nil if cancelled.
local function keyboard(title, maxLen, default)
    AddTextEntry('GP_PHONE_KB', title)
    DisplayOnscreenKeyboard(1, 'GP_PHONE_KB', '', default or '', '', '', '', maxLen or 30)
    while UpdateOnscreenKeyboard() == 0 do Wait(0) end
    if UpdateOnscreenKeyboard() == 1 then
        local result = GetOnscreenKeyboardResult()
        return result and result:gsub('^%s+', ''):gsub('%s+$', '') or nil
    end
    return nil
end

-- Capture a fresh headshot of the player's ped (async). Keeps the handle
-- registered so the texture stays valid for NUI; releases the previous one.
local function refreshPortrait()
    if portrait.busy then return end
    portrait.busy = true
    CreateThread(function()
        local handle = RegisterPedheadshot(PlayerPedId())
        local tries = 0
        while (not IsPedheadshotReady(handle) or not IsPedheadshotValid(handle)) and tries < 80 do
            Wait(50)
            tries = tries + 1
        end
        if IsPedheadshotReady(handle) and IsPedheadshotValid(handle) then
            if portrait.handle and portrait.handle ~= handle then
                UnregisterPedheadshot(portrait.handle)
            end
            portrait.handle = handle
            portrait.txd = GetPedheadshotTxdString(handle)
            portrait.version = portrait.version + 1
            if State.open and State.screen == 'me' then render() end
        else
            UnregisterPedheadshot(handle)
        end
        portrait.busy = false
    end)
end

-- Extra character details shown when "more info" is expanded on the Me screen.
local function characterInfo()
    local ped = PlayerPedId()
    local model = GetEntityModel(ped)
    local gender = 'Unknown'
    if model == `mp_m_freemode_01` then gender = 'Male'
    elseif model == `mp_f_freemode_01` then gender = 'Female' end

    local c = GetEntityCoords(ped)
    local street = GetStreetNameFromHashKey(GetStreetNameAtCoord(c.x, c.y, c.z))
    local zone = GetLabelText(GetNameOfZone(c.x, c.y, c.z))
    local place = street or ''
    if zone and zone ~= '' and zone ~= 'NULL' then
        place = place ~= '' and (place .. ', ' .. zone) or zone
    end

    return {
        { k = 'Gender',    v = gender },
        { k = 'Health',    v = math.max(0, GetEntityHealth(ped) - 100) .. '%' },
        { k = 'Armor',     v = GetPedArmour(ped) .. '%' },
        { k = 'Location',  v = (place ~= '' and place) or '—' },
        { k = 'Player ID', v = tostring(GetPlayerServerId(PlayerId())) },
    }
end

-- ---------------------------------------------------------------------------
-- Screen item lists (nav count + accept behaviour share these)
-- ---------------------------------------------------------------------------

local function contactsItems()
    local items = {}
    -- Pinned, callable service contacts first
    for _, s in ipairs(Config.Services or {}) do
        items[#items + 1] = { kind = 'service', label = (s.icon and (s.icon .. '  ' .. s.name)) or s.name,
            sub = s.number .. '   ·   Call', number = s.number, name = s.name, event = s.event, call = s.call }
    end
    items[#items + 1] = { kind = 'add', label = '＋  Add contact' }
    for _, c in ipairs(State.data.contacts) do
        items[#items + 1] = { kind = 'contact', label = c.name, sub = c.number, number = c.number }
    end
    return items
end

local function threadsItems()
    local items = { { kind = 'new', label = '＋  New message' } }
    for _, t in ipairs(State.data.threads) do
        local badge = (t.unread and t.unread > 0) and ('  (' .. t.unread .. ')') or ''
        items[#items + 1] = { kind = 'thread', label = t.name .. badge, sub = t.preview, number = t.number,
            unread = (t.unread or 0) > 0 }
    end
    return items
end

local function bankItems()
    return { { kind = 'transfer', label = 'Send money', sub = 'Transfer cash to a number' } }
end

local function settingsItems()
    local items = {}
    for i, w in ipairs(Config.Wallpapers) do
        items[#items + 1] = { kind = 'wallpaper', section = 'Wallpaper', label = w.name,
            active = (i == State.wallpaper), idx = i }
    end
    for i, r in ipairs(Config.Ringtones or {}) do
        items[#items + 1] = { kind = 'ringtone', section = 'Ringtone', label = r.name,
            active = (i == State.ringtone), idx = i }
    end
    return items
end

-- The dialogue node the active voiced call is currently sitting on (or nil).
local function callNode()
    local sc = State.call and Config.CallScripts and Config.CallScripts[State.call.scriptId]
    return sc and sc.nodes[State.call.nodeId] or nil
end

-- Returns the list backing the current screen (or nil for non-list screens).
local function currentItems()
    if State.screen == 'home' then     return Config.Apps
    elseif State.screen == 'contacts' then return contactsItems()
    elseif State.screen == 'threads' then  return threadsItems()
    elseif State.screen == 'bank' then     return bankItems()
    elseif State.screen == 'settings' then return settingsItems()
    end
    return nil
end

-- ---------------------------------------------------------------------------
-- Rendering
-- ---------------------------------------------------------------------------

render = function()
    local screen
    if State.screen == 'home' then
        local apps = {}
        for _, a in ipairs(Config.Apps) do apps[#apps + 1] = { icon = a.icon, label = a.label } end
        screen = { type = 'home', apps = apps, sel = State.sel, hint = 'A open   B close' }
    elseif State.screen == 'me' then
        if not portrait.txd then refreshPortrait() end
        screen = {
            type = 'me',
            number = State.data.number,
            name = GetPlayerName(PlayerId()),
            balance = State.balance,
            portrait = portrait.txd and { txd = portrait.txd, version = portrait.version } or nil,
            info = State.meExpanded and characterInfo() or nil,
            expanded = State.meExpanded,
            hint = 'A more info   B back',
        }
    elseif State.screen == 'calling' then
        screen = { type = 'calling', name = State.calling and State.calling.name or '',
            number = State.calling and State.calling.number or '', hint = 'B  end call' }
    elseif State.screen == 'incall' then
        local n = callNode()
        local choices = {}
        if n and n.choices then
            for _, c in ipairs(n.choices) do choices[#choices + 1] = c.reply end
        end
        screen = { type = 'incall',
            name = State.call and State.call.name or '', number = State.call and State.call.number or '',
            line = n and n.line or '', choices = choices,
            sel = State.call and State.call.sel or 0, busy = State.call and State.call.busy or false,
            hint = 'A speak   B hang up' }
    elseif State.screen == 'thread' then
        screen = { type = 'thread', title = State.thread.name or State.thread.number,
            number = State.thread.number, messages = State.thread.messages, hint = 'A reply   B back' }
    else
        local items = currentItems() or {}
        local titles = { contacts = 'Contacts', threads = 'Messages', bank = 'Bank', settings = 'Settings' }
        local hint = 'A open   B back'
        if State.screen == 'contacts' then hint = 'A message   X delete   B back'
        elseif State.screen == 'settings' then hint = 'A apply   B back' end
        screen = { type = 'list', title = titles[State.screen] or '', items = items, sel = State.sel, hint = hint }
    end

    SendNUIMessage({
        action = 'render',
        wallpaper = Config.Wallpapers[State.wallpaper] and Config.Wallpapers[State.wallpaper].css or '',
        clock = clockString(),
        number = State.data.number,
        screen = screen,
    })
end

local function go(screen)
    State.screen = screen
    State.sel = 0
    render()
    beep('NAV_UP_DOWN')
end

-- ---------------------------------------------------------------------------
-- Navigation
-- ---------------------------------------------------------------------------

local function move(delta)
    local items = currentItems()
    local count = items and #items or 0
    if count == 0 then return end
    State.sel = (State.sel + delta) % count
    render()
    beep('NAV_UP_DOWN')
end

local function requestThread(number, alsoOpen)
    if not number or number == '' then return end
    State.pendingThread = alsoOpen ~= false
    TriggerServerEvent('gp-phone:openThread', number)
end

local function handleAccept()
    local items = currentItems()
    local item = items and items[State.sel + 1]

    if State.screen == 'home' then
        local app = Config.Apps[State.sel + 1]
        if not app then return end
        beep('SELECT')
        if app.id == 'messages' then go('threads')
        elseif app.id == 'contacts' then go('contacts')
        elseif app.id == 'bank' then go('bank')
        elseif app.id == 'settings' then go('settings')
        elseif app.id == 'me' then State.meExpanded = false; go('me') end

    elseif State.screen == 'me' then
        State.meExpanded = not State.meExpanded
        beep(State.meExpanded and 'SELECT' or 'BACK')
        render()

    elseif State.screen == 'contacts' then
        if not item then return end
        if item.kind == 'service' then
            startCall(item.name, item.number, { event = item.event, call = item.call })
        elseif item.kind == 'add' then
            beep('SELECT')
            local name = keyboard('Contact name', 24)
            if name and name ~= '' then
                local number = keyboard('Phone number', 16)
                if number and number ~= '' then
                    TriggerServerEvent('gp-phone:addContact', name, number)
                end
            end
            render()
        elseif item.kind == 'contact' then
            beep('SELECT')
            requestThread(item.number)
        end

    elseif State.screen == 'threads' then
        if not item then return end
        beep('SELECT')
        if item.kind == 'new' then
            local number = keyboard('Send to (phone number)', 16)
            if number and number ~= '' then requestThread(number) else render() end
        elseif item.kind == 'thread' then
            requestThread(item.number)
        end

    elseif State.screen == 'thread' then
        beep('SELECT')
        local text = keyboard('Message', 250)
        if text and text ~= '' then
            TriggerServerEvent('gp-phone:send', State.thread.number, text)
        end
        render()

    elseif State.screen == 'bank' then
        if not item or item.kind ~= 'transfer' then return end
        beep('SELECT')
        local number = keyboard('Send to (phone number)', 16)
        if number and number ~= '' then
            local amount = keyboard('Amount', 10)
            if amount and tonumber(amount) then
                TriggerServerEvent('gp-phone:transfer', number, math.floor(tonumber(amount)))
            end
        end
        render()

    elseif State.screen == 'settings' then
        if not item then return end
        if item.kind == 'wallpaper' then
            State.wallpaper = item.idx
            SetResourceKvp('gp_phone_wallpaper', tostring(item.idx))
            beep('SELECT')
            render()
        elseif item.kind == 'ringtone' then
            State.ringtone = item.idx
            SetResourceKvp('gp_phone_ringtone', tostring(item.idx))
            playRing(Config.Ringtones[item.idx])   -- preview one ring
            SetTimeout(1400, stopRing)
            render()
        end
    end
end

local stopPhoneAnim  -- defined below; close() runs the put-away animation

local function close()
    State.open = false
    pcall(function() exports['gamepad-core']:SetMenuOpen('gp-phone', false) end)
    State.calling = nil
    State.call = nil
    if removeDispatcher then removeDispatcher() end
    stopRing()
    SendNUIMessage({ action = 'hide' })
    beep('BACK')
    if stopPhoneAnim then stopPhoneAnim() end
end

-- Placing a call: raise the phone to the ear, let it ring Config.CallRings times,
-- then connect. On connect, a service with a `call` script drops into a voiced
-- conversation (beginConversation); otherwise its `event` fires and the phone is
-- put away. Hanging up (B) while it rings invalidates the pending connect.
startCall = function(name, number, opts)
    opts = opts or {}
    State.callId = State.callId + 1
    local id = State.callId
    State.calling = { name = name, number = number }
    State.screen = 'calling'
    render()
    if playCallPose then playCallPose() end   -- phone to the ear

    CreateThread(function()
        local rt = Config.Ringtones and Config.Ringtones[State.ringtone]
        local rings = math.max(1, Config.CallRings or 2)

        local function live() return State.open and State.screen == 'calling' and State.callId == id end
        -- Interruptible wait: bail the instant the call is hung up / phone closes
        local function hold(ms)
            local untilT = GetGameTimer() + ms
            while GetGameTimer() < untilT do
                if not live() then return false end
                Wait(50)
            end
            return true
        end

        for i = 1, rings do
            if not live() then stopRing(); return end
            playRing(rt)
            if not hold(rt and rt.ringMs or 1500) then stopRing(); return end
            stopRing()
            if i < rings and not hold(rt and rt.gapMs or 500) then return end
        end

        if live() then
            local script = opts.call and Config.CallScripts and Config.CallScripts[opts.call]
            if script then
                beginConversation(name, number, opts.call, id)   -- picks up the receiver
            else
                State.calling = nil
                if opts.event and opts.event ~= '' then TriggerEvent(opts.event) end
                close()   -- lowers the phone via the put-away animation
            end
        end
    end)
end

local function handleBack()
    if State.screen == 'calling' then
        State.calling = nil
        State.callId = State.callId + 1   -- cancel the pending connect
        stopRing()
        if playBrowsePose then playBrowsePose() end  -- bring it down from the ear
        go('contacts')
    elseif State.screen == 'home' then
        close()
    elseif State.screen == 'thread' then
        go('threads')
    else
        go('home')
    end
end

local function handleSecondary()
    if State.screen == 'contacts' then
        local item = contactsItems()[State.sel + 1]
        if item and item.kind == 'contact' then
            TriggerServerEvent('gp-phone:delContact', item.number)
            beep('BACK')
        end
    end
end

-- ---------------------------------------------------------------------------
-- "Phone in hand" animation + prop
-- ---------------------------------------------------------------------------

local phoneProp = nil

local function loadAsset(request, loaded, id)
    request(id)
    local deadline = GetGameTimer() + 2000
    while not loaded(id) and GetGameTimer() < deadline do Wait(10) end
end

-- Raise the phone: attach the prop to the hand and play the take-out clip,
-- then settle into the looping "reading" pose. Runs in its own thread.
local function startPhoneAnim()
    local a = Config.Animation
    if not a or not a.enabled then return end
    CreateThread(function()
        local ped = PlayerPedId()
        loadAsset(RequestAnimDict, HasAnimDictLoaded, a.dict)

        if phoneProp then DeleteEntity(phoneProp); phoneProp = nil end
        local model = joaat(a.prop)
        loadAsset(RequestModel, HasModelLoaded, model)
        local c = GetEntityCoords(ped)
        phoneProp = CreateObject(model, c.x, c.y, c.z, true, true, false)
        SetModelAsNoLongerNeeded(model)
        AttachEntityToEntity(phoneProp, ped, GetPedBoneIndex(ped, a.bone),
            a.pos.x, a.pos.y, a.pos.z, a.rot.x, a.rot.y, a.rot.z,
            true, true, false, true, 1, true)

        TaskPlayAnim(ped, a.dict, a.inClip, 3.0, 3.0, -1, 50, 0, false, false, false)
        Wait(300)
        if State.open then
            TaskPlayAnim(ped, a.dict, a.idleClip, 3.0, 3.0, -1, 49, 0, false, false, false)
        end
    end)
end

-- Swap the held pose without re-attaching the prop (already in hand). Used to
-- lift the phone to the ear for a call and to bring it back down afterwards.
local function playPose(clip)
    local a = Config.Animation
    if not a or not a.enabled or not clip then return end
    local ped = PlayerPedId()
    if not HasAnimDictLoaded(a.dict) then loadAsset(RequestAnimDict, HasAnimDictLoaded, a.dict) end
    TaskPlayAnim(ped, a.dict, clip, 3.0, 3.0, -1, 49, 0, false, false, false)
end

playCallPose   = function() playPose(Config.Animation and Config.Animation.callClip) end
playBrowsePose = function() playPose(Config.Animation and Config.Animation.idleClip) end

-- ---------------------------------------------------------------------------
-- Voiced call conversations (branching dialogue on the call screen)
-- ---------------------------------------------------------------------------
-- The dispatcher has no custom recording, so we voice their lines with GTA's own
-- ambient speech played through a hidden ped; the subtitle carries the real
-- words. Your replies are voiced through your own ped. See Config.CallScripts.

local dispatchPed = nil

-- Play a GTA speech context through a ped (nil-safe). This is the "voice".
local function speak(ped, ctx)
    if not ctx or not ped or not DoesEntityExist(ped) then return end
    PlayPedAmbientSpeechNative(ped, ctx, 'SPEECH_PARAMS_FORCE')
end

-- Spawn the invisible ped that voices the dispatcher, right where the player is
-- so the audio is centred on them (like a voice on the phone). Local, not
-- networked — nobody else needs to see or hear it.
local function spawnDispatcher()
    if dispatchPed and DoesEntityExist(dispatchPed) then return end
    local cv = Config.CallVoice or {}
    local model = joaat(cv.model or 'a_m_m_business_01')
    RequestModel(model)
    local dl = GetGameTimer() + 1500
    while not HasModelLoaded(model) and GetGameTimer() < dl do Wait(10) end
    if not HasModelLoaded(model) then return end
    local c = GetEntityCoords(PlayerPedId())
    dispatchPed = CreatePed(4, model, c.x, c.y, c.z - 3.0, 0.0, false, false)
    SetEntityVisible(dispatchPed, false, false)
    SetEntityCollision(dispatchPed, false, false)
    FreezeEntityPosition(dispatchPed, true)
    SetEntityInvincible(dispatchPed, true)
    SetEntityAlpha(dispatchPed, 0, false)
    if cv.voice then SetAmbientVoiceName(dispatchPed, cv.voice) end
    SetModelAsNoLongerNeeded(model)
end

removeDispatcher = function()
    if dispatchPed and DoesEntityExist(dispatchPed) then DeleteEntity(dispatchPed) end
    dispatchPed = nil
end

local function speakDispatcher()
    local n = callNode()
    if n then speak(dispatchPed, n.say) end
end

-- End the call. putAway = true plays the "pocket the phone" close; false leaves
-- the phone open and drops you back on the Contacts screen (used when you hang
-- up mid-call, matching the ringing screen's B behaviour).
hangUp = function(putAway)
    removeDispatcher()
    State.call = nil
    State.callId = State.callId + 1   -- invalidate any pending node transition
    if putAway then
        close()
    else
        stopRing()
        if playBrowsePose then playBrowsePose() end
        go('contacts')
    end
end

-- Connect: raise the dispatcher, show their first line and let them speak.
beginConversation = function(name, number, scriptId, id)
    local sc = Config.CallScripts[scriptId]
    State.calling = nil
    State.call = { scriptId = scriptId, nodeId = sc.entry or 'start', sel = 0,
        id = id, name = name, number = number, busy = false }
    State.screen = 'incall'
    spawnDispatcher()
    render()
    beep('SELECT')
    speakDispatcher()
end

-- Move the reply highlight (ignored while a line is mid-delivery).
local function moveCall(delta)
    local n = callNode()
    if not n or not State.call or State.call.busy then return end
    local count = n.choices and #n.choices or 0
    if count == 0 then return end
    State.call.sel = (State.call.sel + delta) % count
    render()
    beep('NAV_UP_DOWN')
end

-- Pick the highlighted reply: voice it, fire any event, then advance to the next
-- dispatcher line (after a short beat) or hang up if the choice ends the call.
local function pickChoice()
    local n = callNode()
    if not n or not State.call or State.call.busy then return end
    local ch = n.choices and n.choices[State.call.sel + 1]
    if not ch then return end

    beep('SELECT')
    speak(PlayerPedId(), ch.say)                              -- you say your line
    if ch.event and ch.event ~= '' then TriggerEvent(ch.event) end

    State.call.busy = true
    local id = State.call.id
    local nextId = ch.to
    CreateThread(function()
        Wait(800)   -- let your reply land before the dispatcher responds / hangs up
        if not (State.call and State.call.id == id and State.screen == 'incall') then return end
        if not nextId then
            hangUp(true)   -- conversation over — pocket the phone
            return
        end
        State.call.nodeId = nextId
        State.call.sel = 0
        State.call.busy = false
        render()
        speakDispatcher()
    end)
end

-- Props that have been dropped on death and are lying on the ground with
-- physics. Cleaned up on a timer so corpses' phones don't litter forever.
local droppedProps = {}

-- Died with the phone in hand: instead of tidily putting it away, let it fall
-- out of the collapsing hand. Detach it, hand it to the physics engine and give
-- it a light toss + spin so it tumbles to the floor naturally. Idempotent — it
-- clears phoneProp, so calling it twice (close() and the death event racing) is
-- harmless.
local function dropPhonePropPhysical()
    if not phoneProp then return end
    local obj = phoneProp
    phoneProp = nil

    local ped = PlayerPedId()
    DetachEntity(obj, true, true)
    SetEntityDynamic(obj, true)
    ActivatePhysics(obj)
    SetEntityHasGravity(obj, true)
    SetEntityCollision(obj, true, true)

    -- A gentle nudge away from the body, plus a bit of spin.
    local fwd = GetEntityForwardVector(ped)
    SetEntityVelocity(obj, fwd.x * 0.8 + (math.random() - 0.5),
        fwd.y * 0.8 + (math.random() - 0.5), 0.4)
    ApplyForceToEntity(obj, 3, 0.0, 0.0, 0.0,
        (math.random() - 0.5) * 0.15, (math.random() - 0.5) * 0.15, 0.0,
        0, true, true, true, false, true)

    droppedProps[#droppedProps + 1] = { obj = obj, at = GetGameTimer() }
end

-- The player died — drop the phone if it was out. Fired by gp-ragdoll.
AddEventHandler('gamepad:playerDied', dropPhonePropPhysical)

-- Sweep away dropped phones a while after they land so they don't pile up.
CreateThread(function()
    while true do
        Wait(5000)
        local now = GetGameTimer()
        for i = #droppedProps, 1, -1 do
            local d = droppedProps[i]
            if now - d.at > 60000 then
                if DoesEntityExist(d.obj) then DeleteEntity(d.obj) end
                table.remove(droppedProps, i)
            end
        end
    end
end)

-- Lower the phone: play the put-away clip, then remove the prop and clear the
-- upper-body task. Runs in its own thread so close() returns immediately.
stopPhoneAnim = function()
    -- Killed with the phone out? Don't animate it away — let it drop.
    if IsEntityDead(PlayerPedId()) then
        dropPhonePropPhysical()
        return
    end

    local a = Config.Animation
    if not a or not a.enabled then
        if phoneProp then DeleteEntity(phoneProp); phoneProp = nil end
        return
    end
    CreateThread(function()
        local ped = PlayerPedId()
        TaskPlayAnim(ped, a.dict, a.outClip, 3.0, 3.0, -1, 50, 0, false, false, false)
        Wait(300)
        if phoneProp then DeleteEntity(phoneProp); phoneProp = nil end
        ClearPedSecondaryTask(ped)
        StopAnimTask(ped, a.dict, a.idleClip, 3.0)
    end)
end

-- ---------------------------------------------------------------------------
-- Open / close + input loop
-- ---------------------------------------------------------------------------

local DISABLE = { 24, 25, 257, 263, 264, 37, 22, 44, 45, 140, 141, 142, 245, 246,
    NAV_UP, NAV_DOWN, NAV_LEFT, NAV_RIGHT, ACCEPT, BACK, SECONDARY }

function OpenPhone()
    if State.open or not canUse() then return end
    State.open = true
    pcall(function() exports['gamepad-core']:SetMenuOpen('gp-phone', true) end)
    State.screen = 'home'
    State.sel = 0
    TriggerServerEvent('gp-phone:sync')
    TriggerServerEvent('gp-economy:request')
    render()
    beep('SELECT')
    startPhoneAnim()

    CreateThread(function()
        while State.open do
            -- Dying (or being taken into the spawn selector) closes the phone.
            -- Uses gameplayReady, NOT canUse — our own menu lock is set while
            -- open, so canUse() would be false here and close us instantly.
            if not gameplayReady() then close(); break end

            for _, ctl in ipairs(DISABLE) do DisableControlAction(0, ctl, true) end
            if not Config.AllowMovement then DisableAllControlActions(0) end

            if State.screen == 'incall' then
                -- Voiced call: D-pad picks a reply, A speaks it, B hangs up
                if IsDisabledControlJustPressed(0, NAV_UP) then moveCall(-1)
                elseif IsDisabledControlJustPressed(0, NAV_DOWN) then moveCall(1)
                elseif IsDisabledControlJustPressed(0, ACCEPT) then pickChoice()
                elseif IsDisabledControlJustPressed(0, BACK) then hangUp(false) end
            elseif IsDisabledControlJustPressed(0, NAV_UP) then
                move(State.screen == 'home' and -HOME_COLS or -1)
            elseif IsDisabledControlJustPressed(0, NAV_DOWN) then
                move(State.screen == 'home' and HOME_COLS or 1)
            elseif IsDisabledControlJustPressed(0, NAV_LEFT) then
                move(-1)
            elseif IsDisabledControlJustPressed(0, NAV_RIGHT) then
                move(1)
            elseif IsDisabledControlJustPressed(0, ACCEPT) then
                handleAccept()
            elseif IsDisabledControlJustPressed(0, BACK) then
                handleBack()
            elseif IsDisabledControlJustPressed(0, SECONDARY) then
                handleSecondary()
            end

            Wait(0)
        end
    end)
end

function TogglePhone()
    if State.open then close() else OpenPhone() end
end

-- Suppress the native GTA phone and use its button to open ours.
CreateThread(function()
    while true do
        if canUse() then
            DisableControlAction(0, Config.OpenControl, true)
            if not State.open and IsDisabledControlJustPressed(0, Config.OpenControl) then
                OpenPhone()
            end
        end
        Wait(0)
    end
end)

RegisterCommand('phone', function() TogglePhone() end, false)
AddEventHandler('gp-phone:toggle', function() TogglePhone() end)

-- Radial-menu entry (optional; only if gp-radial is running)
CreateThread(function()
    Wait(500)
    pcall(function()
        exports['gp-radial']:AddProvider(function()
            if State.open then return {} end
            return { { label = 'Phone', event = 'gp-phone:toggle' } }
        end)
    end)
end)

-- ---------------------------------------------------------------------------
-- Server -> client data
-- ---------------------------------------------------------------------------

RegisterNetEvent('gp-phone:data', function(data)
    State.data = data or State.data
    if State.open then render() end
end)

RegisterNetEvent('gp-phone:thread', function(other, name, messages)
    State.thread = { number = other, name = name, messages = messages or {} }
    if State.open then
        if State.pendingThread then State.pendingThread = nil; State.screen = 'thread'; State.sel = 0; beep('SELECT') end
        if State.screen == 'thread' and State.thread.number == other then render() end
    end
end)

RegisterNetEvent('gp-phone:incoming', function(name, number, text)
    beep('TEXT_ARRIVE_TONE')
    notify(('~b~📱 %s~s~\n%s'):format(name or number, text))
    -- If we're staring at this exact conversation, pull the fresh messages in
    if State.open and State.screen == 'thread' and State.thread.number == number then
        TriggerServerEvent('gp-phone:openThread', number)
    end
end)

RegisterNetEvent('gp-phone:toast', function(msg)
    notify(msg)
end)

RegisterNetEvent('gp-economy:balance', function(newBalance)
    State.balance = newBalance or State.balance
    if State.open and State.screen == 'me' then render() end
end)

-- Restore the saved wallpaper + ringtone choices
CreateThread(function()
    local wp = tonumber(GetResourceKvp('gp_phone_wallpaper') or '')
    if wp and Config.Wallpapers[wp] then State.wallpaper = wp end

    local rt = tonumber(GetResourceKvp('gp_phone_ringtone') or '')
    if rt and Config.Ringtones and Config.Ringtones[rt] then State.ringtone = rt end
end)

-- The look changed (respawned, or re-dressed) — grab a fresh portrait next time
AddEventHandler('gamepad:playerSpawned', function() portrait.txd = nil end)
AddEventHandler('gp-appearance:client:load', function() portrait.txd = nil end)

-- Release the headshot and remove the phone prop when the resource stops
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if portrait.handle then UnregisterPedheadshot(portrait.handle) end
    if phoneProp then DeleteEntity(phoneProp) end
    removeDispatcher()
    for _, d in ipairs(droppedProps) do
        if DoesEntityExist(d.obj) then DeleteEntity(d.obj) end
    end
end)
