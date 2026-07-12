-- gp-economy client: on-screen wallet + change notifications

local balance = 0

local function formatMoney(n)
    local s = tostring(math.floor(n))
    local formatted = s:reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')
    return '$' .. formatted
end

RegisterNetEvent('gp-economy:balance', function(newBalance, delta, reason)
    balance = newBalance
    if delta and delta ~= 0 then
        BeginTextCommandThefeedPost('STRING')
        AddTextComponentSubstringPlayerName(delta > 0
            and ('~g~+%s~s~ %s'):format(formatMoney(delta), reason)
            or ('~r~-%s~s~ %s'):format(formatMoney(-delta), reason))
        EndTextCommandThefeedPostTicker(false, true)
    end
end)

CreateThread(function()
    Wait(3000)
    TriggerServerEvent('gp-economy:request')
end)

-- Persistent wallet readout, top-right
CreateThread(function()
    while true do
        SetTextFont(4)
        SetTextScale(0.45, 0.45)
        SetTextColour(114, 204, 114, 220)
        SetTextRightJustify(true)
        SetTextWrap(0.0, 0.98)
        SetTextDropShadow()
        BeginTextCommandDisplayText('STRING')
        AddTextComponentSubstringPlayerName(formatMoney(balance))
        EndTextCommandDisplayText(0.0, 0.02)
        Wait(0)
    end
end)
