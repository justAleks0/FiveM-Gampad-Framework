-- gp-admin client: a GTA-Online-style interaction menu for admins.
-- HOLD Select/Share (Back button; M on keyboard) to open. A quick tap still
-- cycles the camera as normal. Everything is driven with the D-pad: Up/Down to
-- move, Left/Right to adjust, A to pick, B to go back / close.
--
-- Sections:
--   Self    - heal, godmode, noclip, teleport to waypoint, give yourself cash
--   World   - time of day, weather, freeze time (server-wide, live)
--   Players - go to / bring / heal / kick any online player
--   Points  - live-reposition blips/markers/spawns (survives restarts)
--   Admins  - promote/demote online players (owner + config admins protected)

local isAdmin = false
local overrides = {}
local world = { freeze = false }
local players = {}

local hubActive = false
local godmode = false
local noclip = false
local placing = false

-- ---------------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------------

local function notify(msg)
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(msg)
    EndTextCommandThefeedPostTicker(false, true)
end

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

local function gameplayReady()
    local ok, ready = pcall(function() return exports['gamepad-core']:IsGameplayReady() end)
    return ok and ready == true
end

local function setMenuLock(state)
    pcall(function() exports['gamepad-core']:SetMenuOpen('gp-admin', state) end)
end

-- Another menu (phone, radial…) currently owns the screen?
local function menuBusy()
    local ok, open = pcall(function() return exports['gamepad-core']:IsMenuOpen() end)
    return ok and open == true
end

local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi else return v end end

-- ---------------------------------------------------------------------------
-- Server state in
-- ---------------------------------------------------------------------------

RegisterNetEvent('gp-admin:adminStatus', function(state) isAdmin = state end)
exports('IsAdmin', function() return isAdmin end)

RegisterNetEvent('gp-admin:overrides', function(ov) overrides = ov or {} end)
RegisterNetEvent('gp-admin:players', function(list) players = list or {} end)

RegisterNetEvent('gp-admin:pointSet', function(msg)
    notify(('~b~Admin:~s~ %s.'):format(msg))
end)

RegisterNetEvent('gp-admin:teleport', function(x, y, z)
    local ped = PlayerPedId()
    SetEntityCoords(ped, x, y, z + 0.5, false, false, false, false)
end)

local function healSelf()
    local ped = PlayerPedId()
    SetEntityHealth(ped, GetEntityMaxHealth(ped))
    SetPedArmour(ped, 100)
    ClearPedBloodDamage(ped)
    ClearPedWetness(ped)
    ResurrectPed(ped)
end
RegisterNetEvent('gp-admin:healSelf', healSelf)

CreateThread(function()
    Wait(2000)
    TriggerServerEvent('gp-admin:requestOverrides')
end)

-- ---------------------------------------------------------------------------
-- World enforcement: apply the server's time/weather locally and keep it
-- ---------------------------------------------------------------------------

RegisterNetEvent('gp-admin:world', function(state)
    local prevWeather = world.weather
    world = state or { freeze = false }
    if world.hour then
        NetworkOverrideClockTime(world.hour, 0, 0)
    end
    if world.weather and world.weather ~= prevWeather then
        ClearOverrideWeather()
        SetWeatherTypeOvertimePersist(world.weather, 15.0)
    end
end)

CreateThread(function()
    while true do
        local wait = 1000
        if world.freeze and world.hour then
            wait = 0
            NetworkOverrideClockTime(world.hour, 0, 0)
        end
        Wait(wait)
    end
end)

-- ---------------------------------------------------------------------------
-- Godmode + noclip (admin positioning / testing tools; persist after closing)
-- ---------------------------------------------------------------------------

CreateThread(function()
    while true do
        if godmode then
            local ped = PlayerPedId()
            SetPlayerInvincible(PlayerId(), true)
            SetEntityInvincible(ped, true)
            ClearPedBloodDamage(ped)
            Wait(500)
        else
            Wait(1000)
        end
    end
end)

