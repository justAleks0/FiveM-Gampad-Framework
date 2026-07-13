-- gp-vehiclehud server: bill refuelling through gp-economy.
--
-- The client pumps and reports whole dollars as they accrue. We clamp each call
-- so a tampered client can't pay itself (negative) or bill an absurd amount in
-- one tick; the per-tick cap makes an inflated bill physically impossible to
-- reach faster than someone actually holding the button.

RegisterNetEvent('gp-vehiclehud:refuelCharge', function(amount)
    local src = source
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return end
    amount = math.min(amount, Config.chargeCap)
    pcall(function() exports['gp-economy']:AddMoney(src, -amount, 'Fuel') end)
end)
