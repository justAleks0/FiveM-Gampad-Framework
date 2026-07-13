-- gp-appearance client: d-pad driven character editor + apply-on-spawn.
-- Glitch-proof by construction: every slot is clamped to the count the game
-- reports for the CURRENT ped, and torso/arms stay locked to a known-good tee
-- so limbs can never disappear.

local cached = nil     -- last saved appearance (reapplied on every spawn)
local editing = false

-- Camera transition time (ms) entering/leaving the editor. On first join the
-- editor opens right after the spawn glide, so this continues that flight.
local CAM_TRANSITION_MS = 800

-- The plastic surgeon: the one place in the world you can change your look
-- after character creation. Move COORDS to relocate the shop; the map blip,
-- ground marker and interaction prompt all follow it automatically.
-- The plastic surgeon lives inside the hospital. Vanilla GTA hospitals are
-- empty shells, so this needs a hospital-interior MLO installed (see README).
-- The default coords sit at the Central LS Medical Center front entrance so the
-- spot is never a void even before the MLO is in; once you've installed the
-- MLO, walk to the reception desk and run /surgeonhere - it prints a ready-to-
-- paste `coords`/`heading` line to pin this exactly inside the interior.
local SURGEON = {
    coords = vector3(340.8, -1394.9, 32.5),  -- Central LS Medical Center entrance
    heading = 240.0,    -- which way the player faces while being edited
    radius = 1.6,       -- how close you must stand to interact (metres)
    drawDist = 20.0,    -- how far away the marker starts drawing (metres)
    -- IPL(s) to force-load for the interior. Most MLOs stream themselves and
    -- need nothing here; add a name only if your MLO's readme lists an IPL.
    ipl = {},
    blip = { sprite = 61, color = 8, scale = 0.9, name = 'Plastic Surgeon' },
}

-- Sensible starting outfit per model (known-good tee + jeans)
local BASE_OUTFIT = {
    ['mp_m_freemode_01'] = { top = 0, arms = 0, under = 15, pants = 21, shoes = 34 },
    ['mp_f_freemode_01'] = { top = 0, arms = 0, under = 14, pants = 14, shoes = 35 },
}

local function defaultAppearance(model)
    local base = BASE_OUTFIT[model]
    return {
        model = model,
        dad = 0, mom = 21, shapeMix = 5, skinMix = 5,
        hair = 0, hairColor = 0,
        brows = 0, beard = -1, beardColor = 0,
        top = base.top, topTex = 0, under = base.under, arms = base.arms,
        pants = base.pants, pantsTex = 0, shoes = base.shoes,
        hat = -1, hatTex = 0, glasses = -1, glassesTex = 0,
        ears = -1, watch = -1, bracelet = -1,
    }
end

-- Older saves used a curated-shirt index; fill in the fields it lacked
local function normalize(app)
    local base = BASE_OUTFIT[app.model] or BASE_OUTFIT['mp_m_freemode_01']
    app.top = app.top or base.top
    app.under = app.under or base.under
    app.arms = app.arms or base.arms
    app.topTex = app.topTex or 0
    app.hat = app.hat or -1
    app.hatTex = app.hatTex or 0
    app.glasses = app.glasses or -1
    app.glassesTex = app.glassesTex or 0
    app.ears = app.ears or -1
    app.watch = app.watch or -1
    app.bracelet = app.bracelet or -1
    return app
end

local function applyProp(ped, propId, drawable, texture)
    if drawable == nil or drawable < 0 then
        ClearPedProp(ped, propId)
        return
    end
    local count = GetNumberOfPedPropDrawableVariations(ped, propId)
    if count < 1 then
        ClearPedProp(ped, propId)
        return
    end
    drawable = math.min(drawable, count - 1)
    local tex = math.min(texture or 0, math.max(0, GetNumberOfPedPropTextureVariations(ped, propId, drawable) - 1))
    SetPedPropIndex(ped, propId, drawable, tex, true)
end

local function copy(t)
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    return out
end

local function notify(msg)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(msg)
    EndTextCommandThefeedPostTicker(false, true)
end

-- ---------------------------------------------------------------------------
-- Applying an appearance to the local ped
-- ---------------------------------------------------------------------------

