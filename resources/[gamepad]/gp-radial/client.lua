-- gp-radial: hold-flick-release radial menu, designed for controller first.
-- Other resources register providers that return the items to show when the
-- menu opens, so entries are always context-aware.

local HOLD_CONTROL = 173      -- INPUT_CELLPHONE_DOWN: D-pad Down / Arrow Down
local CYCLE_LEFT   = 174      -- D-pad Left / Arrow Left (fallback selection)
local CYCLE_RIGHT  = 175      -- D-pad Right / Arrow Right
local STICK_X      = 220      -- right stick X
local STICK_Y      = 221      -- right stick Y
local DEADZONE     = 0.35

local providers = {}
local menuOpen = false

--- Other resources call exports['gp-radial']:AddProvider(fn).
--- fn must return a list of { label = string, event = string, args = any }.
exports('AddProvider', function(fn)
    providers[#providers + 1] = fn
end)

local function collectItems()
    local items = {}
    for _, fn in ipairs(providers) do
        local ok, result = pcall(fn)
        if ok and type(result) == 'table' then
            for _, item in ipairs(result) do
                if item and item.label then
                    items[#items + 1] = item
                end
            end
        end
    end
    return items
end

local function disableMenuControls()
    DisableControlAction(0, 1, true)   -- look lr (freeze camera while selecting)
    DisableControlAction(0, 2, true)   -- look ud
    DisableControlAction(0, 24, true)  -- attack
    DisableControlAction(0, 25, true)  -- aim
    DisableControlAction(0, 257, true) -- attack 2
    DisableControlAction(0, 263, true) -- melee
    DisableControlAction(0, CYCLE_LEFT, true)
    DisableControlAction(0, CYCLE_RIGHT, true)
end

local function runMenu()
    local items = collectItems()
    if #items == 0 then return end

    menuOpen = true
    local count = #items
    local step = 360.0 / count
    local selected = 1

    SendNUIMessage({
        action = 'show',
        items = (function()
            local labels = {}
            for i, item in ipairs(items) do labels[i] = item.label end
            return labels
        end)(),
        selected = selected,
    })

    while IsControlPressed(0, HOLD_CONTROL) do
        disableMenuControls()

        local newSelected = selected

        -- Right stick: pick segment by flick direction
        local x = GetDisabledControlNormal(0, STICK_X)
        local y = GetDisabledControlNormal(0, STICK_Y)
        if math.sqrt(x * x + y * y) > DEADZONE then
            local deg = math.deg(math.atan(x, -y)) % 360.0
            newSelected = (math.floor((deg + step / 2) / step) % count) + 1
        end

        -- D-pad / arrow keys: cycle as a fallback
        if IsDisabledControlJustPressed(0, CYCLE_RIGHT) then
            newSelected = (selected % count) + 1
        elseif IsDisabledControlJustPressed(0, CYCLE_LEFT) then
            newSelected = ((selected - 2) % count) + 1
        end

        if newSelected ~= selected then
            selected = newSelected
            SendNUIMessage({ action = 'update', selected = selected })
            PlaySoundFrontend(-1, 'NAV_UP_DOWN', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
        end

        Wait(0)
    end

    SendNUIMessage({ action = 'hide' })
    menuOpen = false

    local choice = items[selected]
    if choice and choice.event then
        PlaySoundFrontend(-1, 'SELECT', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
        TriggerEvent(choice.event, choice.args)
    end
end

local function gameplayReady()
    local ok, ready = pcall(function() return exports['gamepad-core']:IsGameplayReady() end)
    return ok and ready == true
end

CreateThread(function()
    while true do
        if not menuOpen and IsControlJustPressed(0, HOLD_CONTROL) and gameplayReady() then
            runMenu()
        end
        Wait(menuOpen and 100 or 0)
    end
end)
