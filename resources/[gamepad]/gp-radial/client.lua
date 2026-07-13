-- gp-radial: hold-flick-release radial menu, designed for controller first.
-- Other resources register providers that return the items to show when the
-- menu opens, so entries are always context-aware.

-- Opening the menu:
--   Controller: HOLD R3 (right-stick click). Its default "look behind" is
--     suppressed; flick the right stick to pick, release R3 to confirm.
--   Keyboard:   hold Arrow Down, cycle with Arrow Left/Right, release.
local LOOK_BEHIND     = 26    -- INPUT_LOOK_BEHIND    (R3 on foot) - repurposed
local VEH_LOOK_BEHIND = 79    -- INPUT_VEH_LOOK_BEHIND (R3 in a vehicle)
local KEY_HOLD        = 173   -- INPUT_CELLPHONE_DOWN: Arrow Down (keyboard opener)
local CYCLE_LEFT      = 174   -- Arrow Left  (keyboard fallback selection)
local CYCLE_RIGHT     = 175   -- Arrow Right
local STICK_X         = 220   -- right stick X
local STICK_Y         = 221   -- right stick Y
local DEADZONE        = 0.35

local providers = {}
local menuOpen = false

local function isPad()
    local ok, v = pcall(function() return exports['gamepad-core']:IsUsingGamepad() end)
    return ok and v == true
end

-- Is the open gesture still being held? (matches how the menu was opened)
local function holdActive(byPad)
    if byPad then
        return IsDisabledControlPressed(0, LOOK_BEHIND) or IsDisabledControlPressed(0, VEH_LOOK_BEHIND)
    end
    return IsControlPressed(0, KEY_HOLD)
end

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
    DisableControlAction(0, LOOK_BEHIND, true)     -- keep R3 from looking behind
    DisableControlAction(0, VEH_LOOK_BEHIND, true) -- ...in a vehicle too
    DisableControlAction(0, CYCLE_LEFT, true)
    DisableControlAction(0, CYCLE_RIGHT, true)
end

local function runMenu(byPad)
    local items = collectItems()
    if #items == 0 then return end

    menuOpen = true
    pcall(function() exports['gamepad-core']:SetMenuOpen('gp-radial', true) end)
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

    while holdActive(byPad) do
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
    pcall(function() exports['gamepad-core']:SetMenuOpen('gp-radial', false) end)

    local choice = items[selected]
    if choice and choice.event then
        PlaySoundFrontend(-1, 'SELECT', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
        TriggerEvent(choice.event, choice.args)
    end
end

local function gameplayReady()
    local ok, ready = pcall(function() return exports['gamepad-core']:IsGameplayReady() end)
    if not (ok and ready == true) then return false end
    -- Don't open on top of another menu (admin hub, phone…).
    local busyOk, busy = pcall(function() return exports['gamepad-core']:IsMenuOpen() end)
    return not (busyOk and busy == true)
end

CreateThread(function()
    while true do
        -- Always suppress "look behind" so R3 is free to open the radial
        DisableControlAction(0, LOOK_BEHIND, true)
        DisableControlAction(0, VEH_LOOK_BEHIND, true)

        if not menuOpen and gameplayReady() then
            if isPad() then
                if IsDisabledControlJustPressed(0, LOOK_BEHIND)
                    or IsDisabledControlJustPressed(0, VEH_LOOK_BEHIND) then
                    runMenu(true)
                end
            elseif IsControlJustPressed(0, KEY_HOLD) then
                runMenu(false)
            end
        end
        Wait(0)
    end
end)