local function applyAppearance(app)
    local model = joaat(app.model)

    if GetEntityModel(PlayerPedId()) ~= model then
        -- Generous timeout: on a fresh join the whole world is streaming and
        -- a short deadline silently leaves the player as the default ped
        RequestModel(model)
        local deadline = GetGameTimer() + 20000
        while not HasModelLoaded(model) and GetGameTimer() < deadline do Wait(50) end
        if not HasModelLoaded(model) then
            notify('~r~Could not load your character model - use /appearance to retry.')
            return
        end
        SetPlayerModel(PlayerId(), model)
        SetModelAsNoLongerNeeded(model)
    end

    local ped = PlayerPedId()
    normalize(app)

    SetPedDefaultComponentVariation(ped)
    SetPedHeadBlendData(ped, app.dad, app.mom, 0, app.dad, app.mom, 0,
        app.shapeMix / 10.0, app.skinMix / 10.0, 0.0, false)

    -- Clamp every slot against what actually exists on this ped
    local hair = math.min(app.hair, GetNumberOfPedDrawableVariations(ped, 2) - 1)
    local top = math.min(app.top, GetNumberOfPedDrawableVariations(ped, 11) - 1)
    local under = math.min(app.under, GetNumberOfPedDrawableVariations(ped, 8) - 1)
    local arms = math.min(app.arms, GetNumberOfPedDrawableVariations(ped, 3) - 1)
    local pants = math.min(app.pants, GetNumberOfPedDrawableVariations(ped, 4) - 1)
    local shoes = math.min(app.shoes, GetNumberOfPedDrawableVariations(ped, 6) - 1)
    local topTex = math.min(app.topTex, math.max(0, GetNumberOfPedTextureVariations(ped, 11, top) - 1))
    local pantsTex = math.min(app.pantsTex, math.max(0, GetNumberOfPedTextureVariations(ped, 4, pants) - 1))

    SetPedComponentVariation(ped, 2, hair, 0, 0)
    SetPedHairTint(ped, app.hairColor, app.hairColor)

    SetPedHeadOverlay(ped, 2, app.brows == -1 and 255 or app.brows, 1.0)
    SetPedHeadOverlayColor(ped, 2, 1, app.hairColor, app.hairColor)
    SetPedHeadOverlay(ped, 1, app.beard == -1 and 255 or app.beard, 1.0)
    SetPedHeadOverlayColor(ped, 1, 1, app.beardColor, app.beardColor)

    SetPedComponentVariation(ped, 3, arms, 0, 0)
    SetPedComponentVariation(ped, 8, under, 0, 0)
    SetPedComponentVariation(ped, 11, top, topTex, 0)
    SetPedComponentVariation(ped, 4, pants, pantsTex, 0)
    SetPedComponentVariation(ped, 6, shoes, 0, 0)

    applyProp(ped, 0, app.hat, app.hatTex)
    applyProp(ped, 1, app.glasses, app.glassesTex)
    applyProp(ped, 2, app.ears, 0)
    applyProp(ped, 6, app.watch, 0)
    applyProp(ped, 7, app.bracelet, 0)
end

-- Dress the ped in a work outfit (e.g. police uniform) WITHOUT touching the
-- saved civilian appearance. Restore() puts the saved look back.
exports('ApplyUniform', function(u)
    local ped = PlayerPedId()
    SetPedComponentVariation(ped, 3, u.torso, 0, 0)
    SetPedComponentVariation(ped, 8, u.under, 0, 0)
    SetPedComponentVariation(ped, 11, u.top, u.topTex or 0, 0)
    SetPedComponentVariation(ped, 4, u.pants, u.pantsTex or 0, 0)
    SetPedComponentVariation(ped, 6, u.shoes, 0, 0)
    SetPedComponentVariation(ped, 9, u.vest or 0, 0, 0) -- body armor slot

    -- No civilian hats/glasses with the uniform (Restore() brings them back)
    if u.hat and u.hat >= 0 then
        SetPedPropIndex(ped, 0, u.hat, u.hatTex or 0, true)
    else
        ClearPedProp(ped, 0)
    end
    ClearPedProp(ped, 1)
end)

exports('Restore', function()
    applyAppearance(cached or defaultAppearance('mp_m_freemode_01'))
end)

-- ---------------------------------------------------------------------------
-- Load on spawn
-- ---------------------------------------------------------------------------

local requesting = false

AddEventHandler('gamepad:playerSpawned', function()
    if editing then return end
    if cached then
        applyAppearance(cached)
        return
    end
    if requesting then return end
    requesting = true

    -- Retry: a single lost event here used to mean 'character deleted'
    CreateThread(function()
        local attempts = 0
        while not cached and not editing and attempts < 5 do
            TriggerServerEvent('gp-appearance:server:request')
            attempts = attempts + 1
            local waited = 0
            while not cached and not editing and waited < 3000 do
                Wait(100)
                waited = waited + 100
            end
        end
        requesting = false
    end)
end)