local function setGodmode(state)
    godmode = state
    if not state then
        SetPlayerInvincible(PlayerId(), false)
        SetEntityInvincible(PlayerPedId(), false)
    end
end

local function usingPad()
    local ok, v = pcall(function() return exports['gamepad-core']:IsUsingGamepad() end)
    return ok and v == true
end

local function startNoclip()
    CreateThread(function()
        while noclip do
            local ped = PlayerPedId()
            -- Hold position while the menu is open so navigating it can't fly you
            -- around; only actually move once the menu is closed.
            if not hubActive then
                -- Keep collision OFF and velocity zeroed EVERY frame. Setting it
                -- once isn't enough - the engine streams collision back and the
                -- ground then ejects the frozen ped upward, which was the real
                -- "auto up" (nothing to do with buttons or stick drift).
                SetEntityCollision(ped, false, false)
                FreezeEntityPosition(ped, true)
                SetEntityVelocity(ped, 0.0, 0.0, 0.0)

                -- Block the buttons noclip reuses so they can't ALSO fire a
                -- weapon / jump / interact while flying.
                DisableControlAction(0, 22, true)   -- jump   (A / Space)
                DisableControlAction(0, 24, true)   -- attack (RT / LMB)
                DisableControlAction(0, 25, true)   -- aim    (LT / RMB)
                DisableControlAction(0, 140, true); DisableControlAction(0, 141, true); DisableControlAction(0, 142, true)

                local rot = GetGameplayCamRot(2)
                local yaw, pit = math.rad(rot.z), math.rad(rot.x)
                local fx, fy, fz = -math.sin(yaw) * math.cos(pit), math.cos(yaw) * math.cos(pit), math.sin(pit)
                local rx, ry = math.cos(yaw), math.sin(yaw)

                -- DIGITAL reads only (on/off). The analog-axis approach was wrong:
                -- a resting stick reads 0.0 (not 0.5), so the transform pinned
                -- movement to full forward/left every frame and flew you into the
                -- sky. These controls are true/false, so at rest nothing moves.
                local fwd, strafe = 0.0, 0.0
                if IsDisabledControlPressed(0, 32) then fwd = fwd + 1.0 end    -- W / stick up
                if IsDisabledControlPressed(0, 33) then fwd = fwd - 1.0 end    -- S / stick down
                if IsDisabledControlPressed(0, 34) then strafe = strafe - 1.0 end -- A / stick left
                if IsDisabledControlPressed(0, 35) then strafe = strafe + 1.0 end -- D / stick right

                -- Vertical: A/Space up, LT/Ctrl down. NOT RT (control 24) - on
                -- this gamepad GTA reads 24 as stuck-pressed, which caused the
                -- runaway up. LT (25) reads fine.
                local up   = IsDisabledControlPressed(0, 22)                          -- A / Space
                local down = GetDisabledControlNormal(0, 25) > 0.5 or IsControlPressed(0, 36) -- LT / Ctrl
                local vert = (up and 1.0 or 0.0) - (down and 1.0 or 0.0)

                local speed = IsDisabledControlPressed(0, 21) and 3.0 or 1.0   -- Sprint held = faster

                local c = GetEntityCoords(ped)
                local nx = c.x + (fx * fwd + rx * strafe) * speed
                local ny = c.y + (fy * fwd + ry * strafe) * speed
                local nz = c.z + (fz * fwd + vert) * speed

                -- LIVE debug (read the numbers off-screen, no screenshot needed):
                -- everything should be 0 with the controller untouched.
                local function b(v) return v and 1 or 0 end
                drawText(0.5, 0.05, ('mv 32=%d 33=%d 34=%d 35=%d   A22=%d'):format(
                    b(IsDisabledControlPressed(0,32)), b(IsDisabledControlPressed(0,33)),
                    b(IsDisabledControlPressed(0,34)), b(IsDisabledControlPressed(0,35)),
                    b(IsDisabledControlPressed(0,22))), 0.5, true, true)
                drawText(0.5, 0.09, ('RT24=%.2f  LT25=%.2f   up=%d dn=%d   vert=%.1f'):format(
                    GetDisabledControlNormal(0,24), GetDisabledControlNormal(0,25),
                    b(up), b(down), vert), 0.5, true, true)

                SetEntityHeading(ped, rot.z)
                SetEntityCoords(ped, nx, ny, nz, false, false, false, false)
            end
            Wait(0)
        end
    end)
