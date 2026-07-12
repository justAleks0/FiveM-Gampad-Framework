-- gp-holster: play a draw/holster animation on weapon equip/unequip

local ANIM_DICT = 'reaction@intimidation@1h'
local lastWeapon = `WEAPON_UNARMED`

local function playHolsterAnim(name, durationMs)
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, true) or IsEntityDead(ped) then return end

    RequestAnimDict(ANIM_DICT)
    local deadline = GetGameTimer() + 2000
    while not HasAnimDictLoaded(ANIM_DICT) and GetGameTimer() < deadline do Wait(25) end
    if not HasAnimDictLoaded(ANIM_DICT) then return end

    TaskPlayAnim(ped, ANIM_DICT, name, 8.0, 2.0, durationMs, 50, 0, false, false, false)

    if not IsInputDisabled(2) then -- gamepad: small haptic tick
        SetPadShake(0, 80, 60)
    end
end

CreateThread(function()
    while true do
        local weapon = GetSelectedPedWeapon(PlayerPedId())

        if weapon ~= lastWeapon then
            local wasArmed = lastWeapon ~= `WEAPON_UNARMED`
            local isArmed = weapon ~= `WEAPON_UNARMED`

            if isArmed and not wasArmed then
                playHolsterAnim('intro', 600)
            elseif wasArmed and not isArmed then
                playHolsterAnim('outro', 550)
            end

            lastWeapon = weapon
        end

        Wait(150)
    end
end)