RegisterNetEvent('gp-appearance:client:load', function(data)
    if data then
        cached = data
        applyAppearance(cached)
    else
        notify('~b~Welcome! Opening the character editor...')
        openEditor()
    end
end)

-- ---------------------------------------------------------------------------
-- Editor
-- ---------------------------------------------------------------------------

local function drawText(x, y, text, scale, centered, highlight)
    SetTextFont(4)
    SetTextScale(scale, scale)
    if highlight then
        SetTextColour(140, 208, 255, 255)
    else
        SetTextColour(235, 235, 235, 255)
    end
    SetTextCentre(centered or false)
    SetTextDropShadow()
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(x, y)
end

local function buildCategories(app)
    local ped = PlayerPedId()
    local isMale = app.model == 'mp_m_freemode_01'
    local hairColors = GetNumHairColors() - 1

    local cats = {
        { name = 'Gender', face = true,
          get = function() return isMale and 'Male' or 'Female' end,
          adjust = function(d)
              app.model = isMale and 'mp_f_freemode_01' or 'mp_m_freemode_01'
              local base = BASE_OUTFIT[app.model]
              app.top, app.under, app.arms = base.top, base.under, base.arms
              app.pants, app.shoes, app.topTex, app.pantsTex = base.pants, base.shoes, 0, 0
          end },
        { name = 'Dad Face', face = true, field = 'dad', min = 0, max = 45 },
        { name = 'Mom Face', face = true, field = 'mom', min = 0, max = 45 },
        { name = 'Resemblance (Dad-Mom)', face = true, field = 'shapeMix', min = 0, max = 10 },
        { name = 'Skin Tone (Dad-Mom)', face = true, field = 'skinMix', min = 0, max = 10 },
        { name = 'Hair', face = true, field = 'hair', min = 0, max = GetNumberOfPedDrawableVariations(ped, 2) - 1 },
        { name = 'Hair Color', face = true, field = 'hairColor', min = 0, max = hairColors },
        { name = 'Eyebrows', face = true, field = 'brows', min = -1, max = GetPedHeadOverlayNum(2) - 1 },
    }

    if isMale then
        cats[#cats + 1] = { name = 'Beard', face = true, field = 'beard', min = -1, max = GetPedHeadOverlayNum(1) - 1 }
        cats[#cats + 1] = { name = 'Beard Color', face = true, field = 'beardColor', min = 0, max = hairColors }
    end

    cats[#cats + 1] = { name = 'Hat', face = true, field = 'hat', min = -1,
        max = GetNumberOfPedPropDrawableVariations(ped, 0) - 1 }
    cats[#cats + 1] = { name = 'Hat Color', face = true, field = 'hatTex', min = 0,
        max = math.max(0, GetNumberOfPedPropTextureVariations(ped, 0, app.hat or -1) - 1) }
    cats[#cats + 1] = { name = 'Glasses', face = true, field = 'glasses', min = -1,
        max = GetNumberOfPedPropDrawableVariations(ped, 1) - 1 }
    cats[#cats + 1] = { name = 'Glasses Color', face = true, field = 'glassesTex', min = 0,
        max = math.max(0, GetNumberOfPedPropTextureVariations(ped, 1, app.glasses or -1) - 1) }
    cats[#cats + 1] = { name = 'Earring', face = true, field = 'ears', min = -1,
        max = GetNumberOfPedPropDrawableVariations(ped, 2) - 1 }

    cats[#cats + 1] = { name = 'Top', field = 'top', min = 0, max = GetNumberOfPedDrawableVariations(ped, 11) - 1 }
    cats[#cats + 1] = { name = 'Top Color', field = 'topTex', min = 0,
        max = math.max(0, GetNumberOfPedTextureVariations(ped, 11, app.top or 0) - 1) }
    cats[#cats + 1] = { name = 'Undershirt', field = 'under', min = 0, max = GetNumberOfPedDrawableVariations(ped, 8) - 1 }
    cats[#cats + 1] = { name = 'Arms (fix glitches)', field = 'arms', min = 0, max = GetNumberOfPedDrawableVariations(ped, 3) - 1 }
    cats[#cats + 1] = { name = 'Watch', field = 'watch', min = -1,
        max = GetNumberOfPedPropDrawableVariations(ped, 6) - 1 }
    cats[#cats + 1] = { name = 'Bracelet', field = 'bracelet', min = -1,
        max = GetNumberOfPedPropDrawableVariations(ped, 7) - 1 }
    cats[#cats + 1] = { name = 'Pants', field = 'pants', min = 0, max = GetNumberOfPedDrawableVariations(ped, 4) - 1 }
    cats[#cats + 1] = { name = 'Pants Color', field = 'pantsTex', min = 0,
        max = math.max(0, GetNumberOfPedTextureVariations(ped, 4, app.pants) - 1) }
    cats[#cats + 1] = { name = 'Shoes', field = 'shoes', min = 0, max = GetNumberOfPedDrawableVariations(ped, 6) - 1 }

    return cats
end

local function adjustCategory(app, cat, delta)
    if cat.adjust then
        cat.adjust(delta)
        return
    end
    local range = cat.max - cat.min + 1
    if range < 1 then return end
    app[cat.field] = cat.min + (((app[cat.field] or cat.min) - cat.min + delta) % range)
    -- Changing a garment resets its color (valid texture range differs per drawable)
    if cat.field == 'pants' then app.pantsTex = 0 end
    if cat.field == 'top' then app.topTex = 0 end
    if cat.field == 'hat' then app.hatTex = 0 end
    if cat.field == 'glasses' then app.glassesTex = 0 end
end

local function makeCamera(face)
    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    local fwd = GetEntityForwardVector(ped)
    local cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)

    if face then
        SetCamCoord(cam, coords.x + fwd.x * 0.9, coords.y + fwd.y * 0.9, coords.z + 0.65)
        PointCamAtPedBone(cam, ped, 31086, 0.0, 0.0, 0.05, true) -- head
    else
        SetCamCoord(cam, coords.x + fwd.x * 2.4, coords.y + fwd.y * 2.4, coords.z + 0.3)
        PointCamAtEntity(cam, ped, 0.0, 0.0, -0.1, true)
    end

    SetCamActive(cam, true)
    RenderScriptCams(true, true, CAM_TRANSITION_MS, true, true)
    return cam
end

function openEditor()
    if editing then return end
    local ok, ready = pcall(function() return exports['gamepad-core']:IsGameplayReady() end)
    if not ok or ready ~= true then return end
    local busyOk, busy = pcall(function() return exports['gamepad-core']:IsMenuOpen() end)
    if busyOk and busy == true then return end   -- another menu owns the screen
    editing = true
    pcall(function() exports['gamepad-core']:SetMenuOpen('gp-appearance', true) end)

    CreateThread(function()
        local ped = PlayerPedId()
        local previous = cached and copy(cached) or nil
        local app = cached and copy(cached) or defaultAppearance('mp_m_freemode_01')
        local index = 1
        local faceCam = true
        local cam = makeCamera(true)
        local holdStart, lastRepeat = 0, 0

        -- The ped is already wearing `cached` (applied on spawn), so re-applying
        -- here would visibly flash the default outfit before re-dressing. Only
        -- apply when starting fresh (no saved look) or the model somehow differs
        -- from what we're editing.
        if not cached or GetEntityModel(PlayerPedId()) ~= joaat(app.model) then
            applyAppearance(app)
        end
        FreezeEntityPosition(PlayerPedId(), true)

        while editing do
            local cats = buildCategories(app)
            if index > #cats then index = #cats end
            local cat = cats[index]

            -- Camera follows the section being edited
            if cat.face ~= faceCam then
                faceCam = cat.face == true
                DestroyCam(cam, false)
                cam = makeCamera(faceCam)
            end

            -- Block gameplay + radial input while editing
            for _, ctl in ipairs({ 21, 22, 23, 24, 25, 30, 31, 37, 44, 75, 140, 141, 142, 172, 173, 174, 175, 176, 177 }) do
                DisableControlAction(0, ctl, true)
            end

            -- Rotate with left stick / A-D
            local rot = GetDisabledControlNormal(0, 30)
            if math.abs(rot) > 0.15 then
                SetEntityHeading(PlayerPedId(), GetEntityHeading(PlayerPedId()) - rot * 2.5)
            end

            -- Navigation
            if IsDisabledControlJustPressed(0, 172) then index = ((index - 2) % #cats) + 1 end
            if IsDisabledControlJustPressed(0, 173) then index = (index % #cats) + 1 end

            -- Value adjust, with auto-repeat on hold
            local delta = 0
            if IsDisabledControlJustPressed(0, 174) then delta = -1 holdStart = GetGameTimer() end
            if IsDisabledControlJustPressed(0, 175) then delta = 1 holdStart = GetGameTimer() end
            local now = GetGameTimer()
            if delta == 0 and now - holdStart > 400 and now - lastRepeat > 120 then
                if IsDisabledControlPressed(0, 174) then delta = -1 lastRepeat = now end
                if IsDisabledControlPressed(0, 175) then delta = 1 lastRepeat = now end
            end
            if delta ~= 0 then
                local modelBefore = app.model
                adjustCategory(app, cat, delta)
                applyAppearance(app)
                FreezeEntityPosition(PlayerPedId(), true)
                if app.model ~= modelBefore then -- new ped entity: camera must re-target
                    DestroyCam(cam, false)
                    cam = makeCamera(faceCam)
                end
                PlaySoundFrontend(-1, 'NAV_UP_DOWN', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
            end

            -- Save / cancel
            if IsDisabledControlJustPressed(0, 176) then -- Enter / A
                cached = copy(app)
                TriggerServerEvent('gp-appearance:server:save', cached)
                notify('~g~Character saved.')
                break
            end
            if IsDisabledControlJustPressed(0, 177) then -- Backspace / B
                if previous then applyAppearance(previous) end
                notify('~o~Changes discarded.')
                break
            end

            -- Panel (scrolling window so long category lists stay on screen)
            DrawRect(0.845, 0.5, 0.27, 0.75, 10, 12, 18, 190)
            drawText(0.845, 0.16, 'CHARACTER EDITOR', 0.55, true, true)
            local visible = 15
            local first = math.max(1, math.min(index - math.floor(visible / 2), #cats - visible + 1))
            local last = math.min(#cats, first + visible - 1)
            if first > 1 then drawText(0.845, 0.2, '...', 0.32, true, false) end
            local shown = 0
            for i = first, last do
                local c = cats[i]
                local y = 0.22 + shown * 0.038
                local value = c.get and c.get() or tostring(app[c.field] == -1 and 'None' or app[c.field])
                if i == index then
                    DrawRect(0.845, y + 0.012, 0.25, 0.036, 88, 176, 240, 60)
                    drawText(0.735, y, '< ' .. c.name, 0.34, false, true)
                    drawText(0.945, y, value .. ' >', 0.34, false, true)
                else
                    drawText(0.735, y, c.name, 0.32, false, false)
                    drawText(0.945, y, value, 0.32, false, false)
                end
                shown = shown + 1
            end
            if last < #cats then drawText(0.845, 0.22 + visible * 0.038, '...', 0.32, true, false) end
            drawText(0.845, 0.83, '~b~D-Pad~s~ navigate/adjust  ~b~Stick~s~ rotate', 0.3, true, false)
            drawText(0.845, 0.855, '~g~A/Enter~s~ save   ~r~B/Backspace~s~ discard', 0.3, true, false)

            Wait(0)
        end

        editing = false
        pcall(function() exports['gamepad-core']:SetMenuOpen('gp-appearance', false) end)
        DestroyCam(cam, false)
        RenderScriptCams(false, true, CAM_TRANSITION_MS, true, true)
        FreezeEntityPosition(PlayerPedId(), false)
    end)
end

RegisterNetEvent('gp-appearance:open', function()
    if not IsEntityDead(PlayerPedId()) then openEditor() end
end)

-- Hide the surgeon while on police duty (uniform would be overwritten)
local onDutyFlag = false
AddEventHandler('gp:dutyChanged', function(state) onDutyFlag = state end)

local function nearSurgeon()
    return #(GetEntityCoords(PlayerPedId()) - SURGEON.coords) <= SURGEON.radius
end

-- The editor is no longer available anywhere: you have to walk into the
-- surgeon's office. /appearance still works, but only once you're standing
-- there (first-join character creation opens the editor directly, before you
-- could ever reach the shop).
RegisterCommand('appearance', function()
    if onDutyFlag then
        notify('~o~You can\'t change your look while on duty.')
        return
    end
    if not nearSurgeon() then
        notify('~b~Visit the Plastic Surgeon~s~ (see the map blip) to change your appearance.')
        SetNewWaypoint(SURGEON.coords.x, SURGEON.coords.y)
        return
    end
    TriggerEvent('gp-appearance:open')
end, false)

-- Dev helper for quickly testing top/arms/undershirt combos: /shirt <top> <torso> <under>
-- applies the combo live and prints it so verified ones can be added above.
RegisterCommand('shirt', function(_, args)
    local top, torso, under = tonumber(args[1]), tonumber(args[2]), tonumber(args[3])
    if not top or not torso or not under then
        notify('~o~Usage: /shirt <top> <torso> <undershirt>')
        return
    end
    local ped = PlayerPedId()
    SetPedComponentVariation(ped, 11, top, 0, 0)
    SetPedComponentVariation(ped, 3, torso, 0, 0)
    SetPedComponentVariation(ped, 8, under, 0, 0)
    notify(('~b~Trying:~s~ top %d, torso %d, under %d'):format(top, torso, under))
    print(('[gp-appearance] /shirt combo: { top = %d, torso = %d, under = %d }'):format(top, torso, under))
end, false)

-- Pin the surgeon spot: stand where you want it (e.g. at the reception desk
-- inside your hospital MLO) and run this. It prints a ready-to-paste line for
-- the SURGEON config at the top of this file, so you never guess coordinates.
RegisterCommand('surgeonhere', function()
    local ped = PlayerPedId()
    local c = GetEntityCoords(ped)
    local h = GetEntityHeading(ped)
    local line = ('coords = vector3(%.2f, %.2f, %.2f), heading = %.1f,'):format(c.x, c.y, c.z, h)
    notify('~b~Surgeon spot copied to console (F8):~s~ ' .. line)
    print('[gp-appearance] paste into SURGEON config -> ' .. line)
end, false)

-- ---------------------------------------------------------------------------
-- Plastic surgeon location: map blip + ground marker + walk-up prompt
-- ---------------------------------------------------------------------------

-- Force-load any interior IPLs the MLO needs (most need none)
CreateThread(function()
    for _, name in ipairs(SURGEON.ipl or {}) do
        RequestIpl(name)
    end
end)

-- Map blip so players can find the shop
local surgeonBlip
CreateThread(function()
    surgeonBlip = AddBlipForCoord(SURGEON.coords.x, SURGEON.coords.y, SURGEON.coords.z)
    SetBlipSprite(surgeonBlip, SURGEON.blip.sprite)
    SetBlipColour(surgeonBlip, SURGEON.blip.color)
    SetBlipScale(surgeonBlip, SURGEON.blip.scale)
    SetBlipAsShortRange(surgeonBlip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(SURGEON.blip.name)
    EndTextCommandSetBlipName(surgeonBlip)
end)

-- Live relocation from the admin Points Editor (key 'surgeon'). Moving the
-- point drags the blip, the ground marker and the walk-up prompt with it,
-- for everyone, instantly - the proximity loop already reads SURGEON.coords.
RegisterNetEvent('gp-admin:overrides', function(ov)
    if ov and ov.surgeon then
        SURGEON.coords = vector3(ov.surgeon.x, ov.surgeon.y, ov.surgeon.z)
        SURGEON.heading = ov.surgeon.h or SURGEON.heading
        if surgeonBlip and DoesBlipExist(surgeonBlip) then
            SetBlipCoords(surgeonBlip, SURGEON.coords.x, SURGEON.coords.y, SURGEON.coords.z)
        end
    end
end)

-- Proximity loop: draw the marker when you're close, and open the editor when
-- you press the interact button standing on it. Sleeps hard when you're far
-- away so it costs nothing out in the world.
CreateThread(function()
    while true do
        local wait = 1000
        local ped = PlayerPedId()
        local dist = #(GetEntityCoords(ped) - SURGEON.coords)

        if dist <= SURGEON.drawDist and not editing and not IsEntityDead(ped) then
            wait = 0
            DrawMarker(1, SURGEON.coords.x, SURGEON.coords.y, SURGEON.coords.z - 0.95,
                0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.4, 1.4, 0.6,
                88, 176, 240, 140, false, false, 2, false, nil, nil, false)

            if dist <= SURGEON.radius then
                if onDutyFlag then
                    BeginTextCommandDisplayHelp('STRING')
                    AddTextComponentSubstringPlayerName('The surgeon is closed to you while on duty.')
                    EndTextCommandDisplayHelp(0, false, true, -1)
                else
                    BeginTextCommandDisplayHelp('STRING')
                    AddTextComponentSubstringPlayerName('Press ~INPUT_CONTEXT~ to see the Plastic Surgeon.')
                    EndTextCommandDisplayHelp(0, false, true, -1)
                    if IsControlJustPressed(0, 51) then -- INPUT_CONTEXT (E / D-pad right)
                        SetEntityHeading(ped, SURGEON.heading)
                        openEditor()
                    end
                end
            end
        end

        Wait(wait)
    end
end)