end

local function setNoclip(state)
    noclip = state
    local ped = PlayerPedId()
    SetEntityInvincible(ped, state or godmode)
    SetEntityCollision(ped, not state, not state)
    if state then
        -- Lift a touch off the ground first so we don't start embedded in it
        local c = GetEntityCoords(ped)
        SetEntityCoords(ped, c.x, c.y, c.z + 1.5, false, false, false, false)
        FreezeEntityPosition(ped, true)
        hubActive = false   -- close the menu so its buttons stop fighting noclip
        notify('~b~Noclip ON.~s~ Left stick / WASD to fly, ~b~RT/Space~s~ up, ~b~LT/Ctrl~s~ down, hold ~b~A/Shift~s~ for speed. Hold Select to reopen the menu and switch it off.')
        startNoclip()
    else
        FreezeEntityPosition(ped, false)
        SetEntityCollision(ped, true, true)
        notify('~b~Noclip OFF.')
    end
end

-- Dying must never leave you stuck in an admin tool. Noclip freezes you and
-- turns collision off; both would ride through the gp-ems hospital recovery and
-- leave you frozen and unable to move (or open anything) afterwards. Godmode
-- would also silently persist. Drop them the instant you die.
CreateThread(function()
    while true do
        Wait(500)
        if IsEntityDead(PlayerPedId()) then
            if noclip then setNoclip(false) end
            if godmode then setGodmode(false) end
        end
    end
end)

local function tpToWaypoint()
    local b = GetFirstBlipInfoId(8)   -- 8 = the player's map waypoint
    if not DoesBlipExist(b) then notify('~y~Set a waypoint on the map first.'); return end
    local c = GetBlipInfoIdCoord(b)
    local ped = PlayerPedId()
    SetEntityCoords(ped, c.x, c.y, 850.0, false, false, false, false)
    local z = c.z
    for _ = 1, 25 do
        Wait(40)
        local found, gz = GetGroundZFor_3dCoord(c.x, c.y, 900.0, false)
        if found then z = gz; break end
    end
    SetEntityCoords(ped, c.x, c.y, z + 1.0, false, false, false, false)
    notify('~g~Teleported to waypoint.')
end

-- ---------------------------------------------------------------------------
-- Ghost placement: instead of insta-placing a point at your feet, spawn a
-- see-through preview (ped / vehicle / marker) that follows where you aim, so
-- you can see exactly what goes where before committing.
-- ---------------------------------------------------------------------------

local function rotToDir(rot)
    local z, x = math.rad(rot.z), math.rad(rot.x)
    local n = math.abs(math.cos(x))
    return vector3(-math.sin(z) * n, math.cos(z) * n, math.sin(x))
end

-- World point the camera is looking at. Returns coords (ground-snapped on a miss).
local function aimGroundPos(ignoreEnt)
    local from = GetGameplayCamCoord()
    local dir = rotToDir(GetGameplayCamRot(2))
    local to = from + dir * 600.0
    local ray = StartShapeTestRay(from.x, from.y, from.z, to.x, to.y, to.z, 1 + 16, ignoreEnt or 0, 4)
    local _, hit, coords = GetShapeTestResult(ray)
    if hit == 1 or hit == true then
        return vector3(coords.x, coords.y, coords.z)
    end
    -- Aiming at the sky: project a point ahead and drop it to the ground
    local p = from + dir * 25.0
    local ok, gz = GetGroundZFor_3dCoord(p.x, p.y, p.z + 50.0, false)
    return vector3(p.x, p.y, ok and gz or p.z)
