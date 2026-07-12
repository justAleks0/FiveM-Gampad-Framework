-- gp-admin client: d-pad menu for live-repositioning server points.
-- Walk to the desired spot, open the menu, pick the point, press A.

local isAdmin = false
local overrides = {}
local menuOpen = false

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

RegisterNetEvent('gp-admin:adminStatus', function(state) isAdmin = state end)

exports('IsAdmin', function() return isAdmin end)
RegisterNetEvent('gp-admin:overrides', function(ov) overrides = ov or {} end)
RegisterNetEvent('gp-admin:pointSet', function(key)
    notify(('~g~Point updated:~s~ %s now lives where you are standing.'):format(key))
end)

CreateThread(function()
    Wait(2000)
    TriggerServerEvent('gp-admin:requestOverrides')
end)

local function openMenu()
    if menuOpen or not isAdmin or not gameplayReady() then return end
    menuOpen = true

    CreateThread(function()
        local row = 1
        local count = #AdminConfig.Points

        while menuOpen do
            for _, ctl in ipairs({ 24, 25, 37, 44, 140, 141, 142, 172, 173, 174, 175, 176, 177 }) do
                DisableControlAction(0, ctl, true)
            end

            if IsDisabledControlJustPressed(0, 172) then row = ((row - 2) % count) + 1 end
            if IsDisabledControlJustPressed(0, 173) then row = (row % count) + 1 end

            if IsDisabledControlJustPressed(0, 176) then -- A / Enter: set point here
                TriggerServerEvent('gp-admin:setPoint', AdminConfig.Points[row].key)
                PlaySoundFrontend(-1, 'SELECT', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
            end
            if IsDisabledControlJustPressed(0, 177) then -- B / Backspace: close
                menuOpen = false
            end

            DrawRect(0.845, 0.42, 0.30, 0.12 + count * 0.042, 10, 12, 18, 190)
            drawText(0.845, 0.27, 'ADMIN - POINTS', 0.55, true, true)
            for i, point in ipairs(AdminConfig.Points) do
                local y = 0.315 + (i - 1) * 0.042
                local moved = overrides[point.key] and ' ~g~(moved)~s~' or ''
                if i == row then
                    DrawRect(0.845, y + 0.012, 0.28, 0.038, 88, 176, 240, 60)
                    drawText(0.715, y, point.label .. moved, 0.32, false, true)
                else
                    drawText(0.715, y, point.label .. moved, 0.3, false, false)
                end
            end
            drawText(0.845, 0.335 + count * 0.042, 'Stand where the point should be', 0.28, true, false)
            drawText(0.845, 0.357 + count * 0.042, '~b~D-Pad~s~ pick   ~g~A~s~ set here   ~r~B~s~ close', 0.3, true, false)

            Wait(0)
        end
    end)
end

RegisterCommand('adminpoints', openMenu, false)

AddEventHandler('gp-admin:openMenu', openMenu)

-- ---------------------------------------------------------------------------
-- Admin hub: HOLD Select/Share (Back button; M on keyboard) like the GTA
-- Online interaction menu. A quick tap still cycles the camera - we disable
-- the native control and re-implement the tap ourselves so only a real hold
-- opens the menu.
-- ---------------------------------------------------------------------------

local hubOpen = false
local HOLD_MS = 450

local function cycleCamera()
    -- native tap order: near -> medium -> far -> first person -> near
    local order = { [0] = 1, [1] = 2, [2] = 4, [3] = 0, [4] = 0 }
    if IsPedInAnyVehicle(PlayerPedId(), false) then
        SetFollowVehicleCamViewMode(order[GetFollowVehicleCamViewMode()] or 0)
    else
        SetFollowPedCamViewMode(order[GetFollowPedCamViewMode()] or 0)
    end
end

local function openHub()
    if hubOpen or menuOpen then return end
    hubOpen = true

    CreateThread(function()
        local options = {
            { label = 'Points Editor', action = function() openMenu() end },
        }
        local row = 1
        local count = #options

        while hubOpen do
            for _, ctl in ipairs({ 24, 25, 37, 44, 140, 141, 142, 172, 173, 174, 175, 176, 177, 0, 244 }) do
                DisableControlAction(0, ctl, true)
            end

            if IsDisabledControlJustPressed(0, 172) then row = ((row - 2) % count) + 1 end
            if IsDisabledControlJustPressed(0, 173) then row = (row % count) + 1 end

            if IsDisabledControlJustPressed(0, 176) then -- A / Enter
                PlaySoundFrontend(-1, 'SELECT', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
                hubOpen = false
                options[row].action()
                break
            end
            if IsDisabledControlJustPressed(0, 177) then -- B / Backspace
                hubOpen = false
                break
            end

            DrawRect(0.5, 0.46, 0.20, 0.10 + count * 0.042, 10, 12, 18, 200)
            drawText(0.5, 0.415, 'ADMIN', 0.55, true, true)
            for i, opt in ipairs(options) do
                local y = 0.455 + (i - 1) * 0.042
                if i == row then
                    DrawRect(0.5, y + 0.012, 0.185, 0.038, 88, 176, 240, 60)
                    drawText(0.5, y, opt.label, 0.34, true, true)
                else
                    drawText(0.5, y, opt.label, 0.32, true, false)
                end
            end
            drawText(0.5, 0.465 + count * 0.042, '~b~D-Pad~s~ pick   ~g~A~s~ open   ~r~B~s~ close', 0.3, true, false)

            Wait(0)
        end
    end)
end

CreateThread(function()
    local pressedAt = nil
    while true do
        local sleep = 400
        if isAdmin and gameplayReady() and not menuOpen and not hubOpen then
            sleep = 0
            -- Same physical button fires both: 0 = NEXT_CAMERA, 244 = INTERACTION_MENU
            DisableControlAction(0, 0, true)
            DisableControlAction(0, 244, true)
            if IsDisabledControlPressed(0, 244) or IsDisabledControlPressed(0, 0) then
                pressedAt = pressedAt or GetGameTimer()
                if GetGameTimer() - pressedAt >= HOLD_MS then
                    pressedAt = nil
                    if not builderMenuOpen() then openHub() end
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
