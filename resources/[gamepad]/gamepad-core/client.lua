-- gamepad-core client: spawning, input-mode detection, controller-friendly defaults

local usingGamepad = false

-- ---------------------------------------------------------------------------
-- Input mode detection
-- ---------------------------------------------------------------------------

--- Returns true if the player's last input came from a controller.
local function isUsingGamepad()
    -- IsInputDisabled(2) is true while the keyboard/mouse is the active input device
    return not IsInputDisabled(2)
end

exports('IsUsingGamepad', isUsingGamepad)

CreateThread(function()
    while true do
        local nowGamepad = isUsingGamepad()
        if nowGamepad ~= usingGamepad then
            usingGamepad = nowGamepad
            TriggerEvent('gamepad:inputModeChanged', usingGamepad)

            -- Apply the matching aim assist whenever the device changes
            SetPlayerTargetingMode(usingGamepad and Config.GamepadTargetingMode or Config.KeyboardTargetingMode)
        end
        Wait(500)
    end
end)

-- ---------------------------------------------------------------------------
-- Spawning (no spawnmanager dependency)
-- ---------------------------------------------------------------------------

local spawned = false
local choosing = false
local selectorCam = nil
local lastChoice = 1
local lastLocation = nil
local profileReceived = false

-- Shared menu lock. Any full-screen menu (admin hub, phone, radial…) registers
-- itself here while it's open. Other menus check IsMenuOpen() before opening so
-- nothing stacks on top of a menu that already owns the screen. This is kept
-- SEPARATE from IsGameplayReady on purpose: actions fired from inside a menu
-- (e.g. ordering a cab during a phone call) must still work, so they keep
-- gating on IsGameplayReady only, not the menu lock.
local openMenus = {}
exports('SetMenuOpen', function(key, state)
    if state then openMenus[key] = true else openMenus[key] = nil end
end)
exports('IsMenuOpen', function() return next(openMenus) ~= nil end)

-- Other resources gate their menus/prompts on this so nothing can trigger
-- while the player is still in the spawn selector (or not yet spawned)
exports('IsGameplayReady', function()
    return spawned and not choosing
end)

local function drawText(x, y, text, scale, highlight)
    SetTextFont(4)
    SetTextScale(scale, scale)
    if highlight then
        SetTextColour(140, 208, 255, 255)
    else
        SetTextColour(235, 235, 235, 255)
    end
    SetTextCentre(true)
    SetTextDropShadow()
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(x, y)
end

RegisterNetEvent('gamepad:spawnProfile', function(last)
    lastLocation = last and vector4(last.x, last.y, last.z, last.h or 0.0) or nil
    profileReceived = true
end)

-- Live point overrides from the admin menu
RegisterNetEvent('gp-admin:overrides', function(ov)
    for _, point in ipairs(Config.SpawnPoints) do
        if point.label == 'Legion Square' and ov.spawn_legion then
            point.coords = vector4(ov.spawn_legion.x, ov.spawn_legion.y, ov.spawn_legion.z, ov.spawn_legion.h or 0.0)
        end
    end
end)

