-- gp-taxi server: charge the fare through gp-economy. The client computes the
-- fare from distance, but we clamp it here so a tampered client can't bill a
-- negative (pay itself) or absurd amount.

RegisterNetEvent('gp-taxi:charge', function(amount)
    local src = source
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return end
    amount = math.min(amount, Config.FareMax)
    pcall(function() exports['gp-economy']:AddMoney(src, -amount, 'Taxi fare') end)
end)
