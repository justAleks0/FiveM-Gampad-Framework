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
}

-- Live character headshot, shown on the Me screen. FiveM exposes a registered
-- pedheadshot to NUI as an <img> via the built-in https://nui-img/<txd>/<txd>
-- scheme, so no screenshot resource or dependency is needed.
local portrait = { txd = nil, version = 0, handle = nil, busy = false }

-- Forward declaration: portrait capture (below) re-renders when a shot is ready.
local render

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

local function canUse()
    if IsEntityDead(PlayerPedId()) or IsPauseMenuActive() then return false end
    local ok, ready = pcall(function() return exports['gamepad-core']:IsGameplayReady() end)
    return ok and ready == true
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
    local items = { { kind = 'add', label = '＋  Add contact' } }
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
        items[#items + 1] = { kind = 'wallpaper', label = w.name,
            sub = (i == State.wallpaper) and 'Active' or '', idx = i }
    end
    return items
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
        beep('SELECT')
        if item.kind == 'add' then
            local name = keyboard('Contact name', 24)
            if name and name ~= '' then
                local number = keyboard('Phone number', 16)
                if number and number ~= '' then
                    TriggerServerEvent('gp-phone:addContact', name, number)
                end
            end
            render()
        elseif item.kind == 'contact' then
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
        if not item or item.kind ~= 'wallpaper' then return end
        State.wallpaper = item.idx
        SetResourceKvp('gp_phone_wallpaper', tostring(item.idx))
        beep('SELECT')
        render()
    end
end

local stopPhoneAnim  -- defined below; close() runs the put-away animation

local function close()
    State.open = false
    SendNUIMessage({ action = 'hide' })
    beep('BACK')
    if stopPhoneAnim then stopPhoneAnim() end
end

local function handleBack()
    if State.screen == 'home' then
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
    State.screen = 'home'
    State.sel = 0
    TriggerServerEvent('gp-phone:sync')
    TriggerServerEvent('gp-economy:request')
    render()
    beep('SELECT')
    startPhoneAnim()

    CreateThread(function()
        while State.open do
            -- Dying (or being taken into the spawn selector) closes the phone
            if IsEntityDead(PlayerPedId()) or not canUse() then close(); break end

            for _, ctl in ipairs(DISABLE) do DisableControlAction(0, ctl, true) end
            if not Config.AllowMovement then DisableAllControlActions(0) end

            if IsDisabledControlJustPressed(0, NAV_UP) then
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

-- Restore the saved wallpaper choice
CreateThread(function()
    local saved = GetResourceKvp('gp_phone_wallpaper')
    if saved then
        local idx = tonumber(saved)
        if idx and Config.Wallpapers[idx] then State.wallpaper = idx end
    end
end)

-- The look changed (respawned, or re-dressed) — grab a fresh portrait next time
AddEventHandler('gamepad:playerSpawned', function() portrait.txd = nil end)
AddEventHandler('gp-appearance:client:load', function() portrait.txd = nil end)

-- Release the headshot and remove the phone prop when the resource stops
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if portrait.handle then UnregisterPedheadshot(portrait.handle) end
    if phoneProp then DeleteEntity(phoneProp) end
    for _, d in ipairs(droppedProps) do
        if DoesEntityExist(d.obj) then DeleteEntity(d.obj) end
    end
end)