-- Sky-camera spawn selector: D-pad/arrows cycle, A/Enter confirms
local function chooseSpawn()
    choosing = true
    profileReceived = false
    TriggerServerEvent('gamepad:requestSpawnProfile')
    local deadline = GetGameTimer() + 3000
    while not profileReceived and GetGameTimer() < deadline do Wait(50) end

    local options = {}
    for _, point in ipairs(Config.SpawnPoints) do
        options[#options + 1] = { label = point.label, coords = point.coords }
    end
    if lastLocation then
        options[#options + 1] = { label = 'Last Location', coords = lastLocation }
    end

    local choice = math.min(lastChoice, #options)

    local ped = PlayerPedId()
    SetEntityVisible(ped, false, false)
    FreezeEntityPosition(ped, true)

    -- Bird's-eye preview of the selected location; SetFocusPosAndVel makes
    -- the world stream in around the camera instead of around the (frozen) ped
    local function birdsEyeCam(target)
        local newCam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
        SetCamCoord(newCam, target.x, target.y, target.z + 90.0)
        SetCamRot(newCam, -88.0, 0.0, 0.0, 2)
        SetFocusPosAndVel(target.x, target.y, target.z, 0.0, 0.0, 0.0)
        return newCam
    end

    local cam = birdsEyeCam(options[choice].coords)
    SetCamActive(cam, true)
    RenderScriptCams(true, false, 0, true, true)

    local function retargetCam()
        local newCam = birdsEyeCam(options[choice].coords)
        SetCamActiveWithInterp(newCam, cam, 600, 1, 1)
        local old = cam
        cam = newCam
        SetTimeout(700, function() DestroyCam(old, false) end)
    end

    -- The FiveM loading screen must be gone BEFORE the selector, or it eats
    -- the browsing input and a stray click confirms instantly
    ShutdownLoadingScreen()
    ShutdownLoadingScreenNui()
    if not IsScreenFadedIn() then DoScreenFadeIn(400) end
    while not IsScreenFadedIn() do Wait(50) end

    local openedAt = GetGameTimer()
    -- Everything gameplay-adjacent gets disabled every frame so no other
    -- menu, prompt, or attack can trigger under the selector
    local blocked = { 21, 22, 23, 24, 25, 30, 31, 37, 38, 44, 51, 75,
        140, 141, 142, 172, 173, 174, 175, 176, 177, 257, 263 }

    while true do
        for _, ctl in ipairs(blocked) do
            DisableControlAction(0, ctl, true)
        end
        HideHudAndRadarThisFrame()

        local count = #options
        DrawRect(0.5, 0.73 + count * 0.024, 0.34, 0.13 + count * 0.048, 10, 12, 18, 180)
        drawText(0.5, 0.695, 'SPAWN LOCATION', 0.55, true)
        for i, opt in ipairs(options) do
            local y = 0.74 + (i - 1) * 0.048
            if i == choice then
                DrawRect(0.5, y + 0.015, 0.30, 0.042, 88, 176, 240, 70)
                drawText(0.5, y, opt.label, 0.44, true)
            else
                drawText(0.5, y, opt.label, 0.38, false)
            end
        end
        drawText(0.5, 0.745 + count * 0.048, '~b~D-Pad~s~ choose   ~g~A/Enter~s~ spawn', 0.3, false)

        -- Marker ring on the exact spawn spot, visible from above
        local sel = options[choice].coords
        DrawMarker(1, sel.x, sel.y, sel.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
            3.0, 3.0, 1.5, 88, 176, 240, 150, false, false, 2, false, nil, nil, false)

        -- Any d-pad direction browses the list; the camera flies to the pick
        if IsDisabledControlJustPressed(0, 172) or IsDisabledControlJustPressed(0, 174) then
            choice = ((choice - 2) % count) + 1
            retargetCam()
            PlaySoundFrontend(-1, 'NAV_UP_DOWN', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
        end
        if IsDisabledControlJustPressed(0, 173) or IsDisabledControlJustPressed(0, 175) then
            choice = (choice % count) + 1
            retargetCam()
            PlaySoundFrontend(-1, 'NAV_UP_DOWN', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
        end
        -- Confirm is STRICTLY A / Enter (176). Never add INPUT_CONTEXT (51)
        -- here: on controllers it sits on the d-pad and collides with browsing.
        if IsDisabledControlJustPressed(0, 176) and GetGameTimer() - openedAt > 1200 then
            PlaySoundFrontend(-1, 'SELECT', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
            break
        end
        Wait(0)
    end

    lastChoice = choice
    -- No fade, no cut: the camera stays live; finishSpawnGlide() eases it
    -- down into the gameplay camera after the ped has spawned below
    selectorCam = cam
    return options[choice].coords
end

-- Ease the still-active selector camera into the gameplay camera. Input is
-- locked for the flight, then handed back; 'choosing' stays true so other
-- menus remain gated until the camera has fully arrived.
function finishSpawnGlide()
    SetPlayerControl(PlayerId(), false, 0)
    RenderScriptCams(false, true, Config.SpawnCamGlideMs, true, true)

    local deadline = GetGameTimer() + Config.SpawnCamGlideMs
    while GetGameTimer() < deadline do
        DisableAllControlActions(0)
        Wait(0)
    end

    if selectorCam then
        DestroyCam(selectorCam, false)
        selectorCam = nil
    end
    ClearFocus()
    SetPlayerControl(PlayerId(), true, 0)
    choosing = false
end

local function spawnPlayer(spawn)
    local model = joaat(Config.DefaultModel)

    RequestModel(model)
    while not HasModelLoaded(model) do Wait(50) end

    SetPlayerModel(PlayerId(), model)
    SetModelAsNoLongerNeeded(model)

    local ped = PlayerPedId()

    -- Freemode models render INVISIBLE until their appearance is initialized
    SetPedDefaultComponentVariation(ped)
    if IsPedModelFreemode(model) then
        SetPedHeadBlendData(ped, 0, 0, 0, 0, 0, 0, 0.5, 0.5, 0.0, false)
        SetPedComponentVariation(ped, 3, 15, 0, 0)  -- torso/arms
        SetPedComponentVariation(ped, 4, 21, 0, 0)  -- pants
        SetPedComponentVariation(ped, 6, 34, 0, 0)  -- shoes
        SetPedComponentVariation(ped, 8, 15, 0, 0)  -- undershirt
        SetPedComponentVariation(ped, 11, 15, 0, 0) -- jacket
    end

    RequestCollisionAtCoord(spawn.x, spawn.y, spawn.z)
    NetworkResurrectLocalPlayer(spawn.x, spawn.y, spawn.z, spawn.w, true, false)
    SetEntityCoordsNoOffset(ped, spawn.x, spawn.y, spawn.z, false, false, false)
    SetEntityHeading(ped, spawn.w)
    ClearPedTasksImmediately(ped)
    SetEntityHealth(ped, 200)
    SetEntityVisible(ped, true, false)

    -- Hold the ped in place while the world streams in, but never forever
    FreezeEntityPosition(ped, true)
    local deadline = GetGameTimer() + 5000
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < deadline do Wait(50) end
    FreezeEntityPosition(ped, false)

    SetPlayerControl(PlayerId(), true, 0)
    SetPlayerInvincible(PlayerId(), false)

    if not IsScreenFadedIn() then
        DoScreenFadeIn(500)
    end

    ShutdownLoadingScreen()
    ShutdownLoadingScreenNui()

    spawned = true
    TriggerEvent('gamepad:playerSpawned')
end

-- Helper: is this one of the two GTA:O freemode models?
function IsPedModelFreemode(model)
    return model == `mp_m_freemode_01` or model == `mp_f_freemode_01`
end

CreateThread(function()
    while not NetworkIsSessionStarted() do Wait(100) end

    spawnPlayer(chooseSpawn())
    finishSpawnGlide()

    -- Respawn loop: death normally goes back through the spawn selector.
    -- If gp-ems is running it owns the whole death -> ambulance -> hospital ->
    -- recover flow instead, so we stay out of its way and never auto-respawn.
    while true do
        local ped = PlayerPedId()
        if IsEntityDead(ped) then
            -- Death force-closes every menu. Drop the shared menu lock so menus
            -- work again once the player is back up — whether that's the spawn
            -- selector or the gp-ems hospital recovery. Without this, any menu
            -- that was open at the moment of death (e.g. the admin hub while
            -- placing points) leaves its lock stuck and blocks ALL menus.
            for k in pairs(openMenus) do openMenus[k] = nil end

            if GetResourceState('gp-ems') ~= 'started' then
                Wait(Config.RespawnDelay * 1000)
                spawnPlayer(chooseSpawn())
                finishSpawnGlide()
            end
        end
        Wait(500)
    end
end)

-- Report position every 30s so 'Last Location' survives disconnects
CreateThread(function()
    while true do
        Wait(30000)
        local ped = PlayerPedId()
        if spawned and not IsEntityDead(ped) then
            local c = GetEntityCoords(ped)
            TriggerServerEvent('gamepad:updateLocation',
                { x = c.x, y = c.y, z = c.z, h = GetEntityHeading(ped) })
        end
    end
end)

-- ---------------------------------------------------------------------------
-- Controller-friendly extras
-- ---------------------------------------------------------------------------

-- Rumble when the player takes damage
if Config.VibrateOnDamage then
    local lastHealth = 200
    CreateThread(function()
        while true do
            local ped = PlayerPedId()
            local health = GetEntityHealth(ped)
            if usingGamepad and health < lastHealth and health > 0 then
                SetPadShake(0, 150, 120)
            end
            lastHealth = health
            Wait(200)
        end
    end)
end