end

local function makeGhost(preview)
    if not preview or preview.kind == 'marker' or not preview.model then return nil end
    local hash = GetHashKey(preview.model)
    RequestModel(hash)
    local deadline = GetGameTimer() + 4000
    while not HasModelLoaded(hash) and GetGameTimer() < deadline do Wait(0) end
    if not HasModelLoaded(hash) then return nil end

    local ent
    if preview.kind == 'vehicle' then
        ent = CreateVehicle(hash, 0.0, 0.0, 0.0, 0.0, false, false)
        SetVehicleDoorsLocked(ent, 4)
    else
        ent = CreatePed(4, hash, 0.0, 0.0, 0.0, 0.0, false, false)
        SetBlockingOfNonTemporaryEvents(ent, true)
        SetPedCanRagdoll(ent, false)
    end
    SetEntityAlpha(ent, 160, false)   -- translucent = clearly a preview
    SetEntityCollision(ent, false, false)
    SetEntityInvincible(ent, true)
    FreezeEntityPosition(ent, true)
    SetModelAsNoLongerNeeded(hash)
    return ent
end

-- Forward decl so pointsScreen can call it
local placePoint

placePoint = function(point)
    if placing or not gameplayReady() then return end
    placing = true
    hubActive = false          -- close the menu so we get the controls
    setMenuLock(true)          -- but keep other menus from opening on top

    CreateThread(function()
        local isVeh = point.preview and point.preview.kind == 'vehicle'
        local ghost = makeGhost(point.preview)
        local heading = GetEntityHeading(PlayerPedId())

        while placing and not IsEntityDead(PlayerPedId()) do
            -- block attack/aim/weapon/jump/nav so only our A/B/D-pad count
            for _, ctl in ipairs({ 22, 24, 25, 37, 44, 140, 141, 142, 174, 175, 176, 177, 257, 263 }) do
                DisableControlAction(0, ctl, true)
            end

            local pos = aimGroundPos(ghost or PlayerPedId())

            if IsDisabledControlPressed(0, 174) then heading = (heading - 2.0) % 360.0 end  -- D-pad Left
            if IsDisabledControlPressed(0, 175) then heading = (heading + 2.0) % 360.0 end  -- D-pad Right

            if ghost then
                SetEntityCoords(ghost, pos.x, pos.y, pos.z, false, false, false, false)
                SetEntityHeading(ghost, heading)
                if isVeh then SetVehicleOnGroundProperly(ghost) end
            end

            -- ground ring + a dot in the facing direction so heading is readable
            DrawMarker(1, pos.x, pos.y, pos.z - 0.95, 0,0,0, 0,0,0, 1.3,1.3,0.5, 88,176,240, 130, false,false,2,false,nil,nil,false)
            local hx = pos.x - math.sin(math.rad(heading)) * 1.3
            local hy = pos.y + math.cos(math.rad(heading)) * 1.3
            DrawMarker(1, hx, hy, pos.z - 0.95, 0,0,0, 0,0,0, 0.35,0.35,1.0, 120,220,120, 220, false,false,2,false,nil,nil,false)

            drawText(0.5, 0.85, ('~b~Placing:~s~ %s'):format(point.label), 0.42, true, true)
            drawText(0.5, 0.89, '~b~Aim~s~ position   ~b~D-Pad L/R~s~ rotate   ~g~A~s~ place   ~r~B~s~ cancel', 0.32, true, false)

            if IsDisabledControlJustPressed(0, 176) then   -- A: commit
                TriggerServerEvent('gp-admin:setPointAt', point.key, pos.x, pos.y, pos.z, heading)
                PlaySoundFrontend(-1, 'SELECT', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
                break
            end
            if IsDisabledControlJustPressed(0, 177) then   -- B: cancel
                PlaySoundFrontend(-1, 'CANCEL', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
                notify('~y~Placement cancelled.')
                break
            end

            Wait(0)
        end

        if ghost and DoesEntityExist(ghost) then DeleteEntity(ghost) end
        placing = false
        setMenuLock(false)
    end)
end

-- ---------------------------------------------------------------------------
-- Menu framework: a stack of screens. Each screen builds its rows every frame
-- so live data (players, toggles, overrides) is always current.
-- ---------------------------------------------------------------------------

local pushScreen  -- forward decls
local selfScreen, worldScreen, playersScreen, playerActionsScreen, pointsScreen, adminsScreen

pushScreen = function(stack, screen)
    screen.row = 1
    stack[#stack + 1] = screen
end

-- Root
local function rootScreen()
    return { title = 'ADMIN', hint = '~b~D-Pad~s~ move   ~g~A~s~ select   ~r~B~s~ close', build = function()
        return {
            { label = 'Self',          onSelect = function(s) pushScreen(s, selfScreen()) end },
            { label = 'World',         onSelect = function(s) pushScreen(s, worldScreen()) end },
            { label = 'Players',       onSelect = function(s) TriggerServerEvent('gp-admin:requestPlayers'); pushScreen(s, playersScreen()) end },
            { label = 'Points Editor', onSelect = function(s) pushScreen(s, pointsScreen()) end },
            { label = 'Admins',        onSelect = function(s) TriggerServerEvent('gp-admin:requestPlayers'); pushScreen(s, adminsScreen()) end },
        }
    end }
end

-- Self
selfScreen = function()
    return { title = 'SELF', hint = '~g~A~s~ do it   ~r~B~s~ back', build = function()
        return {
            { label = 'Heal & armor', onSelect = function() healSelf(); notify('~g~Healed.') end },
            { label = 'Godmode', right = godmode and '~g~ON' or '~r~OFF',
              onSelect = function() setGodmode(not godmode) end },
            { label = 'Noclip (fly)', right = noclip and '~g~ON' or '~r~OFF',
              onSelect = function() setNoclip(not noclip) end },
            { label = 'Teleport to waypoint', onSelect = function() tpToWaypoint() end },
            { label = ('Give myself $%d'):format(AdminConfig.SelfCashAmount),
              onSelect = function() TriggerServerEvent('gp-admin:giveSelf', AdminConfig.SelfCashAmount) end },
        }
    end }
end

-- World
local timeIdx, weatherIdx = 3, 1
worldScreen = function()
    return { title = 'WORLD', hint = '~b~Left/Right~s~ change   ~g~A~s~ apply   ~r~B~s~ back', build = function()
        local tp = AdminConfig.TimePresets[timeIdx]
        local wp = AdminConfig.WeatherPresets[weatherIdx]
        local nT = #AdminConfig.TimePresets
        local nW = #AdminConfig.WeatherPresets
        return {
            { label = 'Time',
              right = ('%s (%02d:00)'):format(tp.label, tp.hour),
              onLeft  = function() timeIdx = ((timeIdx - 2) % nT) + 1 end,
              onRight = function() timeIdx = (timeIdx % nT) + 1 end,
              onSelect = function() TriggerServerEvent('gp-admin:setTime', AdminConfig.TimePresets[timeIdx].hour) end },
            { label = 'Freeze time', right = world.freeze and '~g~ON' or '~r~OFF',
              onSelect = function() TriggerServerEvent('gp-admin:freezeTime', not world.freeze) end },
            { label = 'Weather', right = wp.label,
              onLeft  = function() weatherIdx = ((weatherIdx - 2) % nW) + 1 end,
              onRight = function() weatherIdx = (weatherIdx % nW) + 1 end,
              onSelect = function() TriggerServerEvent('gp-admin:setWeather', AdminConfig.WeatherPresets[weatherIdx].type) end },
        }
    end }
end

-- Players
playersScreen = function()
    return { title = 'PLAYERS', hint = '~g~A~s~ actions   ~r~B~s~ back', build = function()
        local items = {}
        for _, p in ipairs(players) do
            local tag = p.owner and ' ~y~[owner]' or (p.admin and ' ~b~[admin]' or '')
            items[#items + 1] = {
                label = ('[%d] %s%s'):format(p.id, p.name, tag),
                onSelect = function(s) pushScreen(s, playerActionsScreen(p)) end,
            }
        end
        if #items == 0 then items[1] = { label = '(no players online)' } end
        return items
    end }
end

playerActionsScreen = function(p)
    return { title = p.name, hint = '~g~A~s~ do it   ~r~B~s~ back', build = function()
        return {
            { label = 'Go to them',    onSelect = function() TriggerServerEvent('gp-admin:goto', p.id) end },
            { label = 'Bring to me',   onSelect = function() TriggerServerEvent('gp-admin:bring', p.id) end },
            { label = 'Heal them',     onSelect = function() TriggerServerEvent('gp-admin:healPlayer', p.id); notify('~g~Healed ' .. p.name) end },
            { label = p.owner and 'Kick (owner - protected)' or 'Kick',
              onSelect = function()
                  if p.owner then notify('~r~The owner can\'t be kicked.'); return end
                  TriggerServerEvent('gp-admin:kick', p.id)
              end },
        }
    end }
end

-- Points editor
pointsScreen = function()
    return { title = 'POINTS EDITOR', hint = '~g~A~s~ place (ghost preview)   ~b~X~s~ reset   ~r~B~s~ back', build = function()
        local items = {}
        for _, point in ipairs(AdminConfig.Points) do
            local moved = overrides[point.key] and ' ~g~(moved)' or ''
            items[#items + 1] = {
                label = point.label .. moved,
                onSelect = function()
                    placePoint(point)   -- opens the ghost-preview placement mode
                end,
                onReset = function()
                    TriggerServerEvent('gp-admin:resetPoint', point.key)
                end,
            }
        end
        return items
    end }
end

-- Admins
adminsScreen = function()
    return { title = 'ADMINS', hint = '~g~A~s~ promote/demote   ~r~B~s~ back', build = function()
        local items = {}
        for _, p in ipairs(players) do
            local tag = p.owner and ' ~y~[owner]' or (p.config and ' ~b~[config]' or (p.admin and ' ~g~[admin]' or ' ~r~[player]'))
            items[#items + 1] = {
                label = ('[%d] %s%s'):format(p.id, p.name, tag),
                onSelect = function()
                    if p.owner or p.config then
                        notify('~y~' .. p.name .. ' is protected (set in config.lua).')
                    elseif p.admin then
                        TriggerServerEvent('gp-admin:demote', p.id)
                    else
                        TriggerServerEvent('gp-admin:promote', p.id)
                    end
                end,
            }
        end
        if #items == 0 then items[1] = { label = '(no players online)' } end
        return items
    end }
end

-- ---------------------------------------------------------------------------
-- Menu runner + renderer
-- ---------------------------------------------------------------------------

local function drawMenu(screen, items, row)
    local n = #items
    local W = 0.30
    local rowH = 0.038
    local headH = 0.052
    local hintH = 0.030
    local panelH = headH + n * rowH + hintH + 0.020
    local cx = 0.845
    local top = 0.20

    DrawRect(cx, top + panelH / 2, W + 0.02, panelH, 10, 12, 18, 200)
    drawText(cx, top + 0.006, screen.title, 0.52, true, true)

    for i, item in ipairs(items) do
        local y = top + headH + (i - 1) * rowH
        local text = item.label
        if item.right then text = text .. '   ' .. item.right .. '~s~' end
        if i == row then
            DrawRect(cx, y + 0.014, W, rowH - 0.004, 88, 176, 240, 70)
            drawText(cx - W / 2 + 0.008, y, text, 0.34, false, true)
        else
            drawText(cx - W / 2 + 0.008, y, text, 0.32, false, false)
        end
    end
    drawText(cx, top + headH + n * rowH + 0.006, screen.hint or '', 0.27, true, false)
end

local function runHub(initial)
    if hubActive or not isAdmin or not gameplayReady() or menuBusy() then return end
    hubActive = true
    setMenuLock(true)

    CreateThread(function()
        local stack = { initial or rootScreen() }

        while hubActive and #stack > 0 and not IsEntityDead(PlayerPedId()) do
            for _, ctl in ipairs({ 0, 24, 25, 37, 44, 140, 141, 142, 172, 173, 174, 175, 176, 177, 203, 244, 245 }) do
                DisableControlAction(0, ctl, true)
            end

            local screen = stack[#stack]
            local items = screen.build()
            local count = #items
            screen.row = clamp(screen.row or 1, 1, math.max(1, count))
            local item = items[screen.row]

            if IsDisabledControlJustPressed(0, 172) then screen.row = ((screen.row - 2) % count) + 1 end
            if IsDisabledControlJustPressed(0, 173) then screen.row = (screen.row % count) + 1 end

            if IsDisabledControlJustPressed(0, 174) and item and item.onLeft then
                item.onLeft(); PlaySoundFrontend(-1, 'NAV_LEFT_RIGHT', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
            end
            if IsDisabledControlJustPressed(0, 175) and item and item.onRight then
                item.onRight(); PlaySoundFrontend(-1, 'NAV_LEFT_RIGHT', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
            end

            if IsDisabledControlJustPressed(0, 176) then          -- A / Enter
                if item and item.onSelect then
                    item.onSelect(stack)
                    PlaySoundFrontend(-1, 'SELECT', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
                end
            end
            if IsDisabledControlJustPressed(0, 203) and item and item.onReset then  -- X: reset a point
                item.onReset()
                PlaySoundFrontend(-1, 'CANCEL', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
            end
            if IsDisabledControlJustPressed(0, 177) then          -- B / Backspace: back / close
                table.remove(stack)
                PlaySoundFrontend(-1, 'BACK', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
                if #stack == 0 then break end
            end

            drawMenu(screen, items, screen.row)
            Wait(0)
        end

        hubActive = false
        setMenuLock(false)
    end)
end

-- Keep the old command/event working, pointed at the Points Editor
RegisterCommand('adminpoints', function() runHub(pointsScreen()) end, false)
AddEventHandler('gp-admin:openMenu', function() runHub() end)

-- ---------------------------------------------------------------------------
-- HOLD Select/Share to open (a quick tap still cycles the camera).
-- ---------------------------------------------------------------------------

local HOLD_MS = 450

local function cycleCamera()
    local order = { [0] = 1, [1] = 2, [2] = 4, [3] = 0, [4] = 0 }
    if IsPedInAnyVehicle(PlayerPedId(), false) then
        SetFollowVehicleCamViewMode(order[GetFollowVehicleCamViewMode()] or 0)
    else
        SetFollowPedCamViewMode(order[GetFollowPedCamViewMode()] or 0)
    end
end

CreateThread(function()
    local pressedAt = nil
    while true do
        local sleep = 400
        if isAdmin and gameplayReady() and not hubActive then
            sleep = 0
            -- Same physical button fires both: 0 = NEXT_CAMERA, 244 = INTERACTION_MENU
            DisableControlAction(0, 0, true)
            DisableControlAction(0, 244, true)
            if IsDisabledControlPressed(0, 244) or IsDisabledControlPressed(0, 0) then
                pressedAt = pressedAt or GetGameTimer()
                if GetGameTimer() - pressedAt >= HOLD_MS then
                    pressedAt = nil
                    runHub()
                end
            elseif pressedAt then
                if GetGameTimer() - pressedAt < HOLD_MS then cycleCamera() end
                pressedAt = nil
            end
        else
            pressedAt = nil
        end
        Wait(sleep)
    end
end)
